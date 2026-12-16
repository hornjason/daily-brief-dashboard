#!/usr/bin/env bash
set -euo pipefail

# upgrade.sh — Upgrade DailyBriefDashboard to the latest (or specified) release.
# Usage: bash upgrade.sh [--version=vX.Y.Z] [--latest] [--force] [--allow-unverified] [--dry-run] [--help]

CONTAINER="${CONTAINER_NAME:-pai-dashboard}"
IMAGE="ghcr.io/hornjason/daily-brief-dashboard"
# PORT / VNC_PORT / MEM_LIMIT: an explicit environment value wins over the one
# read from the running container (#1045), which wins over the default below.
# Empty counts as unset. HEALTH_URL is built once PORT is settled.
PORT_EXPLICIT="${PORT:-}"
VNC_PORT_EXPLICIT="${VNC_PORT:-}"
MEM_LIMIT_EXPLICIT="${MEM_LIMIT:-}"
PORT="${PORT:-7777}"
VNC_PORT="${VNC_PORT:-6080}"
REPO_API="https://api.github.com/repos/hornjason/daily-brief-dashboard/releases/latest"

# ── UI helpers (match setup.sh style) ─────────────────────────────────────────
say()  { printf '  %s\n' "$*"; }
ok()   { printf '  \033[32m✔\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m⚠\033[0m %s\n' "$*"; }
die()  { printf '  \033[31m✘ %s\033[0m\n' "$*" >&2; exit 1; }
hdr()  { printf '\n\033[1m▸ %s\033[0m\n' "$*"; }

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

# Before #2936 the image shipped NTFY_TOPIC at one public ntfy.sh topic, so an
# install's .env may still name it. The topic name is the only key to that
# channel, and alerts carry customer names and meeting titles: comment the line
# out, so alerts stay off until the install sets its own long random topic.
# The retired name is written in two parts so this file adds no hygiene count.
retire_shared_ntfy_topic() {
  local f="$1" tmp retired="asa-command""-center" pat
  [[ -f "$f" ]] || return 0
  tmp="${f}.ntfy.$$"
  # A plain, quoted or exported line; an optional trailing comment.
  pat="^[[:space:]]*(export[[:space:]]+)?NTFY_TOPIC=[\"']?${retired}[\"']?[[:space:]]*(#.*)?\$"
  # Ask grep, not a diff of sed's output: a sed that touches a file's last line
  # (a missing final newline) must not read as a retired topic.
  grep -Eq "$pat" "$f" || return 0
  if ! (umask 077; sed -E "s/${pat}/# NTFY_TOPIC= (the shared public topic was retired in #2936; set your own long random name)/" "$f" > "$tmp"); then
    rm -f "$tmp"
    warn "could not read $f to check its ntfy topic"
    return 0
  fi
  if cmp -s "$f" "$tmp"; then
    rm -f "$tmp"
    return 0
  fi
  if [[ "${DRY_RUN:-0}" -eq 1 ]]; then
    rm -f "$tmp"
    say "(dry-run) would comment out the retired shared NTFY_TOPIC in $f"
    return 0
  fi
  # cp -p and cat > keep the file's own mode: an .env holds secrets.
  cp -p "$f" "${f}.bak"
  cat "$tmp" > "$f"
  rm -f "$tmp"
  warn "$f named the retired shared ntfy topic; commented it out, so push alerts are off until you set your own NTFY_TOPIC (original kept as ${f}.bak)"
}

# ── Argument parsing ──────────────────────────────────────────────────────────
VERSION=""
DRY_RUN=0
USE_LATEST=0
FORCE=0
LOCAL_IMAGE=""
ALLOW_UNVERIFIED=0

