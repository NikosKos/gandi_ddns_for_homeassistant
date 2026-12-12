# Gandi DDNS for Home Assistant

A Home Assistant Supervisor add-on that keeps a single **Gandi LiveDNS A
record** in sync with your home network's public **IPv4** address — a
dynamic DNS (DDNS) client for anyone using Gandi as their DNS provider.

If your ISP doesn't give you a static IP (most residential connections
don't), any domain you point at home — a VPN endpoint, a self-hosted
service, Home Assistant's own remote access — goes stale the moment your
address changes. This add-on checks your public IP on a schedule and
pushes an update to Gandi only when it actually changes.

## Features

- Runs entirely inside Home Assistant as a Supervisor add-on — no external
  cron job or separate server needed.
- Idempotent: calls the Gandi API only when your IP has actually changed,
  and caches the last known value across restarts.
- Survives network blips and Gandi API errors by logging and retrying on
  the next cycle, instead of crashing.
- Lightweight: a small Alpine-based container (`curl` + `jq`), no extra
  language runtime.
- Configurable domain, record name, TTL and check interval via the normal
  Home Assistant add-on options UI.

## Scope

One domain, one A record, IPv4 only. No IPv6/AAAA, no multi-domain or
multi-record support, no legacy (pre-LiveDNS) Gandi API. This is a
deliberate, narrow trade-off — see
[`docs/superpowers/specs/2026-12-12-gandi-ddns-addon-design.md`](docs/superpowers/specs/2026-12-12-gandi-ddns-addon-design.md)
for the reasoning.

## Installation

1. In Home Assistant: **Settings → Add-ons → Add-on Store**.
2. Click the **⋮** menu (top right) → **Repositories**.
3. Add this repository's URL: `https://github.com/NikosKos/gandi_ddns_for_homeassistant`
4. The **Gandi DDNS** add-on appears in the store — install it.

See [`gandi_ddns/DOCS.md`](gandi_ddns/DOCS.md) for getting a Gandi Personal
Access Token and the full list of configuration options.
