#!/usr/bin/env bash
set -euo pipefail

LOG_FILE="$(mktemp)"
trap 'rm -f "$LOG_FILE" "$LAST_IP_FILE"' EXIT

# Stub bashio so run.sh can be sourced outside a HA container. Log stubs
# append to LOG_FILE (instead of being no-ops) so tests can assert on
# message content, e.g. that the token never appears in it.
bashio::config() { echo "stub-${1}"; }
bashio::log.info() { echo "INFO: $*" >> "$LOG_FILE"; }
bashio::log.warning() { echo "WARNING: $*" >> "$LOG_FILE"; }
bashio::log.error() { echo "ERROR: $*" >> "$LOG_FILE"; }
bashio::log.debug() { echo "DEBUG: $*" >> "$LOG_FILE"; }

export LAST_IP_FILE
# mktemp -u: a path only, not created yet, so the "no cache file" branch
# of run_once is genuinely exercised by the first test below.
LAST_IP_FILE="$(mktemp -u)"

# shellcheck source=gandi_ddns/run.sh
source "$(dirname "$0")/run.sh"

GANDI_TOKEN="test-token-should-never-be-logged"
DOMAIN="example.com"
RECORD_NAME="@"
TTL=300

fail() { echo "FAIL: $1"; exit 1; }

# --- update_gandi_record: unit tests ---

curl() { echo "200"; }
update_gandi_record "1.2.3.4" || fail "200 should be success"
[ "$LAST_HTTP_CODE" = "200" ] || fail "LAST_HTTP_CODE not captured on success"
echo "PASS: 200 treated as success, HTTP code captured"

curl() { echo "403"; }
if update_gandi_record "1.2.3.4"; then fail "403 should be failure"; fi
echo "PASS: 403 treated as failure"

curl() { return 1; }
if update_gandi_record "1.2.3.4"; then fail "curl failure during update should be treated as failure"; fi
echo "PASS: curl failure during update treated as failure, no crash"

# --- run_once: first run, no cache file yet ---

curl() {
    if [[ "$*" == *"-X PUT"* ]]; then echo "200"; else echo "9.9.9.9"; fi
}
[ ! -f "$LAST_IP_FILE" ] || fail "setup error: cache file should not exist yet"
run_once
[ -f "$LAST_IP_FILE" ] || fail "first run should create the cache file"
[ "$(cat "$LAST_IP_FILE")" = "9.9.9.9" ] || fail "cache should hold the new IP"
echo "PASS: first run with no cache file attempts the update"

# --- run_once: network blip (IP lookup fails) must not crash and must not touch the cache ---

echo "9.9.9.9" > "$LAST_IP_FILE"
curl() {
    if [[ "$*" == *"-X PUT"* ]]; then echo "200"; else return 7; fi
}
run_once
[ "$(cat "$LAST_IP_FILE")" = "9.9.9.9" ] || fail "network blip must not change the cache"
echo "PASS: network blip on IP lookup does not crash and leaves cache untouched"

# --- run_once: ipify returns garbage (not an IPv4) ---

echo "9.9.9.9" > "$LAST_IP_FILE"
curl() {
    if [[ "$*" == *"-X PUT"* ]]; then echo "200"; else echo "<html>captive portal</html>"; fi
}
run_once
[ "$(cat "$LAST_IP_FILE")" = "9.9.9.9" ] || fail "invalid IP response must not change the cache"
echo "PASS: non-IPv4 response from ipify is rejected, cache untouched"

# --- run_once: Gandi API failure leaves the cache untouched and logs the HTTP status ---

echo "9.9.9.9" > "$LAST_IP_FILE"
curl() {
    if [[ "$*" == *"-X PUT"* ]]; then echo "403"; else echo "5.5.5.5"; fi
}
run_once
[ "$(cat "$LAST_IP_FILE")" = "9.9.9.9" ] || fail "Gandi API failure must not change the cache"
grep -q "HTTP 403" "$LOG_FILE" || fail "error log should include the HTTP status"
echo "PASS: Gandi API failure leaves cache untouched and logs the HTTP status"

# --- require_config: must reject empty values, accept non-empty ---

if (require_config 'gandi_token' ""); then fail "require_config should exit non-zero for an empty value"; fi
echo "PASS: require_config rejects an empty value"

(require_config 'gandi_token' "set") || fail "require_config should accept a non-empty value"
echo "PASS: require_config accepts a non-empty value"

# --- token must never appear in any log line ---

if grep -q "test-token-should-never-be-logged" "$LOG_FILE"; then
    fail "the Gandi token leaked into the logs"
fi
echo "PASS: token never appears in any log output"

echo "All tests passed"