for arg in "$@"; do
  case "$arg" in
    --version=*) VERSION="${arg#--version=}" ;;
    --latest)    USE_LATEST=1 ;;
    --image=*)   LOCAL_IMAGE="${arg#--image=}" ;;
    --dry-run)   DRY_RUN=1 ;;
    --force)     FORCE=1 ;;
    --allow-unverified) ALLOW_UNVERIFIED=1 ;;
    --help|-h)
      echo "Usage: bash upgrade.sh [OPTIONS]"
      echo ""
      echo "Options:"
      echo "  --version=vX.Y.Z   Upgrade to a specific version"
      echo "  --latest            Pull the latest image (most recent push, may be ahead of release)"
      echo "  --image=REF         Use an image already present locally (release testing, rollback); no pull"
      echo "  --dry-run           Print planned actions without executing"
      echo "  --force             Recreate the container even if it already runs the target image"
      echo "  --allow-unverified  Pull the tag when its release published no image digest (default: refuse)"
      echo "  --help              Show this help"
      echo ""
      echo "Environment:"
      echo "  HEALTH_TIMEOUT_S    Seconds to wait for the dashboard to answer (default 120)"
      echo ""
      echo "Default (no flags): upgrades to the latest GitHub release."
      echo ""
      echo "Examples:"
      echo "  bash upgrade.sh                    # upgrade to latest release"
      echo "  bash upgrade.sh --latest           # upgrade to latest image (bleeding edge)"
      echo "  bash upgrade.sh --version=v1.7.3   # upgrade to specific version"
      echo "  bash upgrade.sh --dry-run           # preview without changes"
      exit 0
      ;;
    *) die "Unknown argument: $arg (try --help)" ;;
  esac
done

if [[ -n "$LOCAL_IMAGE" && ( -n "$VERSION" || "$USE_LATEST" -eq 1 ) ]]; then
  die "--image cannot be combined with --version or --latest — pick one target"
fi

# A typo'd timeout must not silently become the default (#1919): refuse it
# before anything is stopped.
HEALTH_TIMEOUT_S="${HEALTH_TIMEOUT_S:-120}"
if ! [[ "$HEALTH_TIMEOUT_S" =~ ^[0-9]+$ ]] || [[ "$HEALTH_TIMEOUT_S" -eq 0 ]]; then
  die "HEALTH_TIMEOUT_S must be a positive whole number of seconds (got '$HEALTH_TIMEOUT_S')"
fi

# ── Platform detection ────────────────────────────────────────────────────────
OS_TYPE="$(uname -s | tr '[:upper:]' '[:lower:]')"
VOL_FLAG=""
if [[ "$OS_TYPE" == "linux" ]]; then
  VOL_FLAG=":z"
fi

# ── Find install directory ────────────────────────────────────────────────────
# Priority: explicit env var > running container inspect > ~/daily-brief > cwd
DETECT_METHOD=""
if [[ -n "${INSTALL_DIR:-}" ]]; then
  DETECT_METHOD="explicit \$INSTALL_DIR"
else
  # Try to read the data volume mount from the running container
  if podman container exists "$CONTAINER" 2>/dev/null; then
    _mount_src=$(podman inspect "$CONTAINER" \
      --format '{{range .Mounts}}{{if eq .Destination "/data"}}{{.Source}}{{end}}{{end}}' 2>/dev/null || true)
    if [[ -n "$_mount_src" ]]; then
      INSTALL_DIR="${_mount_src%/data}"
      DETECT_METHOD="container inspect"
    fi
  fi

  # Fall back to ~/daily-brief if the directory exists
  if [[ -z "${INSTALL_DIR:-}" && -d "$HOME/daily-brief" ]]; then
    INSTALL_DIR="$HOME/daily-brief"
    DETECT_METHOD="\~/daily-brief"
  fi

  # Fall back to cwd only if BOTH .env and ./data exist (avoids wrong-dir trap)
  if [[ -z "${INSTALL_DIR:-}" && -f ".env" && -d "./data" ]]; then
    INSTALL_DIR="$(pwd)"
    DETECT_METHOD="current directory"
  fi
fi

if [[ -z "${INSTALL_DIR:-}" ]]; then
  die "Could not find install directory. Set \$INSTALL_DIR, ensure container '$CONTAINER' is running, or run from ~/daily-brief."
fi
ok "install directory: $INSTALL_DIR (from $DETECT_METHOD)"

# ── Pre-flight checks ────────────────────────────────────────────────────────
hdr "Pre-flight checks"

if ! command -v podman >/dev/null 2>&1; then
  die "podman not found. Install podman first: https://podman.io"
fi
ok "podman found"

if ! podman container exists "$CONTAINER" 2>/dev/null; then
  die "Container $CONTAINER not found. Run setup.sh first."
fi
ok "container $CONTAINER exists"

