#!/usr/bin/env bash
# DailyBriefDashboard — new user onboarding script
# Usage: ./setup.sh [--doctor] [--dry-run] [--yes] [--allow-unverified]
#
# --doctor    Run preflight checks only; print results and exit. No mutations.
# --dry-run   Narrate every step but make no changes.
# --yes       Skip the 3-second preview (useful for CI / returning users).
# --allow-unverified  Pull the image tag when its release published no digest.
#
# Bash 3.2 compatible (macOS ships bash 3.2).

set -euo pipefail

# ---------- Constants ----------

SETUP_SCHEMA_VERSION="1.3.1"
IMAGE_TAG="${IMAGE_TAG:-latest}"
IMAGE_REPO="ghcr.io/hornjason/daily-brief-dashboard"
IMAGE_REF="${IMAGE_REPO}:${IMAGE_TAG}"
PORT="${PORT:-7777}"
# Host port for the in-container VNC (always 6080 inside). Set it to run a
# second install beside one already using 6080, as upgrade.sh does.
VNC_PORT="${VNC_PORT:-6080}"
CONTAINER_NAME="${CONTAINER_NAME:-pai-dashboard}"
DASHBOARD_URL="http://localhost:${PORT}/dashboard/setup"
HEALTH_URL="http://localhost:${PORT}/api/aes"
# Every file setup fetches comes from the release it installs, never from the
# public repo's main branch, which no release step updates (#2427).
release_asset_url() {
  case "$IMAGE_TAG" in
    v[0-9]*-*) printf 'https://github.com/hornjason/daily-brief-dashboard/releases/latest/download/%s\n' "$1" ;;
    v[0-9]*) printf 'https://github.com/hornjason/daily-brief-dashboard/releases/download/%s/%s\n' "$IMAGE_TAG" "$1" ;;
    *) printf 'https://github.com/hornjason/daily-brief-dashboard/releases/latest/download/%s\n' "$1" ;;
  esac
}
ENV_EXAMPLE_URL="$(release_asset_url default.env.example)"
COMPOSE_URL="$(release_asset_url docker-compose.yml)"
MIN_MACHINE_RAM_MB=4096
MIN_HOST_RAM_MB=4096
MIN_DISK_MB=5120
MIN_CPU_CORES=2

# Named exit codes (referenced by BATS tests)
E_OK=0
E_UNSUPPORTED_OS=1
E_NO_PODMAN=10
E_MACHINE_STOPPED=11
E_LOW_RAM=12
E_LOW_DISK=13
E_PORT_IN_USE=14
E_GHCR_AUTH=15
# shellcheck disable=SC2034  # reserved for future schema-version drift check
E_SCHEMA_MISMATCH=16
E_NO_HOST_RAM=17
E_UNVERIFIED_IMAGE=18

# Flags
DOCTOR=0
DRY_RUN=0
ASSUME_YES=0
ALLOW_UNVERIFIED=0
DIGEST_RE='^sha256:[0-9a-f]{64}$'

# Runtime state
OS_TYPE=""
# shellcheck disable=SC2034
COMPOSE_CMD=()

# ---------- UI helpers ----------

say()  { printf '  %s\n' "$1"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$1"; }
bad()  { printf '  \033[31m✗\033[0m %s\n' "$1" >&2; }
warn() { printf '  \033[33m!\033[0m %s\n' "$1"; }
hdr()  { printf '\n\033[1m%s\033[0m\n' "$1"; }

die() {
  # die <exit-code> <multi-line message>
  local code="$1"
  shift
  printf '\n' >&2
  # Print each subsequent arg as its own line
  while [[ $# -gt 0 ]]; do
    printf '%s\n' "$1" >&2
    shift
  done
  printf '\n' >&2
  exit "$code"
}

# ---------- Flag parsing ----------

while [[ $# -gt 0 ]]; do
  case "$1" in
    --doctor)  DOCTOR=1 ;;
    --dry-run) DRY_RUN=1 ;;
    --yes|-y)  ASSUME_YES=1 ;;
    --allow-unverified) ALLOW_UNVERIFIED=1 ;;
    -h|--help)
      sed -n '2,11p' "$0"
      exit 0
      ;;
    *)
      bad "Unknown flag: $1"
      exit 2
      ;;
  esac
  shift
