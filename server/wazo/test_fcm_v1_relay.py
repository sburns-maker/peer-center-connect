import base64
import hashlib
import hmac
import json
import os
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, os.path.dirname(__file__))

from fcm_v1_relay import (
    FORBIDDEN_PII_KEYS,
    FcmV1Client,
    ServiceAccountTokenProvider,
    build_opaque_fcm_v1_message,
    create_service_account_jwt,
    opaque_tenant_ref,
    translate_wazo_webhook_event,
    verify_webhook_signature,
)


def _generate_ephemeral_rsa_keypair():
    """Creates a disposable 2048-bit RSA keypair in memory/temp for RS256 testing."""
    with tempfile.TemporaryDirectory() as tmpdir:
        priv_path = os.path.join(tmpdir, "key.pem")
        pub_path = os.path.join(tmpdir, "pub.pem")
        subprocess.run(
            ["openssl", "genrsa", "-out", priv_path, "2048"],
            capture_output=True,
            check=True,
        )
        subprocess.run(
            ["openssl", "rsa", "-in", priv_path, "-pubout", "-out", pub_path],
            capture_output=True,
            check=True,
        )
        with open(priv_path, "r", encoding="utf-8") as f:
            priv_pem = f.read()
        with open(pub_path, "r", encoding="utf-8") as f:
            pub_pem = f.read()
    return priv_pem, pub_pem


