"""Secure FCM HTTP v1 opaque-event relay for Wazo & Peer Center HQ.

Zero third-party dependencies required: uses Python stdlib plus either
`cryptography` (if installed) or the system `openssl` binary for RS256 OAuth2
Service Account JWT signing.

Privacy design:
- Strictly data-only FCM HTTP v1 messages (no `notification` block).
- Only opaque event identifiers (`event`, `event_id`, `call_id`, `tenant_ref`, `ts`)
  ever leave the server to Google FCM.
- Caller IDs, phone numbers, organization names, emails, and transcripts are
  NEVER placed in push payloads; verified caller identity is delivered solely
  over authenticated SIP/TLS inside Baresip after wakeup.
"""

from __future__ import annotations

import base64
import hashlib
import hmac
import json
import os
import subprocess
import tempfile
import time
from typing import Any, Callable, Dict, Optional, Tuple
from urllib import error, parse, request
import uuid

FCM_MESSAGING_SCOPE = "https://www.googleapis.com/auth/firebase.messaging"
DEFAULT_TOKEN_URI = "https://oauth2.googleapis.com/token"
ALLOWED_EVENTS = frozenset({
    "incoming_call",
    "call_answered_elsewhere",
    "call_cancel",
    "call_missed",
    "voicemail_new",
    "device_revoked",
})
CALL_EVENTS = frozenset({
    "incoming_call",
    "call_answered_elsewhere",
    "call_cancel",
    "call_missed",
})
FORBIDDEN_PII_KEYS = frozenset({
    "caller_name",
    "caller_number",
    "caller_id_name",
    "caller_id_num",
    "caller_id_number",
    "peer_caller_id_name",
    "peer_caller_id_number",
    "phone",
    "phone_number",
    "email",
    "name",
    "display_name",
    "organization_name",
    "org_name",
    "transcript",
    "message",
    "body",
    "title",
    "notification",
})


def _b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def opaque_tenant_ref(tenant_uuid: str, salt: str = "") -> str:
    """Derives an opaque tenant reference hash so org names/UUIDs need not cross FCM."""
    digest = hashlib.sha256(f"{salt}:{tenant_uuid}".encode("utf-8")).hexdigest()
    return f"t_{digest[:16]}"


def _assert_no_pii(payload: Any) -> None:
    if isinstance(payload, dict):
        for k, v in payload.items():
            if str(k).lower() in FORBIDDEN_PII_KEYS:
                raise ValueError(f"Forbidden PII/display key in FCM payload: {k}")
            _assert_no_pii(v)
    elif isinstance(payload, list):
        for item in payload:
            _assert_no_pii(item)


def build_opaque_fcm_v1_message(
    device_token: str,
    event: str,
    *,
    call_id: Optional[str] = None,
    tenant_ref: Optional[str] = None,
    event_id: Optional[str] = None,
    timestamp: Optional[int] = None,
    ttl_seconds: Optional[int] = None,
) -> Dict[str, Any]:
    """Constructs a strict, data-only, zero-PII FCM HTTP v1 message payload."""
    if not device_token or not device_token.strip():
        raise ValueError("device_token is required")
    if event not in ALLOWED_EVENTS:
        raise ValueError(f"Unsupported event '{event}'")
    if event in CALL_EVENTS and (not call_id or not str(call_id).strip()):
        raise ValueError(f"call_id is required for event '{event}'")

    resolved_ttl = ttl_seconds
    if resolved_ttl is None:
        if event == "incoming_call":
            resolved_ttl = 30
        elif event in ("call_answered_elsewhere", "call_cancel"):
            resolved_ttl = 15
        else:
            resolved_ttl = 300

    data: Dict[str, str] = {
        "event": event,
        "event_id": event_id or str(uuid.uuid4()),
        "ts": str(int(timestamp if timestamp is not None else time.time())),
    }
    if call_id and str(call_id).strip():
        data["call_id"] = str(call_id).strip()
    if tenant_ref and str(tenant_ref).strip():
        data["tenant_ref"] = str(tenant_ref).strip()

    message = {
        "message": {
            "token": device_token.strip(),
            "android": {
                "priority": "high",
                "ttl": f"{int(resolved_ttl)}s",
            },
            "data": data,
        }
    }
    _assert_no_pii(message["message"])
    return message


def verify_webhook_signature(raw_body: bytes, signature_header: str, secret: str) -> bool:
    """Verifies an HMAC-SHA256 webhook signature (`sha256=<hex>`) in constant time."""
    if not secret or not signature_header:
        return False
    provided = signature_header.strip()
    if provided.startswith("sha256="):
        provided = provided[len("sha256="):]
    expected = hmac.new(secret.encode("utf-8"), raw_body, hashlib.sha256).hexdigest()
    return hmac.compare_digest(provided.lower(), expected.lower())