done

# ---------- Preview (interactive) ----------

preview() {
  if [[ "$ASSUME_YES" -eq 1 || "$DOCTOR" -eq 1 || ! -t 0 ]]; then
    return 0
  fi
  hdr "DailyBriefDashboard setup v${SETUP_SCHEMA_VERSION}"
  say "This will:"
  say "  1. Check prerequisites (Podman, RAM, disk, port ${PORT})"
  say "  2. Create ./data/config, ./data/cache, ./data/rh-profile"
  say "  3. Copy defaults.env to .env (or append new keys if .env exists)"
  say "  4. Pull the container image from GHCR"
  say "  5. Start the container via compose"
  say "  6. Open the setup wizard in your browser"
  say ""
  say "Starting in 3 seconds — Ctrl-C to cancel."
  sleep 3
}

# ---------- Preflight ----------

detect_os() {
  local uname_s
  uname_s="$(uname -s 2>/dev/null || echo unknown)"
  case "$(printf '%s' "$uname_s" | tr '[:upper:]' '[:lower:]')" in
    darwin) OS_TYPE="darwin" ;;
    linux)  OS_TYPE="linux"  ;;
    *)
      die "$E_UNSUPPORTED_OS" \
        "✗ Unsupported OS: $uname_s" \
        "  This script supports macOS and Linux only."
      ;;
  esac
  ok "OS: $OS_TYPE"
}

check_podman() {
  if ! command -v podman >/dev/null 2>&1; then
    die "$E_NO_PODMAN" \
      "✗ Podman not found." \
      "  macOS:  brew install podman" \
      "          OR download Podman Desktop: https://podman-desktop.io" \
      "  Linux:  sudo apt install podman   (Ubuntu/Debian)" \
      "          sudo dnf install podman   (RHEL/Fedora)" \
      "Re-run this script after installing Podman."
  fi
  ok "podman found"
}

check_podman_machine() {
  # macOS only — Linux runs podman natively
  if [[ "$OS_TYPE" != "darwin" ]]; then
    return 0
  fi

  local list_json
  list_json="$(podman machine list --format json 2>/dev/null || echo '[]')"

  if [[ "$list_json" == "[]" || -z "$list_json" ]]; then
    die "$E_MACHINE_STOPPED" \
      "✗ No Podman machine found." \
      "  Fix: podman machine init && podman machine start" \
      "Re-run this script after creating the machine."
  fi

  # Extract "Running": true from any entry (bash 3.2 — no jq dependency assumed)
  if ! printf '%s' "$list_json" | grep -q '"Running":[[:space:]]*true'; then
    die "$E_MACHINE_STOPPED" \
      "✗ Podman machine is not running." \
      "  Fix: podman machine start" \
      "Re-run this script after starting the machine."
  fi

  ok "podman machine is running"
}

check_podman_machine_ram() {
  if [[ "$OS_TYPE" != "darwin" ]]; then
    return 0
  fi

  local inspect_json mem_mb
  inspect_json="$(podman machine inspect --format json 2>/dev/null || echo '')"

  # Memory field is reported in MiB by podman (e.g. "Memory": 2048)
  mem_mb="$(printf '%s' "$inspect_json" \
    | tr -d '\n' \
    | grep -oE '"Memory"[[:space:]]*:[[:space:]]*[0-9]+' \
    | head -n1 \
    | grep -oE '[0-9]+$' || echo "0")"

  if [[ -z "$mem_mb" || "$mem_mb" -eq 0 ]]; then
    return 0
  fi

  if [[ "$mem_mb" -lt "$MIN_MACHINE_RAM_MB" ]]; then
    die "$E_LOW_RAM" \
      "✗ Podman machine RAM: ${mem_mb}MB — minimum required is ${MIN_MACHINE_RAM_MB}MB (4GB)." \
      "  The container uses 2GB for shared memory alone and may crash below this." \
      "" \
      "  Fix (stop machine first):" \
      "    podman machine stop" \
      "    podman machine set --memory ${MIN_MACHINE_RAM_MB}" \
      "    podman machine start" \
      "" \
      "  Or via Podman Desktop:" \
      "    Settings → Resources → Podman Machine → Memory → set to ${MIN_MACHINE_RAM_MB}MB → Apply & Restart" \
      "" \
      "  Docs: https://docs.podman.io/en/latest/markdown/podman-machine-set.1.html" \
      "Re-run this script after increasing memory."
  fi

  ok "podman machine RAM: ${mem_mb}MB"
}