class FcmV1RelayTests(unittest.TestCase):
    def test_opaque_fcm_payloads_contain_zero_pii(self) -> None:
        tenant_ref = opaque_tenant_ref("tenant-uuid-123", salt="staging-salt")
        for event in (
            "incoming_call",
            "call_answered_elsewhere",
            "call_cancel",
            "call_missed",
            "voicemail_new",
            "device_revoked",
        ):
            call_id = "sip-call-99" if event in (
                "incoming_call",
                "call_answered_elsewhere",
                "call_cancel",
                "call_missed",
            ) else None
            msg = build_opaque_fcm_v1_message(
                device_token="dev-fcm-token-abc",
                event=event,
                call_id=call_id,
                tenant_ref=tenant_ref,
                timestamp=1700000000,
            )
            inner = msg["message"]
            self.assertNotIn("notification", inner)
            self.assertEqual(inner["android"]["priority"], "high")
            data = inner["data"]
            self.assertEqual(data["event"], event)
            self.assertEqual(data["ts"], "1700000000")
            self.assertTrue(len(data["event_id"]) >= 8)
            for forbidden in FORBIDDEN_PII_KEYS:
                self.assertNotIn(forbidden, data)
            for v in data.values():
                self.assertIsInstance(v, str)

        with self.assertRaises(ValueError):
            build_opaque_fcm_v1_message(device_token="tok", event="incoming_call")

    def test_wazo_webhook_translation_strips_caller_pii_and_verifies_hmac(self) -> None:
        wazo_event = {
            "name": "call_push_notification",
            "origin_uuid": "uwsa-staging-tenant-uuid",
            "data": {
                "user_uuid": "user-uuid-9901",
                "call_id": "call-id-777",
                "peer_caller_id_name": "Jane Confidential",
                "peer_caller_id_number": "+18145550188",
                "caller_id_name": "Private Client",
                "caller_id_num": "+18145550199",
            },
        }
        raw = json.dumps(wazo_event).encode("utf-8")
        secret = "staging-webhook-secret"
        sig = "sha256=" + hmac.new(secret.encode("utf-8"), raw, hashlib.sha256).hexdigest()

        self.assertTrue(verify_webhook_signature(raw, sig, secret))
        self.assertFalse(verify_webhook_signature(raw, "sha256=deadbeef", secret))

        translated = translate_wazo_webhook_event(wazo_event, tenant_salt="s1")
        self.assertIsNotNone(translated)
        assert translated is not None
        self.assertEqual(translated["event"], "incoming_call")
        self.assertEqual(translated["call_id"], "call-id-777")
        self.assertEqual(translated["user_uuid"], "user-uuid-9901")
        serialized = json.dumps(translated)
        self.assertNotIn("Confidential", serialized)
        self.assertNotIn("5550188", serialized)
        self.assertNotIn("5550199", serialized)

        answered = translate_wazo_webhook_event(
            {"name": "call_answered", "data": {"call_id": "call-id-777"}}
        )
        self.assertEqual(answered["event"], "call_answered_elsewhere")

        missed = translate_wazo_webhook_event(
            {"name": "call_ended", "data": {"call_id": "call-id-777", "answered": False}}
        )
        self.assertEqual(missed["event"], "call_missed")

        vm = translate_wazo_webhook_event(
            {"name": "user_voicemail_message_created", "data": {"user_uuid": "u1"}}
        )
        self.assertEqual(vm["event"], "voicemail_new")

    def test_rs256_jwt_signing_oauth_caching_and_unregistered_pruning(self) -> None:
        priv_pem, pub_pem = _generate_ephemeral_rsa_keypair()
        sa = {
            "project_id": "peer-center-connect",
            "private_key_id": "test-kid-1",
            "private_key": priv_pem,
            "client_email": "fcm-relay@peer-center-connect.iam.gserviceaccount.com",
            "token_uri": "https://oauth2.googleapis.com/token",
        }

        jwt_str = create_service_account_jwt(sa, now=1700000000)
        parts = jwt_str.split(".")
        self.assertEqual(len(parts), 3)

        # Verify RS256 signature cryptographically using openssl and public key
        sig_bytes = base64.urlsafe_b64decode(parts[2] + "=" * (-len(parts[2]) % 4))
        signing_input = f"{parts[0]}.{parts[1]}".encode("ascii")
        with tempfile.TemporaryDirectory() as tmpdir:
            pub_path = os.path.join(tmpdir, "pub.pem")
            sig_path = os.path.join(tmpdir, "sig.bin")
            with open(pub_path, "w", encoding="utf-8") as f:
                f.write(pub_pem)
            with open(sig_path, "wb") as f:
                f.write(sig_bytes)
            verify = subprocess.run(
                ["openssl", "dgst", "-sha256", "-verify", pub_path, "-signature", sig_path],
                input=signing_input,
                capture_output=True,
                check=True,
            )
            self.assertIn(b"Verified OK", verify.stdout)

        now_box = [1700000000.0]
        oauth_calls = []

        def fake_oauth_post(url, body, headers):
            oauth_calls.append(url)
            return 200, json.dumps({"access_token": f"ya29.tok-{len(oauth_calls)}", "expires_in": 3600})

        provider = ServiceAccountTokenProvider(
            sa, http_post=fake_oauth_post, clock=lambda: now_box[0]
        )
        t1 = provider.get_access_token()
        t2 = provider.get_access_token()
        self.assertEqual(t1, t2)
        self.assertEqual(len(oauth_calls), 1)

        # Near expiry forces refresh
        now_box[0] += 3550
        t3 = provider.get_access_token()
        self.assertEqual(t3, "ya29.tok-2")
        self.assertEqual(len(oauth_calls), 2)

        fcm_requests = []
        pruned = []

        def fake_fcm_post(url, body, headers):
            parsed = json.loads(body.decode("utf-8"))
            fcm_requests.append((url, headers["Authorization"], parsed))
            if parsed["message"]["token"] == "stale-tok":
                return 404, json.dumps({
                    "error": {
                        "code": 404,
                        "status": "NOT_FOUND",
                        "details": [{"errorCode": "UNREGISTERED"}],
                    }
                })
            return 200, json.dumps({"name": "projects/peer-center-connect/messages/m1"})

        client = FcmV1Client(
            provider,
            http_post=fake_fcm_post,
            on_unregistered_token=pruned.append,
        )
        ok_res = client.send_opaque_event(
            device_token="good-tok",
            event="incoming_call",
            call_id="call-42",
            tenant_ref="t_abc123",
        )
        self.assertTrue(ok_res["ok"])
        self.assertEqual(
            fcm_requests[0][0],
            "https://fcm.googleapis.com/v1/projects/peer-center-connect/messages:send",
        )

        dead_res = client.send_opaque_event(
            device_token="stale-tok",
            event="incoming_call",
            call_id="call-43",
        )
        self.assertFalse(dead_res["ok"])
        self.assertTrue(dead_res["unregistered"])
        self.assertEqual(pruned, ["stale-tok"])


if __name__ == "__main__":
    unittest.main()
