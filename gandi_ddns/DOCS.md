# Gandi DDNS

Keeps a single Gandi LiveDNS **A record** in sync with your Home Assistant
host's public **IPv4** address. Scope: one domain, one record, IPv4 only —
no AAAA/IPv6, no multi-domain support.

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