def translate_wazo_webhook_event(
    wazo_payload: Dict[str, Any], *, tenant_salt: str = ""
) -> Optional[Dict[str, str]]:
    """Translates a Wazo `wazo-webhookd` event into an opaque push descriptor.

    Drops every caller/participant PII field (`caller_id_name`, `caller_id_number`,
    `peer_caller_id_name`, `peer_caller_id_number`, SIP URIs, etc.).
    """
    event_name = str(wazo_payload.get("name") or "").strip()
    data = wazo_payload.get("data") or {}
    if not isinstance(data, dict):
        return None

    tenant_uuid = str(
        wazo_payload.get("origin_uuid")
        or data.get("tenant_uuid")
        or ""
    ).strip()
    user_uuid = str(data.get("user_uuid") or "").strip()
    call_id = str(
        data.get("call_id")
        or data.get("sip_call_id")
        or data.get("call_uuid")
        or ""
    ).strip()

    mapped_event: Optional[str] = None
    if event_name in ("call_push_notification", "call_created"):
        mapped_event = "incoming_call"
    elif event_name in ("call_push_notification_cancel", "call_answered"):
        mapped_event = "call_answered_elsewhere"
    elif event_name == "call_ended":
        reason = str(data.get("reason_code") or data.get("hangup_cause") or "").lower()
        answered = bool(data.get("answered", False))
        if not answered and reason not in ("answered_elsewhere", "completed_elsewhere"):
            mapped_event = "call_missed"
        else:
            mapped_event = "call_cancel"
    elif event_name == "user_voicemail_message_created":
        mapped_event = "voicemail_new"

    if mapped_event is None:
        return None
    if mapped_event in CALL_EVENTS and not call_id:
        return None

    out: Dict[str, str] = {"event": mapped_event}
    if call_id:
        out["call_id"] = call_id
    if tenant_uuid:
        out["tenant_ref"] = opaque_tenant_ref(tenant_uuid, salt=tenant_salt)
    if user_uuid:
        out["user_uuid"] = user_uuid
    return out


def _sign_rs256(signing_input: bytes, private_key_pem: str) -> bytes:
    try:
        from cryptography.hazmat.primitives import hashes, serialization
        from cryptography.hazmat.primitives.asymmetric import padding

        key = serialization.load_pem_private_key(
            private_key_pem.encode("utf-8"), password=None
        )
        return key.sign(signing_input, padding.PKCS1v15(), hashes.SHA256())
    except ImportError:
        pass

    tmp_path = ""
    try:
        with tempfile.NamedTemporaryFile(
            mode="w", suffix=".pem", encoding="utf-8", delete=False
        ) as tf:
            tmp_path = tf.name
            tf.write(private_key_pem)
        os.chmod(tmp_path, 0o600)
        proc = subprocess.run(
            ["openssl", "dgst", "-sha256", "-sign", tmp_path],
            input=signing_input,
            capture_output=True,
            check=True,
        )
        return proc.stdout
    finally:
        if tmp_path and os.path.exists(tmp_path):
            os.remove(tmp_path)


def create_service_account_jwt(
    service_account_info: Dict[str, Any],
    *,
    scope: str = FCM_MESSAGING_SCOPE,
    now: Optional[int] = None,
    ttl_seconds: int = 3600,
) -> str:
    iat = int(now if now is not None else time.time())
    exp = iat + min(max(int(ttl_seconds), 60), 3600)
    token_uri = service_account_info.get("token_uri") or DEFAULT_TOKEN_URI

    header = {"alg": "RS256", "typ": "JWT"}
    private_key_id = service_account_info.get("private_key_id")
    if private_key_id:
        header["kid"] = private_key_id

    claims = {
        "iss": service_account_info["client_email"],
        "scope": scope,
        "aud": token_uri,
        "iat": iat,
        "exp": exp,
    }
    signing_input = (
        f"{_b64url(json.dumps(header, separators=(',', ':')).encode('utf-8'))}."
        f"{_b64url(json.dumps(claims, separators=(',', ':')).encode('utf-8'))}"
    ).encode("ascii")
    sig = _sign_rs256(signing_input, service_account_info["private_key"])
    return f"{signing_input.decode('ascii')}.{_b64url(sig)}"


def _default_http_post(
    url: str, body: bytes, headers: Dict[str, str], timeout: float = 10.0
) -> Tuple[int, str]:
    req = request.Request(url, data=body, headers=headers, method="POST")
    try:
        with request.urlopen(req, timeout=timeout) as resp:
            return resp.status, resp.read().decode("utf-8")
    except error.HTTPError as e:
        return e.code, e.read().decode("utf-8", errors="replace")


HttpPostFn = Callable[[str, bytes, Dict[str, str]], Tuple[int, str]]


