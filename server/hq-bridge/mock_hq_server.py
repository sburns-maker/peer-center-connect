"""Disposable local test harness simulating Peer Center HQ mobile bridge & Wazo push payloads.

Uses only Python stdlib so CI and local tests run with zero extra dependencies.
Never uses or alters production Peer Center HQ, Wazo, or Telnyx credentials.
"""

from __future__ import annotations

import datetime as dt
import hashlib
import json
from http.server import BaseHTTPRequestHandler, HTTPServer
import secrets
import time
from typing import Any, Dict, Tuple
import uuid


class MockHqState:
    def __init__(self) -> None:
        self.sessions: Dict[str, Dict[str, Any]] = {}
        self.push_tokens: Dict[str, Dict[str, str]] = {}
        self.valid_invites: Dict[str, Dict[str, str]] = {
            "INVITE-TEST-101": {
                "tenant_id": "uwsa-sandbox",
                "email": "tester101@example.org",
                "name": "Sandbox Tester 101",
                "extension": "101",
                "business_number": "+18145550101",
                "role": "admin",
            },
            "INVITE-PHONE-9901": {
                "tenant_id": "uwsa-sandbox",
                "email": "phoneonly@example.org",
                "name": "Phone Only Staff",
                "extension": "9901",
                "business_number": "+18145550191",
                "role": "phone_only",
            },
        }
        self.users: Dict[str, Tuple[str, Dict[str, str]]] = {
            "tester101@example.org": (
                "sandbox-password",
                {
                    "tenant_id": "uwsa-sandbox",
                    "name": "Sandbox Tester 101",
                    "extension": "101",
                    "business_number": "+18145550101",
                    "role": "admin",
                },
            ),
            "phoneonly@example.org": (
                "phone-password",
                {
                    "tenant_id": "uwsa-sandbox",
                    "name": "Phone Only Staff",
                    "extension": "9901",
                    "business_number": "+18145550191",
                    "role": "phone_only",
                },
            ),
            "other-admin@other-org.example.org": (
                "other-password",
                {
                    "tenant_id": "other-nonprofit",
                    "name": "Other Org Admin",
                    "extension": "501",
                    "business_number": "+18145550501",
                    "role": "admin",
                },
            ),
        }

    def issue_session(self, profile: Dict[str, str], device_id: str) -> Dict[str, Any]:
        token = f"hq-{secrets.token_hex(12)}"
        expires = (dt.datetime.now(dt.timezone.utc) + dt.timedelta(hours=12)).isoformat()
        scopes = ["telephony"] if profile["role"] == "phone_only" else ["telephony", "hq"]
        payload = {
            "access_token": token,
            "refresh_token": f"ref-{secrets.token_hex(12)}",
            "device_id": device_id,
            "expires_at": expires,
            "is_demo_mode": False,
            "scopes": scopes,
            "tenant": {
                "id": profile["tenant_id"],
                "name": "Sandbox Nonprofit Tenant",
                "slug": profile["tenant_id"],
                "messaging_enabled": False,
                "locations": [
                    {
                        "id": "loc-1",
                        "name": "Sandbox Office",
                        "address": "100 Test St",
                        "main_did": "+18145550100",
                    }
                ],
            },
            "user": {
                "id": f"user-{profile['extension']}",
                "name": profile["name"],
                "email": profile.get("email", "tester@example.org"),
                "role": profile["role"],
                "extension": profile["extension"],
                "business_number": profile["business_number"],
                "caller_id_name": "Sandbox Nonprofit",
                "department": "Operations",
                "office_location_id": "loc-1",
                "softphone_enabled": True,
                "authorized_lines": [
                    {
                        "id": "line-direct",
                        "label": "Direct Line",
                        "number": profile["business_number"],
                        "caller_id_name": "Sandbox Nonprofit",
                        "office_location_id": "loc-1",
                    }
                ],
            },
            "wazo": {
                "api_base_url": "https://sandbox-wazo.example.invalid",
                "wazo_auth_token": f"wazo-{secrets.token_hex(8)}",
                "sip_domain": "sandbox-sip.example.invalid",
                "sip_port": 5061,
                "sip_transport": "tls",
                "sip_username": f"ext_{profile['extension']}_mob",
                "sip_password": secrets.token_hex(10),
                "stun_servers": ["stun:stun.telnyx.com:3478"],
            },
        }
        self.sessions[token] = payload
        return payload

    def revoke_device(self, tenant_id: str, device_id: str) -> bool:
        removed = False
        for tok in list(self.sessions.keys()):
            sess = self.sessions[tok]
            if sess["tenant"]["id"] == tenant_id and sess["device_id"] == device_id:
                del self.sessions[tok]
                removed = True
        self.push_tokens.pop(device_id, None)
        return removed

    @staticmethod
    def _opaque_tenant_ref(tenant_id: str) -> str:
        return "t_" + hashlib.sha256(tenant_id.encode("utf-8")).hexdigest()[:16]

    @staticmethod
    def build_fcm_incoming_call_payload(
        call_id: str, tenant_id: str, event_id: str | None = None
    ) -> Dict[str, Any]:
        return {
            "message": {
                "android": {"priority": "high", "ttl": "30s"},
                "data": {
                    "event": "incoming_call",
                    "event_id": event_id or str(uuid.uuid4()),
                    "call_id": call_id,
                    "tenant_ref": MockHqState._opaque_tenant_ref(tenant_id),
                    "ts": str(int(time.time())),
                },
            }
        }

    @staticmethod
    def build_fcm_cancel_payload(
        call_id: str,
        reason: str = "call_answered_elsewhere",
        event_id: str | None = None,
    ) -> Dict[str, Any]:
        return {
            "message": {
                "android": {"priority": "high", "ttl": "15s"},
                "data": {
                    "event": reason,
                    "event_id": event_id or str(uuid.uuid4()),
                    "call_id": call_id,
                    "ts": str(int(time.time())),
                },
            }
        }

    @staticmethod
    def build_fcm_missed_payload(
        call_id: str, tenant_id: str, event_id: str | None = None
    ) -> Dict[str, Any]:
        return {
            "message": {
                "android": {"priority": "high", "ttl": "300s"},
                "data": {
                    "event": "call_missed",
                    "event_id": event_id or str(uuid.uuid4()),
                    "call_id": call_id,
                    "tenant_ref": MockHqState._opaque_tenant_ref(tenant_id),
                    "ts": str(int(time.time())),
                },
            }
        }


