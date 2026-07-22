#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

EXPECTED_REMOTE='https://github.com/leejeongeun999-hub/scrapforge-pages.git'
PUBLIC_URL='https://leejeongeun999-hub.github.io/scrapforge-pages/privacy.html'
test "$(git remote get-url origin)" = "$EXPECTED_REMOTE"

rg -q 'Last updated: July 22, 2026' privacy.html
rg -q 'does not include advertising or an advertising SDK' privacy.html
rg -q 'does not request tracking permission' privacy.html
if rg -qi 'shows ads|Google AdMob|advertising identifier|custom tracking-consent prompt[^<]*shown' privacy.html; then
  echo 'stale advertising or tracking disclosure remains' >&2
  exit 1
fi

LOCAL_HEAD=$(git rev-parse HEAD)
REMOTE_HEAD=$(git ls-remote origin refs/heads/main | awk '{print $1}')
if [[ "$LOCAL_HEAD" == "$REMOTE_HEAD" ]] && git diff --quiet -- privacy.html; then
  BODY=$(curl --fail --silent --show-error --location --max-time 20 "$PUBLIC_URL")
  grep -Fq 'does not include advertising or an advertising SDK' <<<"$BODY"
  ! grep -Eqi 'shows ads|Google AdMob|advertising identifier' <<<"$BODY"
else
  python3 - "$ROOT" <<'PY'
import contextlib
import http.server
import os
import socketserver
import sys
import threading
import urllib.request

root = sys.argv[1]
handler = lambda *args, **kwargs: http.server.SimpleHTTPRequestHandler(
    *args, directory=root, **kwargs
)
with socketserver.TCPServer(("127.0.0.1", 0), handler) as server:
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        with contextlib.closing(
            urllib.request.urlopen(
                f"http://127.0.0.1:{server.server_address[1]}/privacy.html",
                timeout=10,
            )
        ) as response:
            body = response.read().decode("utf-8")
        assert "does not include advertising or an advertising SDK" in body
        assert "Google AdMob" not in body
    finally:
        server.shutdown()
        thread.join()
PY
fi