class ServiceAccountTokenProvider:
    """Exchanges a Google Service Account key for short-lived OAuth2 access tokens."""

    def __init__(
        self,
        service_account_info: Optional[Dict[str, Any]] = None,
        *,
        service_account_path: Optional[str] = None,
        http_post: Optional[HttpPostFn] = None,
        clock: Callable[[], float] = time.time,
    ) -> None:
        if service_account_info is not None:
            self._info = dict(service_account_info)
        else:
            path = service_account_path or os.environ.get("FCM_SERVICE_ACCOUNT_JSON_PATH")
            if not path:
                raise ValueError(
                    "Set FCM_SERVICE_ACCOUNT_JSON_PATH or pass service_account_info"
                )
            with open(path, "r", encoding="utf-8") as f:
                self._info = json.load(f)

        for required in ("project_id", "client_email", "private_key"):
            if not self._info.get(required):
                raise ValueError(f"Service account JSON missing '{required}'")

        self._http_post = http_post or (lambda u, b, h: _default_http_post(u, b, h))
        self._clock = clock
        self._cached_token: Optional[str] = None
        self._expires_at: float = 0.0

    @property
    def project_id(self) -> str:
        return str(self._info["project_id"])

    def get_access_token(self, force_refresh: bool = False) -> str:
        now = self._clock()
        if not force_refresh and self._cached_token and now < (self._expires_at - 60):
            return self._cached_token

        assertion = create_service_account_jwt(self._info, now=int(now))
        token_uri = self._info.get("token_uri") or DEFAULT_TOKEN_URI
        form = parse.urlencode({
            "grant_type": "urn:ietf:params:oauth:grant-type:jwt-bearer",
            "assertion": assertion,
        }).encode("utf-8")

        status, raw = self._http_post(
            token_uri,
            form,
            {"Content-Type": "application/x-www-form-urlencoded"},
        )
        if status != 200:
            raise RuntimeError(f"OAuth2 token exchange failed: HTTP {status}")

        parsed = json.loads(raw)
        access_token = parsed.get("access_token")
        if not access_token:
            raise RuntimeError("OAuth2 response missing access_token")
        expires_in = int(parsed.get("expires_in", 3600))
        self._cached_token = access_token
        self._expires_at = now + expires_in
        return access_token


class FcmV1Client:
    """Sends opaque event messages via FCM HTTP v1 and prunes unregistered tokens."""

    def __init__(
        self,
        token_provider: ServiceAccountTokenProvider,
        *,
        http_post: Optional[HttpPostFn] = None,
        on_unregistered_token: Optional[Callable[[str], None]] = None,
    ) -> None:
        self._token_provider = token_provider
        self._http_post = http_post or (lambda u, b, h: _default_http_post(u, b, h))
        self._on_unregistered_token = on_unregistered_token

    @property
    def endpoint(self) -> str:
        return (
            f"https://fcm.googleapis.com/v1/projects/"
            f"{self._token_provider.project_id}/messages:send"
        )

    def send_opaque_event(
        self,
        device_token: str,
        event: str,
        *,
        call_id: Optional[str] = None,
        tenant_ref: Optional[str] = None,
        event_id: Optional[str] = None,
        timestamp: Optional[int] = None,
        ttl_seconds: Optional[int] = None,
    ) -> Dict[str, Any]:
        payload = build_opaque_fcm_v1_message(
            device_token=device_token,
            event=event,
            call_id=call_id,
            tenant_ref=tenant_ref,
            event_id=event_id,
            timestamp=timestamp,
            ttl_seconds=ttl_seconds,
        )
        access_token = self._token_provider.get_access_token()
        body = json.dumps(payload).encode("utf-8")
        headers = {
            "Authorization": f"Bearer {access_token}",
            "Content-Type": "application/json; charset=UTF-8",
        }
        status, raw = self._http_post(self.endpoint, body, headers)
        if 200 <= status < 300:
            return {"ok": True, "status_code": status, "response": json.loads(raw or "{}")}

        unregistered = self._is_unregistered_error(status, raw)
        if unregistered and self._on_unregistered_token is not None:
            self._on_unregistered_token(device_token)
        return {
            "ok": False,
            "status_code": status,
            "unregistered": unregistered,
            "error": raw[:300],
        }

    @staticmethod
    def _is_unregistered_error(status: int, raw_body: str) -> bool:
        if status == 404:
            return True
        try:
            err = json.loads(raw_body).get("error", {})
        except Exception:
            return False
        for detail in err.get("details", []):
            if detail.get("errorCode") == "UNREGISTERED":
                return True
        status_str = str(err.get("status", "")).upper()
        message_str = str(err.get("message", "")).upper()
        return status_str == "NOT_FOUND" or (
            status_str == "INVALID_ARGUMENT" and "REGISTRATION TOKEN" in message_str
        )
