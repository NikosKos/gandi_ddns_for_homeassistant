# Gandi DDNS Home Assistant Add-on — Design

## Intent

A Home Assistant Supervisor add-on that keeps a Gandi LiveDNS A record in sync
with the host's public IPv4 address, installable by any HA user by adding this
git repository as a custom add-on repository in the Supervisor store.

## Goals

- Store-installable via `repository.yaml` + Supervisor add-on repo mechanism.
- Configurable via the Supervisor UI: Gandi token, domain, record name, TTL,
  check interval.
- Idempotent: only calls the Gandi API when the public IP actually changed.
- Runs continuously as a long-lived add-on service.

## Non-goals / anti-goals

- No IPv6 / AAAA support.
- No multi-domain or multi-record support.
- No support for Gandi's legacy (pre-LiveDNS) API.
- Not a HACS integration / `custom_component`.

## Constraints

- Must follow the standard Supervisor add-on layout (s6-overlay compatible
  base image, `bashio`, `config.yaml` options schema).
- Secrets (Gandi token) only via the add-on's `password`-typed config option,
  never hardcoded or logged.
- Multi-arch: aarch64, amd64, armhf, armv7, i386.

## Approaches considered

1. **Bash + bashio add-on (chosen).** Standard idiom for small community HA
   add-ons. Tiny image (`curl` + `jq` on an Alpine base), minimal moving
   parts for a single HTTP GET + single HTTP PUT per cycle.
2. **Python add-on.** Rejected: heavier base image and packaging for one
   HTTP call per cycle; no functional benefit at this scope.
3. **HACS `custom_component` (integration).** Rejected: different install
   path (HACS, not the Supervisor add-on store) and a different runtime
   model (runs inside HA Core, not its own container/service loop).

## Decided design

**Repo layout**
```
gandi_ddns_addon/
├── repository.yaml
└── gandi_ddns/
    ├── config.yaml      # add-on manifest + options schema
    ├── build.yaml        # per-arch base image mapping
    ├── Dockerfile
    ├── run.sh             # main loop
    └── DOCS.md
```

**Base image:** `ghcr.io/hassio-addons/base` (Alpine + s6-overlay + bashio
preinstalled), one tag per arch in `build.yaml`.

**Config options** (`config.yaml`):

| Option | Type | Default |
|---|---|---|
| `gandi_token` | password | — (required) |
| `domain` | str | — (required) |
| `record_name` | str | `@` |
| `ttl` | int, min 60 | `300` |
| `check_interval` | int (seconds), min 60 | `300` |

**`run.sh` logic:**
1. Read options via `bashio::config`.
2. Loop forever, sleeping `check_interval` seconds between passes.
3. `GET https://api.ipify.org` for the current public IPv4.
4. Compare against the IP cached in `/data/last_ip`.
5. If unchanged: log at debug level, skip the API call.
6. If changed: `PUT https://api.gandi.net/v5/livedns/domains/{domain}/records/{record_name}/A`
   with `Authorization: Bearer {gandi_token}` and body
   `{"rrset_values":["<ip>"],"rrset_ttl":<ttl>}`.
   - HTTP 200/201 → write new IP to `/data/last_ip`, log success.
   - Otherwise → log error, leave cache untouched so it retries next cycle.

**Security:** token read only from `bashio::config`, never echoed to logs or
written to disk.

## Left to the builder

- Exact base image tag/version.
- Exact log message wording.
- Shellcheck compliance of `run.sh`.