check_disk() {
  # df -k returns 1K blocks. Column 4 is "available" on both macOS and Linux.
  local avail_kb avail_mb
  avail_kb="$(df -k . 2>/dev/null | awk 'NR==2 {print $4}')"
  if [[ -z "$avail_kb" ]]; then
    warn "Could not read disk free space — skipping check."
    return 0
  fi
  avail_mb=$((avail_kb / 1024))
  if [[ "$avail_mb" -lt "$MIN_DISK_MB" ]]; then
    local avail_gb
    avail_gb=$((avail_mb / 1024))
    die "$E_LOW_DISK" \
      "✗ Insufficient disk space: ${avail_gb}GB available, 5GB required." \
      "  Free up space and re-run."
  fi
  ok "disk free: $((avail_mb / 1024))GB"
}

check_host_ram() {
  local ram_mb=0
  if [[ "$OS_TYPE" == "darwin" ]]; then
    local bytes
    bytes="$(sysctl -n hw.memsize 2>/dev/null || echo 0)"
    ram_mb=$((bytes / 1048576))
  elif [[ "$OS_TYPE" == "linux" ]]; then
    local kb
    kb="$(awk '/^MemTotal:/ {print $2}' /proc/meminfo 2>/dev/null || echo 0)"
    ram_mb=$((kb / 1024))
  fi

  if [[ "$ram_mb" -eq 0 ]]; then
    warn "Could not read host RAM — skipping check."
    return 0
  fi

  if [[ "$ram_mb" -lt "$MIN_HOST_RAM_MB" ]]; then
    local ram_gb=$((ram_mb / 1024))
    die "$E_NO_HOST_RAM" \
      "✗ Host RAM: ${ram_gb}GB — minimum 4GB required."
  fi
  ok "host RAM: $((ram_mb / 1024))GB"
}

check_cpu() {
  local cores=0
  if [[ "$OS_TYPE" == "darwin" ]]; then
    cores="$(sysctl -n hw.ncpu 2>/dev/null || echo 0)"
  else
    cores="$(nproc 2>/dev/null || echo 0)"
  fi
  if [[ "$cores" -gt 0 && "$cores" -lt "$MIN_CPU_CORES" ]]; then
    warn "CPU cores: ${cores} — ${MIN_CPU_CORES}+ recommended (continuing)."
  else
    ok "CPU cores: ${cores}"
  fi
}

# 0 = in use, 1 = free, 2 = no tool to tell.
port_in_use() {
  local port="$1"
  if command -v lsof >/dev/null 2>&1; then
    lsof -i ":${port}" -sTCP:LISTEN >/dev/null 2>&1 && return 0
    return 1
  elif command -v ss >/dev/null 2>&1; then
    ss -tlnp 2>/dev/null | grep -q ":${port} " && return 0
    return 1
  fi
  return 2
}

check_port() {
  local rc=0
  port_in_use "$PORT" || rc=$?
  if [[ "$rc" -eq 2 ]]; then
    warn "Neither lsof nor ss found — skipping port check."
    return 0
  fi
  if [[ "$rc" -eq 0 ]]; then
    die "$E_PORT_IN_USE" \
      "✗ Port ${PORT} is already in use." \
      "  Check what's running: lsof -i :${PORT}" \
      "  If it's a previous dashboard container: podman stop ${CONTAINER_NAME}"
  fi
  ok "port ${PORT} is free"

  rc=0
  port_in_use "$VNC_PORT" || rc=$?
  if [[ "$rc" -eq 0 ]]; then
    die "$E_PORT_IN_USE" \
      "✗ VNC port ${VNC_PORT} is already in use." \
      "  Check what's running: lsof -i :${VNC_PORT}" \
      "  To run beside another install, pick a free one: VNC_PORT=6090 ./setup.sh"
  fi
  ok "VNC port ${VNC_PORT} is free"
}

check_ghcr() {
  # Skipped — podman pull gives a clear error if GHCR is unreachable.
  # A preflight curl check here is redundant and fragile (401 vs 000 vs firewall rules).
  :
}

