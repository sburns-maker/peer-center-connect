import json
import threading
import unittest
from http.server import HTTPServer
from urllib import error, request

from mock_hq_server import MockHqState, make_handler


class MockHqServerTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.state = MockHqState()
        cls.server = HTTPServer(("127.0.0.1", 0), make_handler(cls.state))
        cls.port = cls.server.server_address[1]
        cls.thread = threading.Thread(target=cls.server.serve_forever, daemon=True)
        cls.thread.start()

    @classmethod
    def tearDownClass(cls) -> None:
        cls.server.shutdown()
        cls.server.server_close()

    def _req(self, method: str, path: str, body=None, token=None):
        data = json.dumps(body).encode("utf-8") if body is not None else None
        headers = {"Content-Type": "application/json"}
        if token:
            headers["Authorization"] = f"Bearer {token}"
        req = request.Request(
            f"http://127.0.0.1:{self.port}{path}",
            data=data,
            headers=headers,
            method=method,
        )
        try:
            with request.urlopen(req) as resp:
                return resp.status, json.loads(resp.read().decode("utf-8"))
        except error.HTTPError as e:
            return e.code, json.loads(e.read().decode("utf-8"))

    def test_login_push_token_and_admin_revocation(self) -> None:
        code, sess = self._req(
            "POST",
            "/api/v1/mobile/auth/login",
            {
                "email": "tester101@example.org",
                "password": "sandbox-password",
                "device_id": "dev-android-1",
                "platform": "android",
            },
        )
        self.assertEqual(code, 200)
        self.assertEqual(sess["wazo"]["sip_transport"], "tls")
        self.assertEqual(sess["wazo"]["sip_port"], 5061)
        self.assertTrue(len(sess["user"]["authorized_lines"]) >= 1)
        token = sess["access_token"]

        code, res = self._req(
            "POST",
            "/api/v1/mobile/devices/push-token",
            {
                "device_id": "dev-android-1",
                "platform": "android",
                "push_token": "fcm-token-xyz",
            },
            token=token,
        )
        self.assertEqual(code, 200)
        self.assertEqual(res["status"], "registered")

        # Admin revokes device in own tenant
        code, rev = self._req(
            "DELETE",
            "/api/v1/admin/tenants/uwsa-sandbox/devices/dev-android-1",
            token=token,
        )
        self.assertEqual(code, 200)
        self.assertTrue(rev["revoked"])

        # Subsequent call with revoked token fails
        code, _ = self._req(
            "POST",
            "/api/v1/mobile/devices/push-token",
            {
                "device_id": "dev-android-1",
                "platform": "android",
                "push_token": "fcm-token-xyz",
            },
            token=token,
        )
        self.assertEqual(code, 401)

    def test_phone_only_role_and_cross_tenant_isolation(self) -> None:
        code, phone_sess = self._req(
            "POST",
            "/api/v1/mobile/auth/invite/accept",
            {
                "invite_token": "INVITE-PHONE-9901",
                "device_id": "dev-phone-only",
                "platform": "android",
            },
        )
        self.assertEqual(code, 200)
        self.assertEqual(phone_sess["user"]["role"], "phone_only")
        self.assertEqual(phone_sess["scopes"], ["telephony"])

        # Other organization admin cannot revoke devices in uwsa-sandbox
        code, other_sess = self._req(
            "POST",
            "/api/v1/mobile/auth/login",
            {
                "email": "other-admin@other-org.example.org",
                "password": "other-password",
                "device_id": "dev-other",
                "platform": "android",
            },
        )
        self.assertEqual(code, 200)
        code, _ = self._req(
            "DELETE",
            "/api/v1/admin/tenants/uwsa-sandbox/devices/dev-phone-only",
            token=other_sess["access_token"],
        )
        self.assertEqual(code, 403)

    def test_fcm_payload_shapes(self) -> None:
        inc = MockHqState.build_fcm_incoming_call_payload(
            "call-uuid-1", "uwsa-sandbox", event_id="evt-1"
        )
        self.assertEqual(inc["message"]["android"]["priority"], "high")
        self.assertNotIn("notification", inc["message"])
        inc_data = inc["message"]["data"]
        self.assertEqual(inc_data["event"], "incoming_call")
        self.assertEqual(inc_data["call_id"], "call-uuid-1")
        self.assertEqual(inc_data["event_id"], "evt-1")
        for pii_key in ("caller_name", "caller_number", "organization_name"):
            self.assertNotIn(pii_key, inc_data)

        cancel = MockHqState.build_fcm_cancel_payload("call-uuid-1")
        self.assertEqual(cancel["message"]["data"]["event"], "call_answered_elsewhere")
        self.assertEqual(cancel["message"]["data"]["call_id"], "call-uuid-1")

        missed = MockHqState.build_fcm_missed_payload("call-uuid-1", "uwsa-sandbox")
        self.assertEqual(missed["message"]["data"]["event"], "call_missed")
        self.assertNotIn("caller_name", missed["message"]["data"])

    def test_push_token_refresh_and_delete(self) -> None:
        code, sess = self._req(
            "POST",
            "/api/v1/mobile/auth/login",
            {
                "email": "tester101@example.org",
                "password": "sandbox-password",
                "device_id": "dev-refresh-1",
                "platform": "android",
            },
        )
        self.assertEqual(code, 200)
        token = sess["access_token"]

        for fcm_tok in ("fcm-initial", "fcm-rotated"):
            code, res = self._req(
                "POST",
                "/api/v1/mobile/devices/push-token",
                {
                    "device_id": "dev-refresh-1",
                    "platform": "android",
                    "push_token": fcm_tok,
                },
                token=token,
            )
            self.assertEqual(code, 200)
            self.assertEqual(res["status"], "registered")

        self.assertEqual(
            self.state.push_tokens["dev-refresh-1"]["push_token"], "fcm-rotated"
        )

        code, res = self._req(
            "DELETE",
            "/api/v1/mobile/devices/push-token",
            {"device_id": "dev-refresh-1", "platform": "android"},
            token=token,
        )
        self.assertEqual(code, 200)
        self.assertEqual(res["status"], "unregistered")
        self.assertNotIn("dev-refresh-1", self.state.push_tokens)


if __name__ == "__main__":
    unittest.main()
