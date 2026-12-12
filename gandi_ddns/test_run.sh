#!/usr/bin/env bash
set -euo pipefail

# Stub bashio so run.sh can be sourced outside a HA container.
bashio::config() { echo "stub-${1}"; }
bashio::log.info() { :; }
bashio::log.warning() { :; }
bashio::log.error() { :; }
bashio::log.debug() { :; }

export LAST_IP_FILE
LAST_IP_FILE="$(mktemp)"
trap 'rm -f "$LAST_IP_FILE"' EXIT

# shellcheck source=gandi_ddns/run.sh
source "$(dirname "$0")/run.sh"

GANDI_TOKEN="test-token"
DOMAIN="example.com"
RECORD_NAME="@"
TTL=300

# Test 1: update_gandi_record returns success on HTTP 200.
curl() { echo "200"; }
if update_gandi_record "1.2.3.4"; then
    echo "PASS: 200 treated as success"
else
    echo "FAIL: 200 should be success"; exit 1
fi

# Test 2: update_gandi_record returns failure on HTTP 403.
curl() { echo "403"; }
if update_gandi_record "1.2.3.4"; then
    echo "FAIL: 403 should be failure"; exit 1
else
    echo "PASS: 403 treated as failure"
fi

echo "All tests passed"