detect_compose() {
  # Informational only — startup uses podman run directly.
  # Detected command is reported so users know what to use for manual management.
  if podman compose version >/dev/null 2>&1; then
    ok "compose available: podman compose (for manual management)"
  elif command -v podman-compose >/dev/null 2>&1; then
    ok "compose available: podman-compose (for manual management)"
  elif command -v docker >/dev/null 2>&1 && docker compose version >/dev/null 2>&1; then
    ok "compose available: docker compose (for manual management)"
  else
    say "No compose tool found — that's fine, setup uses podman run directly"
  fi
}

run_preflight() {
  hdr "Preflight checks"
  detect_os
  check_podman
  check_podman_machine
  check_podman_machine_ram
  check_disk
  check_host_ram
  check_cpu
  check_port
  check_ghcr
  detect_compose
}

# ---------- Scaffold ----------

scaffold_dirs() {
  hdr "Scaffolding data directories"
  local d
  for d in ./data/config ./data/cache ./data/rh-profile; do
    if [[ -d "$d" ]]; then
      ok "exists: $d"
    else
      if [[ "$DRY_RUN" -eq 1 ]]; then
        say "(dry-run) would create: $d"
      else
        mkdir -p "$d"
        chmod 700 "$d"
        ok "created: $d"
      fi
    fi
  done
}

scaffold_env() {
  hdr "Environment file"
  if [[ ! -f defaults.env ]]; then
    # When invoked via curl pipe the file won't be present locally.
    # Fetch it from the release so the script is self-contained.
    say "Fetching defaults.env from GitHub..."
    if command -v curl >/dev/null 2>&1 && \
       curl -fsSL "$ENV_EXAMPLE_URL" -o defaults.env 2>/dev/null; then
      ok "Downloaded defaults.env"
    else
      warn "defaults.env not found and could not be downloaded — skipping env scaffold."
      return 0
    fi
  fi

  if [[ ! -f .env ]]; then
    if [[ "$DRY_RUN" -eq 1 ]]; then
      say "(dry-run) would copy defaults.env → .env"
    else
      # A fresh install names no project: the upgrade value is not copied, and a
      # marker keeps a later run from writing it as if this were an upgrade (#1645).
      grep -v '^VERTEX_PROJECT_ID_UPGRADE=' defaults.env > .env || true
      printf '\n# fresh-install: no Vertex project yet. Set VERTEX_PROJECT_ID=<your-gcp-project> to use AI briefs.\n' >> .env
      chmod 600 .env
      ok "Created .env from template"
    fi
    return 0
  fi

  # .env exists — append any missing keys from defaults.env (preserve existing values)
  local line key appended=0
  while IFS= read -r line; do
    # Skip blanks and comments
    case "$line" in
      ''|\#*) continue ;;
    esac
    # Extract KEY from KEY=value
    key="${line%%=*}"
    # The upgrade value is read below, never copied into .env as a setting.
    [[ "$key" == "VERTEX_PROJECT_ID_UPGRADE" ]] && continue
    # Skip if KEY already present in .env (allow surrounding whitespace)
    if grep -qE "^[[:space:]]*${key}=" .env 2>/dev/null; then
      continue
    fi
    if [[ "$DRY_RUN" -eq 1 ]]; then
      say "(dry-run) would append missing key: $key"
    else
      printf '\n%s\n' "$line" >> .env
      chmod 600 .env
      say "appended missing key: $key"
      appended=1
    fi
  done < defaults.env

  # Upgrade: VERTEX_PROJECT_ID has no shipped default any more (#1645). An
  # existing .env that names no project relied on the old implicit one, so write
  # it explicitly, once: the legacy GOOGLE_CLOUD_PROJECT if the install set one,
  # else the project it was running on. Visible, one line to change.
  if ! grep -qE '^[[:space:]]*VERTEX_PROJECT_ID=.+' .env 2>/dev/null &&
     ! grep -q '^# fresh-install: no Vertex project yet' .env 2>/dev/null; then
    local legacy upgrade
    upgrade="$(grep -E '^VERTEX_PROJECT_ID_UPGRADE=.+' defaults.env | tail -1 | cut -d= -f2- || true)"
    legacy="$(grep -E '^[[:space:]]*GOOGLE_CLOUD_PROJECT=.+' .env 2>/dev/null | tail -1 | cut -d= -f2- || true)"
    if [[ "$DRY_RUN" -eq 1 ]]; then
      say "(dry-run) would write VERTEX_PROJECT_ID=${legacy:-$upgrade}"
    else
      printf '\n# The Vertex AI project (#1645): change this line to move projects.\nVERTEX_PROJECT_ID=%s\n' "${legacy:-$upgrade}" >> .env
      chmod 600 .env
      say "wrote VERTEX_PROJECT_ID=${legacy:-$upgrade} (change this line to use another project)"
      appended=1
    fi
  fi

  if [[ "$appended" -eq 0 && "$DRY_RUN" -eq 0 ]]; then
    ok ".env already has all keys from defaults.env"
  fi
}

