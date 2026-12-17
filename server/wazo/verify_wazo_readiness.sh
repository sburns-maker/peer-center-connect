#!/usr/bin/env bash
# Read-only Wazo & Asterisk readiness inspection script.
# Safe to run on staging/self-hosted Wazo: performs ZERO configuration writes.
set -euo pipefail

echo "==> 1. Wazo version & services"
if command -v wazo-version >/dev/null 2>&1; then
  wazo-version
else
  dpkg -l | grep -E "wazo-|asterisk" || true
fi

echo "==> 2. Wazo service status"
if command -v wazo-service >/dev/null 2>&1; then
  wazo-service status | grep -E "wazo-auth|wazo-confd|wazo-calld|wazo-dird|wazo-call-logd|wazo-webhookd|asterisk" || true
fi

echo "==> 3. Asterisk PJSIP transports (verify transport-tls on 5061)"
asterisk -rx "pjsip show transports" || true

echo "==> 4. Asterisk Telnyx trunk registration"
asterisk -rx "pjsip show registrations" || true

echo "==> 5. Verify wazo_sip_mobility support"
asterisk -rx "module show like pjsip" | grep -i mobility || true

echo "Read-only Wazo inspection complete."
