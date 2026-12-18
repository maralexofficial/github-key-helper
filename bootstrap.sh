#!/usr/bin/env bash
set -Eeuo pipefail

# github-key-helper bootstrap: the one release-channel mechanism
# for online install/update (wireguard-installer pattern).
#
#   bash bootstrap.sh install [--channel stable|dev] [--version vX.Y.Z]
#   bash bootstrap.sh update  [--channel stable|dev] [--version vX.Y.Z]
#                             [--allow-downgrade]
#
# Default channel is stable: the latest non-prerelease GitHub
# Release, resolved through the GitHub API so the tarball and
# SHA256SUMS always come from the same tag. The tarball checksum is
# verified before extraction and the payload VERSION must match the
# tag; a missing release, a missing asset or a checksum mismatch
# aborts (fail closed) and never falls back to main. --version pins
# one exact release (in update mode also the explicit rollback).
# --channel dev is the explicit opt-in to the development state on
# main: it is cloned over git from the local clone's origin remote
# (SSH alias / deploy key included, private repositories work) or
# from GITHUB_KEY_HELPER_REPOSITORY. Without a local clone and
# without that override it fails closed; there is no
# unauthenticated archive download.
#
# GITHUB_KEY_HELPER_REPOSITORY (owner/repo slug or a full clone URL)
# always wins. Otherwise the slug is derived from the origin of the
# local clone bootstrap runs in/near, falling back to the documented
# default maralexofficial/github-key-helper. Selection flags and
# environment are consumed here and never forwarded, so the
# extracted install.sh/update.sh run their local tree and cannot
# recurse into another download. Those scripts are local-tree only;
# online entry is always this bootstrap, e.g.:
#   curl -fsSL https://github.com/maralexofficial/github-key-helper/releases/latest/download/bootstrap.sh | sudo bash -s -- install

DEFAULT_SLUG="maralexofficial/github-key-helper"
REPO_SLUG="$DEFAULT_SLUG"
DEV_REMOTE=""
CHANNEL="${GITHUB_KEY_HELPER_CHANNEL:-stable}"
VERSION_PIN="${GITHUB_KEY_HELPER_VERSION:-}"
SOURCE_FROM_RELEASE=false
SOURCE_ROOT=""
TEMP_DIR=""
MODE=""
FORWARD_ARGS=()

info() { printf '[INFO] %s\n' "$*"; }
ok() { printf '[ OK ] %s\n' "$*"; }
warn() { printf '[WARN] %s\n' "$*" >&2; }
fail() { printf '[FAIL] %s\n' "$*" >&2; exit 1; }

usage() {
    cat <<'EOF'
Usage:
  bash bootstrap.sh install [--channel stable|dev] [--version vX.Y.Z]
  bash bootstrap.sh update  [--channel stable|dev] [--version vX.Y.Z]
                            [--allow-downgrade]

Download github-key-helper through the release channel and run its
installer or updater from the extracted tree.

Source selection:
  (default)        Latest stable GitHub Release, SHA-256 verified.
                   No stable release fails closed; there is no
                   silent fallback to main.
  --version vX.Y.Z Exactly that stable release (pin), SHA-256
                   verified. In update mode, pinning an older
                   release is the explicit rollback.
  --channel dev    Development state on main, cloned over git from
                   the local clone's origin (SSH alias / deploy key
                   included) or GITHUB_KEY_HELPER_REPOSITORY.
                   Without a clone or override it fails closed.
Environment: GITHUB_KEY_HELPER_CHANNEL, GITHUB_KEY_HELPER_VERSION,
GITHUB_KEY_HELPER_REPOSITORY (owner/repo or clone URL; wins over
the slug derived from the local clone's origin, default
maralexofficial/github-key-helper).
Selection flags/environment are consumed by bootstrap.sh and are
not forwarded to the extracted script. Remaining arguments are
forwarded (update: --allow-downgrade).
EOF
}

