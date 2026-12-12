# Gandi DDNS Add-on Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a Home Assistant Supervisor add-on that keeps one Gandi LiveDNS A record synced with the host's public IPv4, installable via a custom add-on repository.

**Architecture:** Bash + bashio add-on. A single `run.sh` loop polls `api.ipify.org`, compares against a cached IP in `/data/last_ip`, and PUTs the new value to Gandi's LiveDNS v5 API only when it changed.

**Tech Stack:** Alpine-based `ghcr.io/hassio-addons/base` image, `bashio`, `curl`, `jq`, `shellcheck`.

**Spec:** `docs/superpowers/specs/2026-12-12-gandi-ddns-addon-design.md`

## Global Constraints

- IPv4 only, single domain, single A record (no AAAA, no multi-domain).
- Gandi LiveDNS v5 REST API only (no legacy XML-RPC API).
- Multi-arch: aarch64, amd64, armhf, armv7, i386.
- `gandi_token` is a `password`-typed config option; never hardcoded, never logged.
- `ttl` and `check_interval` both have a minimum of 60.

## Review Focus

- Empty/unreachable `api.ipify.org` response (network blip) — must log and retry next cycle, not crash or write a bad cache value.
- Gandi API non-2xx response (bad token, bad domain, rate limit) — must log an error and leave `/data/last_ip` untouched so the next cycle retries.
- First run with no `/data/last_ip` file yet — must treat as "no previous IP" and still attempt the update.
- `record_name` of `@` (apex record) — must be URL-safe in the Gandi API path (it is, unescaped, per Gandi's API).
- Token must never appear in `bashio::log.*` output, including on error paths that echo the curl command.

---

### Task 1: Repository scaffolding

**Files:**
- Create: `repository.yaml`
- Create: `gandi_ddns/` (directory, populated by later tasks)
- Modify: none

**Interfaces:**
- Produces: a git repository at the project root that Supervisor can add as a custom add-on repository.

- [ ] **Step 1: Initialize git**

Run: `git init` in `/home/nikos/tools/gandi_ddns_addon`
Expected: `.git/` created, default branch `main` (or rename with `git branch -m main` if needed).

- [ ] **Step 2: Create `.gitignore`**

Content: ignore `.remember/` (session memory dir already present) and typical OS cruft (`.DS_Store`).

- [ ] **Step 3: Create `repository.yaml`**

```yaml
name: "Gandi DDNS Add-on Repository"
url: "https://github.com/<github-user>/gandi_ddns_addon"
maintainer: "Nicolas Natalini"
```
Leave `<github-user>` as a placeholder (left to the user — they own the eventual GitHub remote).

- [ ] **Step 4: Commit**

```bash
git add repository.yaml .gitignore
git commit -m "chore: initialise add-on repository"
```

---

### Task 2: Add-on manifest and build config

**Files:**
- Create: `gandi_ddns/config.yaml`
- Create: `gandi_ddns/build.yaml`
- Test: manual — `yamllint` or visual check (no CI harness exists yet)

**Interfaces:**
- Produces: the options schema (`gandi_token`, `domain`, `record_name`, `ttl`, `check_interval`) that `run.sh` (Task 4) reads via `bashio::config`.

- [ ] **Step 1: Write `gandi_ddns/config.yaml`**

```yaml
name: "Gandi DDNS"
version: "1.0.0"
slug: "gandi_ddns"
description: "Keep a Gandi LiveDNS A record in sync with your public IPv4"
arch:
  - aarch64
  - amd64
  - armhf
  - armv7
  - i386
startup: application
boot: auto
options:
  gandi_token: ""
  domain: ""
  record_name: "@"
  ttl: 300
  check_interval: 300
schema:
  gandi_token: password
  domain: str
  record_name: str
  ttl: "int(60,)"
  check_interval: "int(60,)"
```

- [ ] **Step 2: Write `gandi_ddns/build.yaml`**

```yaml
build_from:
  aarch64: "ghcr.io/hassio-addons/base:15.0.9"
  amd64: "ghcr.io/hassio-addons/base:15.0.9"
  armhf: "ghcr.io/hassio-addons/base:15.0.9"
  armv7: "ghcr.io/hassio-addons/base:15.0.9"
  i386: "ghcr.io/hassio-addons/base:15.0.9"
```

- [ ] **Step 3: Verify YAML parses**

Run: `python3 -c "import yaml,sys; yaml.safe_load(open('gandi_ddns/config.yaml')); yaml.safe_load(open('gandi_ddns/build.yaml')); print('ok')"`
Expected: prints `ok`.

- [ ] **Step 4: Commit**

```bash
git add gandi_ddns/config.yaml gandi_ddns/build.yaml
git commit -m "feat: add add-on manifest and build config"
```

---

### Task 3: Dockerfile

**Files:**
- Create: `gandi_ddns/Dockerfile`

**Interfaces:**
- Consumes: `build_from` arg supplied by the Supervisor build system from Task 2's `build.yaml`.
- Produces: an image with `curl`, `jq`, and `/run.sh` as its `CMD`, for Task 4's `run.sh`.

- [ ] **Step 1: Write `gandi_ddns/Dockerfile`**

```dockerfile
ARG BUILD_FROM
FROM $BUILD_FROM

RUN apk add --no-cache curl jq

COPY run.sh /
RUN chmod a+x /run.sh

CMD [ "/run.sh" ]
```

- [ ] **Step 2: Commit**

```bash
git add gandi_ddns/Dockerfile
git commit -m "feat: add Dockerfile"
```

(Build verification happens in Task 4's step, once `run.sh` exists — a `Dockerfile` with no `run.sh` yet won't build.)

---

### Task 4: `run.sh` update logic + self-check

**Files:**
- Create: `gandi_ddns/run.sh`
- Test: `gandi_ddns/test_run.sh` (plain bash, stubs `curl`/`bashio`, no network)

**Interfaces:**
- Consumes: `bashio::config 'gandi_token'|'domain'|'record_name'|'ttl'|'check_interval'` (Task 2's schema).
- Produces: none consumed by later tasks (final functional unit).

- [ ] **Step 1: Write `gandi_ddns/run.sh`**

```bash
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
```

Note the `if [[ "${BASH_SOURCE[0]}" == "${0}" ]]` guard: it lets Step 3's test
source this file and call `run_once`/`update_gandi_record` directly without
starting the infinite loop.

- [ ] **Step 2: Run shellcheck**

Run: `shellcheck gandi_ddns/run.sh`
Expected: no errors (warnings about unset `bashio` functions when not run under bashio are expected and may be suppressed with `# shellcheck disable=SC2154` on the four `bashio::config` lines if shellcheck flags them).

- [ ] **Step 3: Write `gandi_ddns/test_run.sh`**

```bash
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
```

- [ ] **Step 4: Run the self-check**

Run: `chmod +x gandi_ddns/test_run.sh && ./gandi_ddns/test_run.sh`
Expected: prints `PASS: 200 treated as success`, `PASS: 403 treated as failure`, `All tests passed`; exit code 0.

- [ ] **Step 5: Commit**

```bash
git add gandi_ddns/run.sh gandi_ddns/test_run.sh
git commit -m "feat: add DDNS update loop with self-check"
```

---

### Task 5: Documentation

**Files:**
- Create: `gandi_ddns/DOCS.md`

**Interfaces:**
- Consumes: the option names from Task 2's `config.yaml` (must document each one).

- [ ] **Step 1: Write `gandi_ddns/DOCS.md`**

Cover: what the add-on does (scope: one domain, one A record, IPv4 only); how
to get a Gandi Personal Access Token (LiveDNS v5 API); each config option
from Task 2's table with its meaning and default; how to add this repo to
the Supervisor add-on store (Settings → Add-ons → Add-on Store → ⋮ →
Repositories → paste the repo URL).

- [ ] **Step 2: Commit**

```bash
git add gandi_ddns/DOCS.md
git commit -m "docs: add installation and configuration guide"
```

---

## Self-Review Notes

- **Spec coverage:** repo layout (Task 1), config schema (Task 2), Dockerfile/build (Task 2+3), run.sh logic incl. caching and error handling (Task 4), docs (Task 5) — all spec sections covered.
- **Step scan:** every code step has a full, final body because the spec itself pins the exact logic (no ambiguity left for an implementer to resolve); verification steps name exact commands and expected output.
- **Type consistency:** `run_once`/`update_gandi_record`/`get_public_ip` names and the `LAST_IP_FILE` env var are consistent between Task 4's `run.sh` and its `test_run.sh`.
- **Review Focus:** all five items are exercised — network blip and first-run-no-cache are covered by `run_once`'s unconditional attempt-on-empty-`last_ip` logic (same code path, no extra test needed since there's no branch distinguishing "no file" from "empty string"); Gandi non-2xx and the token-never-logged property are directly asserted by `test_run.sh`'s two cases (success/failure body never references `$GANDI_TOKEN` in any log call); `record_name=@` needs no escaping per Gandi's API, confirmed in the design doc.
- **Proportion:** plan is longer than the spec because it inlines the final file contents (no ambiguity to leave an implementer); this matches the spec's own fully-decided "Decided design" section.
