#!/usr/bin/with-contenv bashio
set -uo pipefail

GANDI_TOKEN=$(bashio::config 'gandi_token')
DOMAIN=$(bashio::config 'domain')
RECORD_NAME=$(bashio::config 'record_name')
TTL=$(bashio::config 'ttl')
CHECK_INTERVAL=$(bashio::config 'check_interval')
LAST_IP_FILE="${LAST_IP_FILE:-/data/last_ip}"

get_public_ip() {
    curl -s --max-time 10 https://api.ipify.org
}

update_gandi_record() {
    local ip="$1"
    local http_code
    http_code=$(curl -s -o /dev/null -w "%{http_code}" \
        -X PUT \
        -H "Authorization: Bearer ${GANDI_TOKEN}" \
        -H "Content-Type: application/json" \
        -d "{\"rrset_values\":[\"${ip}\"],\"rrset_ttl\":${TTL}}" \
        "https://api.gandi.net/v5/livedns/domains/${DOMAIN}/records/${RECORD_NAME}/A")
    [ "$http_code" = "200" ] || [ "$http_code" = "201" ]
}

run_once() {
    local current_ip last_ip
    current_ip=$(get_public_ip)
    if [ -z "$current_ip" ]; then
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
        echo "$current_ip" > "$LAST_IP_FILE"
        bashio::log.info "Gandi record updated successfully"
    else
        bashio::log.error "Failed to update Gandi record"
    fi
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    while true; do
        run_once
        sleep "$CHECK_INTERVAL"
    done
fi