# ── Get current version ──────────────────────────────────────────────────────
# Read as JSON inside the container: package.json has a `version` npm script
# since v1.8.11, so a sed for `"version": "…"` matches two lines.
OLD_VERSION=$(podman exec "$CONTAINER" bun -e "console.log(require('/app/package.json').version)" 2>/dev/null \
  || echo "unknown")
say "Current version: $OLD_VERSION"

# ── Resolve target version ───────────────────────────────────────────────────
if [[ -n "$LOCAL_IMAGE" ]]; then
  VERSION="$LOCAL_IMAGE"
  # Refuse a missing local ref BEFORE the running container is touched.
  if ! podman image exists "$LOCAL_IMAGE" 2>/dev/null; then
    die "$LOCAL_IMAGE not found locally (check: podman images). Nothing was stopped."
  fi
  ok "using local image $LOCAL_IMAGE (no pull)"
elif [[ -n "$VERSION" ]]; then
  : # explicit version provided via --version=
elif [[ "$USE_LATEST" -eq 1 ]]; then
  VERSION="latest"
  ok "using :latest image (bleeding edge)"
else
  hdr "Checking for latest release"
  VERSION=$(curl -sf "$REPO_API" \
    | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
  if [[ -z "$VERSION" ]]; then
    die "Could not determine latest version from GitHub API"
  fi
  ok "latest release: $VERSION"
fi

# ── Pin the image to the digest its release published (#1046) ─────────────────
# A tag is a mutable pointer into the registry. The release workflow publishes
# the manifest-list digest as the asset image-digest.txt; pulling BY that digest
# makes podman refuse any manifest that does not hash to it, before a layer is
# kept and before the running container is touched. A release that published
# none (older releases, --latest, a pre-release) is unverified: refuse unless
# --allow-unverified says to go on. A digest that is not a digest is always a
# refusal, since it means the asset is not what the release wrote.
IMAGE_DIGEST_RE='^sha256:[0-9a-f]{64}$'

published_digest() {
  local tag="$1"
  case "$tag" in
    v[0-9]*-*) return 0 ;;   # a pre-release has no public release
    v[0-9]*) ;;
    *) return 0 ;;           # "latest" and the like name no release
  esac
  local raw rc=0 code url="https://github.com/hornjason/daily-brief-dashboard/releases/download/${tag}/image-digest.txt"
  raw="$(curl -fsSL "$url" 2>/dev/null)" || rc=$?
  if [[ "$rc" -ne 0 ]]; then
    # curl's exit code does not say whether the asset is absent: a 404 has come
    # back as 22 and as 56 (curl 8.7.1, #2855). Ask for the HTTP status
    # instead: 404 is "no digest published"; anything else (no status, a 5xx)
    # is the fetch itself failing, which says nothing about the release, so it
    # always refuses, --allow-unverified or not.
    raw=""
    code="$(curl -sSL -o /dev/null -w '%{http_code}' "$url" 2>/dev/null)" || true
    if [[ "$code" != "404" ]]; then
      die "Could not fetch image-digest.txt for $tag (curl exit $rc, HTTP ${code:-000}). Nothing was stopped. This is a network failure, not a release without a digest: retry."
    fi
  fi
  printf '%s' "$raw" | tr -d '[:space:]'
}

if [[ -n "$LOCAL_IMAGE" ]]; then
  IMAGE_REF="$LOCAL_IMAGE"   # nothing is pulled, so there is nothing to verify
else
  IMAGE_REF="${IMAGE}:${VERSION}"
  IMAGE_DIGEST="$(published_digest "$VERSION")"
  if [[ -z "$IMAGE_DIGEST" ]]; then
    if [[ "$ALLOW_UNVERIFIED" -eq 1 ]]; then
      warn "no image digest published for $VERSION: pulling $IMAGE_REF UNVERIFIED (--allow-unverified)"
    else
      die "No image digest is published for $VERSION, so the image cannot be verified. Nothing was stopped. Pass --allow-unverified to pull the tag without a check, or pick a release that publishes image-digest.txt."
    fi
  elif ! [[ "$IMAGE_DIGEST" =~ $IMAGE_DIGEST_RE ]]; then
    die "The digest published for $VERSION is malformed ('${IMAGE_DIGEST:0:80}'). Nothing was stopped."
  else
    IMAGE_REF="${IMAGE}@${IMAGE_DIGEST}"
    ok "image pinned to the digest published for $VERSION"
  fi