# slug_from_url URL: print owner/repo for https, ssh:// and
# scp-like (git@host:owner/repo, incl. SSH aliases) clone URLs.
slug_from_url() {
    local url="${1%/}" path=""
    url="${url%.git}"
    if [[ "$url" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ && "$url" != *".."* ]]; then
        printf '%s' "$url"
        return 0
    fi
    case "$url" in
        *://*)
            local rest="${url#*://}"
            [[ "$rest" == */* ]] && path="${rest#*/}"
            ;;
        *:*)
            path="${url#*:}"
            ;;
    esac
    path="${path#/}"
    path="${path%/}"
    if [[ "$path" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ && "$path" != *".."* ]]; then
        printf '%s' "$path"
    fi
}

resolve_repository() {
    if [[ -n "${GITHUB_KEY_HELPER_REPOSITORY:-}" ]]; then
        local slug
        slug="$(slug_from_url "$GITHUB_KEY_HELPER_REPOSITORY")"
        [[ -n "$slug" ]] || fail "GITHUB_KEY_HELPER_REPOSITORY is not owner/repo or a clone URL: $GITHUB_KEY_HELPER_REPOSITORY"
        REPO_SLUG="$slug"
        case "$GITHUB_KEY_HELPER_REPOSITORY" in
            *://*|*@*:*) DEV_REMOTE="$GITHUB_KEY_HELPER_REPOSITORY" ;;
            *) DEV_REMOTE="https://github.com/$slug.git" ;;
        esac
        info "Repository: $REPO_SLUG (from GITHUB_KEY_HELPER_REPOSITORY)"
        return 0
    fi
    command -v git >/dev/null 2>&1 || return 0
    local dir origin="" slug=""
    for dir in "$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd)" "$PWD"; do
        [[ -n "$dir" ]] || continue
        origin="$(git -c safe.directory='*' -C "$dir" remote get-url origin 2>/dev/null || true)"
        [[ -n "$origin" ]] && break
    done
    if [[ -n "$origin" ]]; then
        slug="$(slug_from_url "$origin")"
    fi
    if [[ -n "$slug" ]]; then
        REPO_SLUG="$slug"
        # Dev clones main from this exact origin, never a rebuilt
        # URL, so SSH aliases and deploy keys keep working.
        DEV_REMOTE="$origin"
        info "Repository: $REPO_SLUG (derived from local clone origin; override with GITHUB_KEY_HELPER_REPOSITORY)"
    else
        info "Repository: $REPO_SLUG (documented default; override with GITHUB_KEY_HELPER_REPOSITORY)"
    fi
}

validate_selection() {
    case "$CHANNEL" in
        stable|dev) ;;
        *) fail "Invalid channel: $CHANNEL (expected stable or dev; use --channel stable|dev or GITHUB_KEY_HELPER_CHANNEL)" ;;
    esac
    if [[ -n "$VERSION_PIN" ]]; then
        [[ "$VERSION_PIN" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] \
            || fail "Invalid version: $VERSION_PIN (expected vX.Y.Z, e.g. --version v1.0.0)"
        if [[ "$CHANNEL" == "dev" ]]; then
            fail "--version $VERSION_PIN pins a stable release and cannot be combined with --channel dev."
        fi
        CHANNEL="stable"
    fi
}

describe_selection() {
    if [[ -n "$VERSION_PIN" ]]; then
        printf 'stable release %s (pinned, SHA-256 verified)' "$VERSION_PIN"
    elif [[ "$CHANNEL" == "dev" ]]; then
        printf 'dev channel (main branch, git clone, unverified)'
    else
        printf 'latest stable release (SHA-256 verified)'
    fi
}