# ---------- Large install check ----------

check_large_install() {
  # Skip in non-interactive mode (piped input, --yes, or --doctor)
  if [[ ! -t 0 || "$ASSUME_YES" -eq 1 || "$DOCTOR" -eq 1 || "$DRY_RUN" -eq 1 ]]; then
    return 0
  fi
  # Skip if already configured
  if grep -qE "^MEM_LIMIT=" .env 2>/dev/null; then
    return 0
  fi

  hdr "Install size"
  say "Standard install supports up to ~150 accounts (8GB memory)."
  say "Large installs (150+ accounts) need 16GB memory and higher resource limits."
  printf '\n  Will you be managing more than 150 accounts? [y/N] '
  read -r answer
  case "$answer" in
    [yY]|[yY][eE][sS])
      printf '\nMEM_LIMIT=16g\nMAX_RSS_MB=12288\nCPU_LIMIT=4\n' >> .env
      ok "Large install configured (16GB memory, 12GB RSS threshold, 4 CPUs)"
      ;;
    *)
      ok "Standard install (8GB memory)"
      ;;
  esac
}

# ---------- Container start ----------

# Pin IMAGE_REF to the digest the release published (#1046). A tag is a mutable
# pointer into the registry; pulling BY digest makes podman refuse any manifest
# that does not hash to it. Only `latest` and a released vX.Y.Z have a published
# digest (image-digest.txt on the public release). Anything else, or a release
# that published none, is unverified: refuse unless --allow-unverified. A digest
# that is not a digest is always a refusal.
pin_image_ref() {
  local digest=""
  case "$IMAGE_TAG" in
    v[0-9]*-*) ;;   # a pre-release has no public release
    latest|v[0-9]*)
      local raw rc=0 url code
      url="$(release_asset_url image-digest.txt)"
      raw="$(curl -fsSL "$url" 2>/dev/null)" || rc=$?
      if [[ "$rc" -ne 0 ]]; then
        # curl's exit code does not say whether the asset is absent: a 404 has
        # come back as 22 and as 56 (curl 8.7.1, #2855). Ask for the HTTP
        # status instead: 404 is "no digest published"; anything else (no
        # status, a 5xx) is the fetch failing, which says nothing about the
        # release, so --allow-unverified must not pass it.
        raw=""
        code="$(curl -sSL -o /dev/null -w '%{http_code}' "$url" 2>/dev/null)" || true
        if [[ "$code" != "404" ]]; then
          die "$E_UNVERIFIED_IMAGE" \
            "✗ Could not fetch image-digest.txt for ${IMAGE_TAG} (curl exit ${rc}, HTTP ${code:-000})." \
            "  Nothing was pulled. This is a network failure, not a release without a digest: retry."
        fi
      fi
      digest="$(printf '%s' "$raw" | tr -d '[:space:]')"
      ;;
  esac
  if [[ -z "$digest" ]]; then
    if [[ "$ALLOW_UNVERIFIED" -eq 1 ]]; then
      warn "no image digest published for ${IMAGE_TAG}: pulling $IMAGE_REF UNVERIFIED (--allow-unverified)"
      return 0
    fi
    die "$E_UNVERIFIED_IMAGE" \
      "✗ No image digest is published for ${IMAGE_TAG}, so the image cannot be verified." \
      "  Nothing was pulled. Re-run with --allow-unverified to pull the tag without a check," \
      "  or set IMAGE_TAG to a release that publishes image-digest.txt."
  fi
  if ! [[ "$digest" =~ $DIGEST_RE ]]; then
    die "$E_UNVERIFIED_IMAGE" \
      "✗ The digest published for ${IMAGE_TAG} is malformed: '${digest:0:80}'." \
      "  Nothing was pulled."
  fi
  IMAGE_REF="${IMAGE_REPO}@${digest}"
  if [[ "$IMAGE_TAG" == "latest" ]]; then
    # "latest" here is the latest PROMOTED release (releases/latest skips a
    # pre-release), which can trail the :latest image tag until promotion.
    ok "image pinned to the digest of the latest promoted release"
  else
    ok "image pinned to the digest published for ${IMAGE_TAG}"
  fi
}