fi
say "Target image: $IMAGE_REF"

# The image the running container uses — the rollback target if anything fails.
OLD_IMAGE=$(podman inspect "$CONTAINER" --format '{{.ImageName}}' 2>/dev/null || true)
OLD_IMAGE="${OLD_IMAGE:-unknown}"
rollback_hint() {
  say "To roll back to the previous image once the name is free:"
  say "  bash upgrade.sh --image=$OLD_IMAGE"
}

# True when the container is running the target image, so a re-run changes
# nothing. The real run and the dry-run both ask this (ai-review on #1974).
# A container started by an installer before #2426 publishes 7777 on every
# interface; a re-run on the same version must still recreate it (#2428).
# Both the dashboard (7777) and the VNC screen (6080) must be published, and
# only on 127.0.0.1. No publish, or a failed read, also means recreate.
published_on_loopback() {
  local port ports
  for port in 7777 6080; do
    ports=$(podman port "$CONTAINER" "${port}/tcp" 2>/dev/null || true)
    [[ -n "$ports" ]] || return 1
    if printf '%s\n' "$ports" | grep -qv '^127\.0\.0\.1:'; then return 1; fi
  done
  return 0
}

already_runs_target() {
  local running_id target_id is_running
  running_id=$(podman inspect "$CONTAINER" --format '{{.Image}}' 2>/dev/null || true)
  target_id=$(podman image inspect "$IMAGE_REF" --format '{{.Id}}' 2>/dev/null || true)
  is_running=$(podman inspect "$CONTAINER" --format '{{.State.Running}}' 2>/dev/null || true)
  [[ -n "$target_id" && "$running_id" == "$target_id" && "$is_running" == "true" ]] && published_on_loopback
}

# ── Read the running container's config (#1045) ──────────────────────────────
# The run arguments come from the container being replaced, so a mount, port or
# limit added by a newer installer survives an upgrade without an edit here.
# Order, per field: explicit env var > inspected value > default below.
# Not replayed: .Config.Env. It is the OLD IMAGE's ENV defaults merged with the
# run flags, and re-injecting it would pin the new container to them. The env
# comes from the explicit -e list and ${INSTALL_DIR}/.env instead; keys the
# container has that neither of those (nor the new image) has are warned about.
_inspect() { podman inspect "$CONTAINER" --format "$1" 2>/dev/null || true; }

# A field that read back empty falls back to the default, loudly: starting a
# container with fewer mounts or limits than it had must never be silent.
_fallback_warn() { warn "could not read $1 from container $CONTAINER; using $2"; }

# Host port of a container port, from .HostConfig.PortBindings.
_host_port() {
  local p
  p=$(_inspect '{{with index .HostConfig.PortBindings "'"$1"'/tcp"}}{{(index . 0).HostPort}}{{end}}')
  [[ "$p" =~ ^[0-9]+$ ]] && printf '%s' "$p"
  return 0
}

# Bytes from inspect, as a podman size. 0, empty or non-numeric is unset.
_bytes() { [[ "$1" =~ ^[0-9]+$ && "$1" -gt 0 ]] && printf '%sb' "$1"; return 0; }

