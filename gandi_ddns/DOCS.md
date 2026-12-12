# Gandi DDNS

If your home internet connection has a public IP that changes from time to
time (most residential ISPs do this), any domain name pointed at it goes
stale the moment it changes — your VPN, self-hosted services, or Home
Assistant's own remote access stop resolving until you notice and fix the
DNS record by hand. This add-on watches your public IPv4 address and keeps
one Gandi LiveDNS **A record** updated automatically, so the domain always
points at wherever your box currently is.

**Scope, on purpose:** one domain, one A record, IPv4 only. No AAAA/IPv6,
no multi-domain or multi-record support, no legacy (pre-LiveDNS) Gandi API.
If you need more than that, this add-on isn't it — see the project's
design notes for why.

**How it works:** a small loop checks your public IP against an API
(ipify.org) on a configurable interval. When it hasn't changed, nothing
happens — no needless calls to Gandi. When it has, the add-on pushes the
new value to Gandi's LiveDNS v5 API and caches it, so a restart doesn't
cause a redundant update. Network blips and Gandi API errors are logged
and retried on the next cycle rather than crashing the add-on.

**Runs as:** a lightweight Alpine-based container (`curl` + `jq`, no
Python or other runtime), so it's cheap to run alongside everything else
on your Home Assistant host.

## Getting a Gandi Personal Access Token

1. Log in to [admin.gandi.net](https://admin.gandi.net).
2. Go to your account's **Personal Access Tokens** settings.
3. Create a token with permission to manage the domain's LiveDNS records.
4. Copy it into this add-on's `gandi_token` option below — it is stored by
   the Supervisor, never in this repository.

## Configuration options

| Option | Meaning | Default |
|---|---|---|
| `gandi_token` | Your Gandi Personal Access Token (LiveDNS v5 API). Required. | — |
| `domain` | The domain holding the record to update, e.g. `example.com`. Required. | — |
| `record_name` | The record name to update. Use `@` for the domain apex. | `@` |
| `ttl` | TTL (seconds) set on the record when it's updated. Minimum 60. | `300` |
| `check_interval` | How often (seconds) to check your public IP. Minimum 60. | `300` |

## Installing from this repository

1. In Home Assistant: **Settings → Add-ons → Add-on Store**.
2. Click the **⋮** menu (top right) → **Repositories**.
3. Paste this repository's URL and click **Add**.
4. The **Gandi DDNS** add-on now appears in the store — install it, fill in
   the options above, and start it.