def make_handler(state: MockHqState):
    class Handler(BaseHTTPRequestHandler):
        def _send(self, code: int, body: Dict[str, Any]) -> None:
            raw = json.dumps(body).encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(raw)))
            self.end_headers()
            self.wfile.write(raw)

        def _read_json(self) -> Dict[str, Any]:
            length = int(self.headers.get("Content-Length", "0"))
            raw = self.rfile.read(length) if length > 0 else b"{}"
            return json.loads(raw.decode("utf-8"))

        def log_message(self, format: str, *args: Any) -> None:
            return

        def do_POST(self) -> None:
            data = self._read_json()
            if self.path == "/api/v1/mobile/auth/login":
                email = data.get("email", "")
                password = data.get("password", "")
                device_id = data.get("device_id", "")
                rec = state.users.get(email)
                if not rec or rec[0] != password:
                    self._send(401, {"error": "invalid_credentials"})
                    return
                profile = dict(rec[1], email=email)
                self._send(200, state.issue_session(profile, device_id))
                return

            if self.path == "/api/v1/mobile/auth/invite/accept":
                invite = state.valid_invites.get(data.get("invite_token", ""))
                if not invite:
                    self._send(401, {"error": "invalid_invite"})
                    return
                self._send(200, state.issue_session(invite, data.get("device_id", "")))
                return

            if self.path == "/api/v1/mobile/devices/push-token":
                auth_hdr = self.headers.get("Authorization", "")
                tok = auth_hdr.removeprefix("Bearer ").strip()
                if tok not in state.sessions:
                    self._send(401, {"error": "revoked_or_invalid"})
                    return
                dev_id = data.get("device_id", "")
                state.push_tokens[dev_id] = {
                    "platform": data.get("platform", "android"),
                    "push_token": data.get("push_token", ""),
                }
                self._send(200, {"status": "registered"})
                return

            if self.path == "/api/v1/mobile/auth/logout":
                auth_hdr = self.headers.get("Authorization", "")
                tok = auth_hdr.removeprefix("Bearer ").strip()
                sess = state.sessions.pop(tok, None)
                dev_id = (sess or {}).get("device_id") or data.get("device_id", "")
                if dev_id:
                    state.push_tokens.pop(dev_id, None)
                self._send(200, {"status": "logged_out"})
                return

            self._send(404, {"error": "not_found"})

        def do_DELETE(self) -> None:
            if self.path == "/api/v1/mobile/devices/push-token":
                auth_hdr = self.headers.get("Authorization", "")
                tok = auth_hdr.removeprefix("Bearer ").strip()
                sess = state.sessions.get(tok)
                if not sess:
                    self._send(401, {"error": "revoked_or_invalid"})
                    return
                data = self._read_json()
                dev_id = data.get("device_id") or sess.get("device_id", "")
                state.push_tokens.pop(dev_id, None)
                self._send(200, {"status": "unregistered"})
                return

            parts = [p for p in self.path.split("/") if p]
            if len(parts) == 7 and parts[:4] == ["api", "v1", "admin", "tenants"] and parts[5] == "devices":
                auth_hdr = self.headers.get("Authorization", "")
                tok = auth_hdr.removeprefix("Bearer ").strip()
                sess = state.sessions.get(tok)
                if not sess or sess["user"]["role"] != "admin" or sess["tenant"]["id"] != parts[4]:
                    self._send(403, {"error": "forbidden"})
                    return
                removed = state.revoke_device(parts[4], parts[6])
                self._send(200, {"revoked": removed})
                return
            self._send(404, {"error": "not_found"})

    return Handler


if __name__ == "__main__":
    srv = HTTPServer(("127.0.0.1", 8089), make_handler(MockHqState()))
    print("Mock Peer Center HQ bridge listening on http://127.0.0.1:8089")
    srv.serve_forever()