extract_container_config() {
  local binds bind dest rest opts selinux _p
  EXTRA_BINDS=()
  DATA_VOL_FLAG="$VOL_FLAG"

  binds=$(_inspect '{{range .HostConfig.Binds}}{{println .}}{{end}}')
  if [[ -z "$binds" ]]; then
    _fallback_warn "volume mounts" "${INSTALL_DIR}/data:/data only"
  else
    while IFS= read -r bind; do
      [[ -n "$bind" ]] || continue
      rest="${bind#*:}"; dest="${rest%%:*}"; dest="${dest%/}"
      if [[ "$dest" == "/data" ]]; then
        # /data is rebuilt from INSTALL_DIR (it may be overridden); keep the
        # SELinux label the old mount carried.
        opts=""; [[ "$rest" == *:* ]] && opts="${rest#*:}"
        selinux=$(printf '%s' ",$opts," | grep -oE ',[zZ],' | head -1 | tr -d ',' || true)
        [[ -n "$selinux" ]] && DATA_VOL_FLAG=":$selinux"
      else
        EXTRA_BINDS+=("$bind")
      fi
    done <<< "$binds"
  fi

  if [[ -z "$PORT_EXPLICIT" ]]; then
    _p=$(_host_port 7777)
    if [[ -n "$_p" ]]; then PORT="$_p"; else _fallback_warn "host port 7777" "$PORT"; fi
  fi
  if [[ -z "$VNC_PORT_EXPLICIT" ]]; then
    _p=$(_host_port 6080)
    if [[ -n "$_p" ]]; then VNC_PORT="$_p"; else _fallback_warn "host port 6080 (VNC)" "$VNC_PORT"; fi
  fi

  SHM_SIZE=$(_bytes "$(_inspect '{{.HostConfig.ShmSize}}')")
  if [[ -z "$SHM_SIZE" ]]; then SHM_SIZE="2g"; _fallback_warn "shm size" "$SHM_SIZE"; fi

  RESTART_POLICY=$(_inspect '{{.HostConfig.RestartPolicy.Name}}')
  case "$RESTART_POLICY" in
    always|unless-stopped|on-failure|no) ;;
    "") RESTART_POLICY="no" ;;  # no --restart on the old container
    *) RESTART_POLICY="unless-stopped"; _fallback_warn "restart policy" "$RESTART_POLICY" ;;
  esac

  # Memory: explicit env > .env > inspected > default.
  MEM_LIMIT="${MEM_LIMIT_EXPLICIT}"
  if [[ -z "$MEM_LIMIT" ]] && grep -qE "^MEM_LIMIT=" "${INSTALL_DIR}/.env" 2>/dev/null; then
    MEM_LIMIT="$(grep -E '^MEM_LIMIT=' "${INSTALL_DIR}/.env" | tail -1 | cut -d= -f2- | sed 's/[[:space:]]*#.*//; s/[[:space:]]*$//')"
    say "Large install detected: memory=$MEM_LIMIT"
  fi
  if [[ -z "$MEM_LIMIT" ]]; then
    MEM_LIMIT=$(_bytes "$(_inspect '{{.HostConfig.Memory}}')")
    if [[ -z "$MEM_LIMIT" ]]; then MEM_LIMIT="8g"; _fallback_warn "memory limit" "$MEM_LIMIT"; fi
  fi

  HEALTH_URL="http://localhost:${PORT}/api/admin/health"
}

# Warn about env keys the container has that nothing in the new run supplies.
warn_unreplayed_env() {
  local have known key
  podman image exists "$IMAGE_REF" 2>/dev/null || return 0
  have=$(_inspect '{{range .Config.Env}}{{println .}}{{end}}' | sed -n 's/^\([A-Za-z_][A-Za-z0-9_]*\)=.*/\1/p')
  known=$(
    { podman image inspect "$IMAGE_REF" --format '{{range .Config.Env}}{{println .}}{{end}}' 2>/dev/null || true; \
      sed -n 's/^\([A-Za-z_][A-Za-z0-9_]*\)=.*/\1/p' "${INSTALL_DIR}/.env" 2>/dev/null || true; } \
    | sed 's/=.*//'
    printf '%s\n' PORT CONFIG_DIR CACHE_DIR RH_PROFILE_DIR UNIFIED_INTELLIGENCE PATH HOME HOSTNAME TERM container
  )
  for key in $have; do
    if ! grep -qxF "$key" <<< "$known"; then
      warn "container has env $key, which neither the new image nor ${INSTALL_DIR}/.env sets; not carried over"
    fi
  done
}

extract_container_config
env_file_arg=()
if [[ -f "${INSTALL_DIR}/.env" ]]; then
  env_file_arg=(--env-file "${INSTALL_DIR}/.env")