pull_image() {
  hdr "Pulling container image"
  pin_image_ref
  if [[ "$DRY_RUN" -eq 1 ]]; then
    say "(dry-run) would run: podman pull $IMAGE_REF"
    return 0
  fi
  say "Pulling $IMAGE_REF (this may take a few minutes)..."
  if podman pull "$IMAGE_REF"; then
    ok "image pulled"
  else
    if [[ "$IMAGE_REF" == *@sha256:* ]]; then
      die "$E_GHCR_AUTH" \
        "✗ Image pull failed for $IMAGE_REF." \
        "  Check your network connection. If it persists, the registry may be serving an image that does not match the published digest: do not retry with --allow-unverified."
    fi
    die "$E_GHCR_AUTH" \
      "✗ Image pull failed. Check your network connection and try again."
  fi
}

# An install made before #2427 downloaded a compose file that published the
# no-login dashboard (7777) and the passwordless VNC screen (6080) on every
# interface. Bind any such line to 127.0.0.1, keeping the original as .bak.
loopback_compose_ports() {
  local f="$1" tmp
  [[ -f "$f" ]] || return 0
  tmp="${f}.loopback.$$"
  # A bare, 0.0.0.0 or [::] host; an optional /tcp or /udp; an optional trailing comment.
  if ! sed -E "s/^([[:space:]]*-[[:space:]]*[\"']?)(0\.0\.0\.0:|\[::\]:)?([^]:\"'[:space:][]+:(7777|6080)(\/(tcp|udp))?[\"']?[[:space:]]*(#.*)?)\$/\1127.0.0.1:\3/" "$f" > "$tmp"; then
    rm -f "$tmp"
    warn "could not read $f to check its ports"
    return 0
  fi
  if cmp -s "$f" "$tmp"; then
    rm -f "$tmp"
    return 0
  fi
  if [[ "${DRY_RUN:-0}" -eq 1 ]]; then
    rm -f "$tmp"
    say "(dry-run) would bind the open ports in $f to 127.0.0.1"
    return 0
  fi
  cp "$f" "${f}.bak"
  mv "$tmp" "$f"
  warn "$f published the dashboard or VNC on every interface; bound to 127.0.0.1 (original kept as ${f}.bak)"
}

scaffold_compose() {
  # Download docker-compose.yml for post-install management (podman compose up/down).
  # Not used for initial startup — setup always uses podman run directly.
  if [[ -f docker-compose.yml ]]; then
    loopback_compose_ports docker-compose.yml
    ok "docker-compose.yml present"
    return 0
  fi
  if [[ "$DRY_RUN" -eq 1 ]]; then
    say "(dry-run) would fetch docker-compose.yml from $COMPOSE_URL"
    return 0
  fi
  say "Fetching docker-compose.yml from GitHub..."
  if curl -fsSL "$COMPOSE_URL" -o docker-compose.yml 2>/dev/null; then
    # The latest release can still serve the open-port file (before this
    # release is promoted), so a fresh download is rebound too (#2428).
    loopback_compose_ports docker-compose.yml
    ok "Downloaded docker-compose.yml"
  else
    warn "Could not download docker-compose.yml — you can fetch it later from $COMPOSE_URL"
  fi
}