download_release_payload() {
    local archive="$1" api_url release_json tag version asset_name
    local tarball_url sums_url expected actual payload_version
    for cmd in curl tar sha256sum; do
        command -v "$cmd" >/dev/null 2>&1 \
            || fail "$cmd is required for the stable release bootstrap. Nothing was changed."
    done
    if [[ -n "$VERSION_PIN" ]]; then
        api_url="https://api.github.com/repos/$REPO_SLUG/releases/tags/$VERSION_PIN"
    else
        api_url="https://api.github.com/repos/$REPO_SLUG/releases/latest"
    fi
    release_json="$TEMP_DIR/release.json"
    info "Resolving stable release from GitHub ($REPO_SLUG)..."
    if ! curl --fail --silent --show-error --location \
        -H "Accept: application/vnd.github+json" "$api_url" -o "$release_json"; then
        if [[ -n "$VERSION_PIN" ]]; then
            fail "Release $VERSION_PIN was not found for $REPO_SLUG (or the GitHub API is unreachable). Refusing to fall back to main; nothing was changed."
        fi
        fail "No stable release found for $REPO_SLUG (or the GitHub API is unreachable). Refusing to fall back to main; nothing was changed. Use --channel dev explicitly for the development state."
    fi
    tag="$(sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$release_json" | head -n 1)"
    [[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] \
        || fail "GitHub release response has no valid tag_name ('$tag'). Refusing to continue; nothing was changed."
    if [[ -n "$VERSION_PIN" && "$tag" != "$VERSION_PIN" ]]; then
        fail "GitHub returned release $tag instead of the pinned $VERSION_PIN. Refusing to continue; nothing was changed."
    fi
    version="${tag#v}"
    asset_name="github-key-helper-$version.tar.gz"
    tarball_url="$(grep -o '"browser_download_url"[[:space:]]*:[[:space:]]*"[^"]*"' "$release_json" | sed 's/.*"\([^"]*\)"$/\1/' | grep -F "/$asset_name" | head -n 1 || true)"
    sums_url="$(grep -o '"browser_download_url"[[:space:]]*:[[:space:]]*"[^"]*"' "$release_json" | sed 's/.*"\([^"]*\)"$/\1/' | grep -F '/SHA256SUMS' | head -n 1 || true)"
    if [[ "$tarball_url" != https://* || "$sums_url" != https://* ]]; then
        fail "Release $tag does not provide both $asset_name and SHA256SUMS assets. Refusing to install an unverified payload; nothing was changed."
    fi
    info "Downloading github-key-helper $tag (stable release)..."
    curl --fail --silent --show-error --location "$tarball_url" -o "$archive" \
        || fail "Could not download $asset_name from release $tag. Nothing was changed."
    curl --fail --silent --show-error --location "$sums_url" -o "$TEMP_DIR/SHA256SUMS" \
        || fail "Could not download SHA256SUMS from release $tag. Nothing was changed."
    expected="$(awk -v name="$asset_name" '$2 == name || $2 == "*" name { print $1; exit }' "$TEMP_DIR/SHA256SUMS")"
    [[ "$expected" =~ ^[0-9a-fA-F]{64}$ ]] \
        || fail "SHA256SUMS in release $tag has no valid checksum for $asset_name. Refusing to install; nothing was changed."
    actual="$(sha256sum "$archive" | awk '{ print $1 }')"
    if [[ "${actual,,}" != "${expected,,}" ]]; then
        fail "Checksum mismatch for $asset_name (expected $expected, got $actual). Refusing to install; nothing was changed."
    fi
    ok "SHA-256 checksum verified for $asset_name."
    mkdir -p "$TEMP_DIR/source"
    tar -xzf "$archive" -C "$TEMP_DIR/source" \
        || fail "Could not extract the downloaded release archive. Nothing was changed."
    payload_version=""
    if [[ -f "$TEMP_DIR/source/VERSION" ]]; then
        payload_version="$(tr -d '[:space:]' < "$TEMP_DIR/source/VERSION")"
    fi
    [[ "$payload_version" == "$version" ]] \
        || fail "Release $tag payload contains VERSION '$payload_version'. Refusing to install; nothing was changed."
    SOURCE_FROM_RELEASE=true
    SOURCE_ROOT="$TEMP_DIR/source"
}

clone_dev_payload() {
    command -v git >/dev/null 2>&1 \
        || fail "git is required for the dev channel (main is cloned over git, not downloaded as an archive). Nothing was changed."
    if [[ -z "$DEV_REMOTE" ]]; then
        fail "Dev channel needs a local clone (its origin is cloned, SSH alias/deploy key included) or GITHUB_KEY_HELPER_REPOSITORY. Refusing an unauthenticated archive download; nothing was changed."
    fi
    warn "Dev channel: installing the development state on main, unverified. This is not a release."
    info "Cloning main over git..."
    git clone --quiet --depth 1 --branch main "$DEV_REMOTE" "$TEMP_DIR/source" \
        || fail "Could not clone main from the configured remote. Nothing was changed."
    SOURCE_ROOT="$TEMP_DIR/source"
}

if [[ $# -lt 1 ]]; then
    printf '[FAIL] Missing mode: expected install or update.\n' >&2
    usage >&2
    exit 1
fi
case "$1" in
    install|update) MODE="$1"; shift ;;
    -h|--help) usage; exit 0 ;;
    *)
        printf '[FAIL] Unknown mode: %s (expected install or update).\n' "$1" >&2
        usage >&2
        exit 1
        ;;