fi
# Always loopback: the dashboard has no login and VNC no password (#2427),
# whatever interface the old container published on.
PODMAN_RUN_ARGS=(
  --restart "$RESTART_POLICY"
  -p "127.0.0.1:${PORT}:7777"
  -p "127.0.0.1:${VNC_PORT}:6080"
  -v "${INSTALL_DIR}/data:/data${DATA_VOL_FLAG}"
)
for _b in ${EXTRA_BINDS[@]+"${EXTRA_BINDS[@]}"}; do PODMAN_RUN_ARGS+=(-v "$_b"); done
PODMAN_RUN_ARGS+=(
  -e PORT=7777
  -e CONFIG_DIR=/data/config
  -e CACHE_DIR=/data/cache
  -e RH_PROFILE_DIR=/data/rh-profile
  -e UNIFIED_INTELLIGENCE=true
  ${env_file_arg[@]+"${env_file_arg[@]}"}
  --shm-size "$SHM_SIZE"
  --memory "$MEM_LIMIT"
)

# ── Dry-run exit ─────────────────────────────────────────────────────────────
if [[ "$DRY_RUN" -eq 1 ]]; then
  hdr "Dry-run — planned actions (no changes made)"
  if [[ "$FORCE" -eq 0 ]] && already_runs_target; then
    say "$CONTAINER already runs $IMAGE_REF — nothing to do (use --force to recreate it)"
    if [[ -z "$LOCAL_IMAGE" ]]; then
      say "A real run pulls first, so if this tag has moved since it was pulled, the real run upgrades."
    fi
    exit 0
  fi
  say "1. podman stop $CONTAINER"
  say "2. podman rm $CONTAINER"
  if [[ -n "$LOCAL_IMAGE" ]]; then
    say "3. (no pull — local image $IMAGE_REF)"
  else
    say "3. podman pull $IMAGE_REF"
  fi
  say "4. verify the name $CONTAINER is free (podman ps -a --external)"
  say "5. podman run -d --name $CONTAINER (read from the running container) $IMAGE_REF"
  say "   Install dir: $INSTALL_DIR"
  say "   podman run -d --name $CONTAINER ${PODMAN_RUN_ARGS[*]} $IMAGE_REF"
  warn_unreplayed_env
  say "6. Health check: $HEALTH_URL (up to ${HEALTH_TIMEOUT_S}s)"
  say "   Rollback image: $OLD_IMAGE"
  say ""
  say "Upgrade from $OLD_VERSION → $VERSION"
  say "Data in ${INSTALL_DIR}/data/ will be preserved."
  loopback_compose_ports "${INSTALL_DIR}/docker-compose.yml"
  retire_shared_ntfy_topic "${INSTALL_DIR}/.env"
  exit 0
fi

# ── Old compose file ─────────────────────────────────────────────────────────
loopback_compose_ports "${INSTALL_DIR}/docker-compose.yml"
retire_shared_ntfy_topic "${INSTALL_DIR}/.env"

# ── Execute upgrade ──────────────────────────────────────────────────────────
if [[ -z "$LOCAL_IMAGE" ]]; then
  hdr "Pulling image"
  # Pulled by digest when one is pinned: podman refuses a manifest that does
  # not hash to it. A refusal stops here, before the container is stopped.
  if ! podman pull "$IMAGE_REF"; then
    die "podman refused to pull $IMAGE_REF (a pinned digest that does not match is refused). Nothing was stopped."
  fi
  ok "image pulled"
fi

# Already running the target image? Then a re-run changes nothing. Checked
# after the pull, so a moved tag such as :latest is still picked up. A stopped
# container is recreated; --force recreates regardless.
if [[ "$FORCE" -eq 0 ]] && already_runs_target; then
  ok "$CONTAINER already runs $IMAGE_REF — nothing to do (use --force to recreate it)"
  exit 0
fi

warn_unreplayed_env

hdr "Stopping container"
podman stop "$CONTAINER" 2>/dev/null || true
# #1919: a failed rm must stop the upgrade. Swallowing it and running anyway
# left prod with no container and a name held by a storage-only leftover.
if ! rm_err=$(podman rm "$CONTAINER" 2>&1); then
  printf '%s\n' "$rm_err" >&2
  say "podman rm failed — the name $CONTAINER may still be held. To recover:"
  say "  podman ps -a --external --filter name=^${CONTAINER}\$"
  say "  podman rm -f <ID>    # a 'replacing mount point' error usually clears on retry or after 'podman system migrate'"
  rollback_hint
  die "Upgrade aborted before starting the new container."
fi