start_container() {
  hdr "Starting container"
  if [[ "$DRY_RUN" -eq 1 ]]; then
    say "(dry-run) would run: podman run -d --name $CONTAINER_NAME -p 127.0.0.1:${PORT}:7777 $IMAGE_REF"
    return 0
  fi

  # Remove any existing container with the same name (idempotent rerun).
  podman rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true

  # Always use podman run directly — reliable on every platform regardless of
  # compose tool availability. docker-compose.yml is provided for manual
  # management after setup (podman compose up/down/logs).
  local vol_flag
  if [[ "$OS_TYPE" == "linux" ]]; then
    vol_flag="$(pwd)/data:/data:z"
  else
    vol_flag="$(pwd)/data:/data"
  fi

  # Build env-file arg only if .env exists (challenge mode skips it)
  local env_file_arg=()
  if [[ -f .env ]]; then
    env_file_arg=(--env-file .env)
  fi

  # Read memory limit from .env (large installs set MEM_LIMIT=16g)
  local mem_limit="8g"
  if grep -qE "^MEM_LIMIT=" .env 2>/dev/null; then
    mem_limit="$(grep -E '^MEM_LIMIT=' .env | cut -d= -f2)"
  fi

  podman run -d \
    --name "$CONTAINER_NAME" \
    --restart unless-stopped \
    -p "127.0.0.1:${PORT}:7777" \
    -p "127.0.0.1:${VNC_PORT}:6080" \
    -v "$vol_flag" \
    -e PORT=7777 \
    -e CONFIG_DIR=/data/config \
    -e CACHE_DIR=/data/cache \
    -e RH_PROFILE_DIR=/data/rh-profile \
    -e UNIFIED_INTELLIGENCE=true \
    ${env_file_arg[@]+"${env_file_arg[@]}"} \
    --shm-size 2g \
    --memory "$mem_limit" \
    "$IMAGE_REF"
  ok "container started on port ${PORT}"
}

wait_healthy() {
  hdr "Waiting for dashboard to be healthy"
  if [[ "$DRY_RUN" -eq 1 ]]; then
    say "(dry-run) would poll $HEALTH_URL for up to 30s"
    return 0
  fi
  local i
  for i in $(seq 1 30); do
    if curl -sf "$HEALTH_URL" >/dev/null 2>&1; then
      ok "dashboard healthy after ${i}s"
      return 0
    fi
    printf '.'
    sleep 1
  done
  printf '\n'
  warn "Dashboard did not respond within 30s — check 'podman logs ${CONTAINER_NAME}'."
  return 1
}