esac

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --channel) [[ $# -ge 2 ]] || fail "--channel needs a value: stable or dev."; CHANNEL="$2"; shift 2 ;;
        --channel=*) CHANNEL="${1#--channel=}"; shift ;;
        --version) [[ $# -ge 2 ]] || fail "--version needs a value: vX.Y.Z."; VERSION_PIN="$2"; shift 2 ;;
        --version=*) VERSION_PIN="${1#--version=}"; shift ;;
        --) shift; FORWARD_ARGS+=("$@"); break ;;
        *) FORWARD_ARGS+=("$1"); shift ;;
    esac
done

resolve_repository
validate_selection
info "Source: $(describe_selection)"

TEMP_DIR="$(mktemp -d)"
# shellcheck disable=SC2317 # invoked via the EXIT trap below
cleanup() {
    if [[ -n "$TEMP_DIR" && -d "$TEMP_DIR" ]]; then rm -rf -- "$TEMP_DIR"; fi
}
trap cleanup EXIT
trap 'warn "Bootstrap aborted by INT."; exit 130' INT
trap 'warn "Bootstrap aborted by TERM."; exit 143' TERM

if [[ "$CHANNEL" == "dev" ]]; then
    clone_dev_payload
else
    download_release_payload "$TEMP_DIR/github-key-helper.tar.gz"
fi

SCRIPT="$SOURCE_ROOT/$MODE.sh"
[[ -f "$SCRIPT" ]] || fail "Downloaded payload does not contain $MODE.sh. Nothing was changed."

# Run the extracted script as a local tree. Selection environment is
# removed so it cannot trigger another download; a verified pinned
# release is signalled explicitly for the update rollback allowance.
PINNED_RELEASE=""
if [[ -n "$VERSION_PIN" && "$SOURCE_FROM_RELEASE" == "true" ]]; then
    PINNED_RELEASE="$VERSION_PIN"
fi
set +e
env -u GITHUB_KEY_HELPER_CHANNEL -u GITHUB_KEY_HELPER_VERSION \
    -u GITHUB_KEY_HELPER_REPOSITORY \
    GITHUB_KEY_HELPER_SOURCE_DIR="$SOURCE_ROOT" \
    GITHUB_KEY_HELPER_PINNED_RELEASE="$PINNED_RELEASE" \
    bash "$SCRIPT" "${FORWARD_ARGS[@]}"
EXIT_CODE=$?
set -e
exit "$EXIT_CODE"