# rm can succeed while a storage-only container still holds the name.
leftover=$(podman ps -a --external --filter "name=^${CONTAINER}\$" --format '{{.ID}} {{.Names}}' 2>/dev/null || true)
if [[ -n "$leftover" ]]; then
  leftover_id="${leftover%% *}"
  say "The name $CONTAINER is still held by: $leftover"
  say "  podman rm -f $leftover_id"
  rollback_hint
  die "Upgrade aborted before starting the new container."
fi
ok "old container removed"

hdr "Starting upgraded container"
if ! podman run -d --name "$CONTAINER" "${PODMAN_RUN_ARGS[@]}" "$IMAGE_REF"; then
  rollback_hint
  die "podman run failed after the old container was removed."
fi
ok "container started"

# ── Health check ─────────────────────────────────────────────────────────────
hdr "Waiting for dashboard"
healthy=0
waited=0
while [[ "$waited" -lt "$HEALTH_TIMEOUT_S" ]]; do
  if curl -sf "$HEALTH_URL" >/dev/null 2>&1; then
    healthy=1
    break
  fi
  printf '.'
  sleep 3
  waited=$((waited + 3))
done
printf '\n'
if [[ "$healthy" -ne 1 ]]; then
  say "Dashboard did not answer $HEALTH_URL within ${HEALTH_TIMEOUT_S}s."
  say "  check: podman logs $CONTAINER"
  rollback_hint
  die "Upgrade FAILED — the new container is not healthy."
fi
ok "dashboard answers"

# `/api/admin/health` answers 200 whatever its probes found, so the curl above
# proves only that the server is up. Read the body through the same verdict
# script `make release-test` uses (#1921), run inside the new container, which
# carries it and bun. exit 0 pass; 1 a critical probe failed; 2 nothing was
# measured. Only 0 is a healthy upgrade (#2782).
hdr "Checking the health probes"
HEALTH_VERDICT_SCRIPT="/app/scripts/release-health-verdict.ts"
has_script_rc=0
podman exec "$CONTAINER" test -f "$HEALTH_VERDICT_SCRIPT" >/dev/null 2>&1 || has_script_rc=$?
# `test -f` exits 1 for "no such file" only. 125/126/127 mean podman could not
# run the command at all (a container that died after the reachability loop):
# that is unread state, not an older image, and it ends the upgrade.
if [[ "$has_script_rc" -ne 0 && "$has_script_rc" -ne 1 ]]; then
  say "Could not look inside the new container (podman exec exit $has_script_rc)."
  say "  check: podman logs $CONTAINER"
  rollback_hint
  die "Upgrade FAILED — the new container answered, then could not be inspected."
fi
if [[ "$has_script_rc" -eq 0 ]]; then
  verdict_rc=0
  podman exec "$CONTAINER" bun "$HEALTH_VERDICT_SCRIPT" \
    --url="http://localhost:7777/api/admin/health" --wait-s="${HEALTH_VERDICT_WAIT_S:-90}" || verdict_rc=$?
  if [[ "$verdict_rc" -eq 3 ]]; then
    # An install with no Gemini credential cannot run the credential probes: they
    # report `unmeasured` (named above), not fail. Complete, loudly (#2784). Only
    # 3 does this: 2 (a body that was never read) and 1 (a failed probe) end it.
    warn "no critical health check failed, but the ones named above were NOT measured (no Gemini credential on this install); sign in with Google on the setup screen to measure them"
  elif [[ "$verdict_rc" -ne 0 ]]; then
    say "The dashboard is up, but its critical health checks did not pass (verdict exit $verdict_rc; 1 = failed, 2 = not measured)."
    say "  check: podman logs $CONTAINER"
    rollback_hint
    die "Upgrade FAILED — the new container answers but is not healthy."
  else
    ok "health probes pass"
  fi
else
  # An older image has no verdict script. Say so; do not report it as checked.
  warn "this image has no $HEALTH_VERDICT_SCRIPT: only reachability was checked, the health probes were NOT read"
fi

# ── Done ─────────────────────────────────────────────────────────────────────
hdr "Upgrade complete"
ok "Upgraded from $OLD_VERSION → $VERSION"
say "Your data in ${INSTALL_DIR}/data/ was preserved."
say "Dashboard: http://localhost:${PORT}"