select_region() {
  # BKL-HERO-01 Phase 1 — interactive region selection on first boot.
  # Skips silently for returning users (enabledRegions already persisted) and
  # narrates only in --dry-run. Bash 3.2 compatible: indexed arrays, grep/sed
  # JSON parsing (no jq dependency).
  hdr "Region selection"

  if [[ "$DRY_RUN" -eq 1 ]]; then
    say "(dry-run) would prompt for region selection"
    return 0
  fi

  local access_resp
  access_resp="$(curl -sf "http://localhost:${PORT}/api/regions/access" 2>/dev/null || echo '')"
  if [[ -n "$access_resp" ]] && printf '%s' "$access_resp" | grep -q '"enabledRegions"'; then
    ok "Region already configured — skipping."
    return 0
  fi

  local catalog_resp
  catalog_resp="$(curl -sf "http://localhost:${PORT}/api/regions/catalog" 2>/dev/null || echo '')"
  if [[ -z "$catalog_resp" ]]; then
    warn "Could not fetch region catalog — skipping region selection. Configure later in the dashboard."
    return 0
  fi

  # Parse the regions array. Strategy: collapse to one line, split on `},{`, then
  # for each region object extract id, label, and selectable. Bash 3.2 — indexed
  # arrays only. We accumulate parallel arrays of id/label for selectable regions.
  local flat
  flat="$(printf '%s' "$catalog_resp" | tr -d '\n')"

  declare -a region_ids
  declare -a region_labels
  region_ids=()
  region_labels=()

  # Split on region object boundaries. Each object has at minimum: "id":"...","label":"...","selectable":true|false
  local objects
  objects="$(printf '%s' "$flat" | sed -e 's/},[[:space:]]*{/}\
{/g')"

  local obj id label selectable
  # A chunk may lack any of these fields (a nested object, the array wrapper): grep then
  # exits 1, and under pipefail + set -e that would end the script. `|| true` leaves the
  # field empty, and the check below skips a chunk with no id or no selectable:true (#3056).
  while IFS= read -r obj; do
    [[ -z "$obj" ]] && continue
    id="$(printf '%s' "$obj" | grep -oE '"id"[[:space:]]*:[[:space:]]*"[^"]*"' | head -n1 | sed -e 's/.*"id"[[:space:]]*:[[:space:]]*"//' -e 's/"$//' || true)"
    label="$(printf '%s' "$obj" | grep -oE '"label"[[:space:]]*:[[:space:]]*"[^"]*"' | head -n1 | sed -e 's/.*"label"[[:space:]]*:[[:space:]]*"//' -e 's/"$//' || true)"
    selectable="$(printf '%s' "$obj" | grep -oE '"selectable"[[:space:]]*:[[:space:]]*(true|false)' | head -n1 | grep -oE '(true|false)$' || true)"
    if [[ -n "$id" && "$selectable" == "true" ]]; then
      region_ids[${#region_ids[@]}]="$id"
      region_labels[${#region_labels[@]}]="${label:-$id}"
    fi
  done <<< "$objects"

  local n=${#region_ids[@]}
  if [[ "$n" -eq 0 ]]; then
    warn "No selectable regions in catalog — skipping. Configure regions in the dashboard."
    return 0
  fi

  say "Select your region:"
  local i
  for ((i=0; i<n; i++)); do
    printf '    %d) %s\n' "$((i + 1))" "${region_labels[$i]}"
  done

  local choice chosen_id chosen_label
  while true; do
    printf '  Select your region [1-%d]: ' "$n"
    if ! IFS= read -r choice; then
      warn "No input received — skipping region selection."
      return 0
    fi
    if [[ "$choice" =~ ^[0-9]+$ ]] && [[ "$choice" -ge 1 && "$choice" -le "$n" ]]; then
      chosen_id="${region_ids[$((choice - 1))]}"
      chosen_label="${region_labels[$((choice - 1))]}"
      break
    fi
    bad "Invalid selection: '$choice'. Enter a number between 1 and $n."
  done

  local select_resp
  select_resp="$(curl -sf -X POST "http://localhost:${PORT}/api/regions/select" \
    -H 'Content-Type: application/json' \
    -d "{\"regionId\":\"${chosen_id}\"}" 2>/dev/null || echo '')"
  if [[ -n "$select_resp" ]] && printf '%s' "$select_resp" | grep -q '"ok"[[:space:]]*:[[:space:]]*true'; then
    ok "Region configured: ${chosen_label}"
  else
    bad "Failed to set region. You can configure it in the dashboard."
  fi
}

open_browser() {
  if [[ "$DRY_RUN" -eq 1 ]]; then
    say "(dry-run) would open $DASHBOARD_URL"
    return 0
  fi
  case "$OS_TYPE" in
    darwin) open "$DASHBOARD_URL" 2>/dev/null || say "Open: $DASHBOARD_URL" ;;
    linux)  xdg-open "$DASHBOARD_URL" 2>/dev/null || say "Open: $DASHBOARD_URL" ;;
  esac
}

print_success() {
  hdr "Setup complete"
  printf '  ✓ DailyBriefDashboard is running at http://localhost:%s\n' "$PORT"
  printf '  ✓ Setup wizard opened at %s\n' "$DASHBOARD_URL"
  printf '\n'
  printf '  Next: Complete the wizard to configure OAuth, Google Drive, and your customers.\n'
  printf '  Full setup guide: https://github.com/hornjason/daily-brief-dashboard#readme\n'
}

# ---------- Main ----------

main() {
  preview
  run_preflight

  if [[ "$DOCTOR" -eq 1 ]]; then
    hdr "Doctor summary"
    ok "All checks passed — schema v${SETUP_SCHEMA_VERSION}"
    exit "$E_OK"
  fi

  scaffold_dirs
  scaffold_env
  check_large_install
  scaffold_compose

  pull_image
  start_container

  if [[ "$DRY_RUN" -eq 1 ]]; then
    hdr "Dry-run complete"
    say "No changes were made. Re-run without --dry-run to start the container."
    exit "$E_OK"
  fi

  wait_healthy || true
  select_region
  open_browser
  print_success
}

main "$@"
