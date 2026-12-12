#!/usr/bin/with-contenv bashio
set -uo pipefail

GANDI_TOKEN=$(bashio::config 'gandi_token')
DOMAIN=$(bashio::config 'domain')
RECORD_NAME=$(bashio::config 'record_name')
TTL=$(bashio::config 'ttl')
CHECK_INTERVAL=$(bashio::config 'check_interval')
LAST_IP_FILE="${LAST_IP_FILE:-/data/last_ip}"
LAST_HTTP_CODE=""

require_config() {
    local name="$1" value="$2"
    if [ -z "$value" ]; then
        bashio::log.error "Required option '${name}' is not set"
        exit 1
    fi
}

get_public_ip() {
    curl -sf --max-time 10 https://api.ipify.org || true
}

is_valid_ipv4() {
    [[ "$1" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]
}

update_gandi_record() {
    local ip="$1"
    LAST_HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" --max-time 30 \
        -X PUT \
        -H "Authorization: Bearer ${GANDI_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{\"rrset_values\":[\"${ip}\"],\"rrset_ttl\":${TTL}}" \
        "https://api.gandi.net/v5/livedns/domains/${DOMAIN}/records/${RECORD_NAME}/A") || LAST_HTTP_CODE=""
    [ "$LAST_HTTP_CODE" = "200" ] || [ "$LAST_HTTP_CODE" = "201" ]
}

run_once() {
    local current_ip last_ip
    current_ip=$(get_public_ip) || current_ip=""
    if ! is_valid_ipv4 "$current_ip"; then
        bashio::log.warning "Could not determine public IP, retrying next cycle"
        return
    fi
    last_ip=""
    [ -f "$LAST_IP_FILE" ] && last_ip=$(cat "$LAST_IP_FILE")
    if [ "$current_ip" = "$last_ip" ]; then
        bashio::log.debug "IP unchanged (${current_ip})"
        return
    fi
    bashio::log.info "IP changed (${last_ip:-none} -> ${current_ip}), updating Gandi record"
    if update_gandi_record "$current_ip"; then
        if echo "$current_ip" > "$LAST_IP_FILE"; then
            bashio::log.info "Gandi record updated successfully"
        else
            bashio::log.error "Gandi record updated but failed to persist the cache file"
        fi
    else
        bashio::log.error "Failed to update Gandi record (HTTP ${LAST_HTTP_CODE:-no response})"
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    require_config 'gandi_token' "$GANDI_TOKEN"
    require_config 'domain' "$DOMAIN"
    while true; do
        run_once
        sleep "$CHECK_INTERVAL"
    done
fi
