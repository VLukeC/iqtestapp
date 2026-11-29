#!/bin/sh
set -eu

mkdir -p ci-artifacts
rm -f ci-artifacts/auth.log ci-artifacts/app.log ci-artifacts/selenium.log
python3 -m venv .ci-venv
.ci-venv/bin/python -m pip install -r selenuim_test/requirements.txt

.ci-venv/bin/python selenuim_test/ci_auth.py >ci-artifacts/auth.log 2>&1 &
auth_pid=$!
HOST=127.0.0.1 PORT=15173 node node_modules/@react-router/serve/bin.js build/server/index.js >ci-artifacts/app.log 2>&1 &
app_pid=$!
cleanup() {
    kill "$auth_pid" "$app_pid" 2>/dev/null || true
    wait "$auth_pid" "$app_pid" 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

for url in http://127.0.0.1:15421/health http://127.0.0.1:15173/login; do
    attempts=0
    until curl --fail --silent --max-time 2 "$url" >/dev/null; do
        kill -0 "$auth_pid" "$app_pid"
        attempts=$((attempts + 1))
        if [ "$attempts" -ge 30 ]; then
            echo "Timed out waiting for $url" >&2
            exit 1
        fi
        sleep 1
    done
done
kill -0 "$auth_pid" "$app_pid"

status=0
TEST_BASE_URL=http://127.0.0.1:15173 \
TEST_HEADLESS=1 \
TEST_LOGIN_EMAIL=jenkins@example.com \
TEST_LOGIN_PASSWORD=jenkins-fixture-password \
    .ci-venv/bin/python -u selenuim_test/ui_test.py >ci-artifacts/selenium.log 2>&1 || status=$?
cat ci-artifacts/selenium.log
exit "$status"
