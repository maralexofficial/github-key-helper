#!/usr/bin/env bash
set -Eeuo pipefail

# github-key-helper updater. Local-tree only (git clone or the tree
# bootstrap.sh extracted after verifying the release payload):
#   curl -fsSL https://github.com/maralexofficial/github-key-helper/releases/latest/download/bootstrap.sh | sudo bash -s -- update
# Requires the ownership marker, backs up the previous tree with a
# timestamp, refuses downgrades unless --allow-downgrade or a pinned
# release (GITHUB_KEY_HELPER_PINNED_RELEASE from bootstrap.sh, the
# explicit rollback), verifies afterwards and rolls back to the
# backup on failure. User keys and ~/.ssh/config are never touched.

SCRIPT_DIR=""
if [[ -n "${BASH_SOURCE[0]:-}" ]]; then
    SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" 2>/dev/null && pwd -P)" || SCRIPT_DIR=""
fi
if [[ -z "$SCRIPT_DIR" || ! -f "$SCRIPT_DIR/lib/install-common.sh" ]]; then
    printf '[FAIL] No local github-key-helper tree found. Online entry is bootstrap.sh: curl -fsSL https://github.com/maralexofficial/github-key-helper/releases/latest/download/bootstrap.sh | sudo bash -s -- update\n' >&2
    exit 1
fi
# shellcheck source=lib/output.sh
source "$SCRIPT_DIR/lib/output.sh"
# shellcheck source=lib/install-common.sh
source "$SCRIPT_DIR/lib/install-common.sh"

usage() {
    cat <<'EOF'
Usage: bash update.sh [--allow-downgrade]

Update the installed github-key-helper tree (/opt/github-key-helper)
from the local tree this script runs in. Online updates go through
bootstrap.sh (stable by default, SHA-256 verified; --version vX.Y.Z
pins a release and is the explicit rollback, --channel dev is main):
  curl -fsSL https://github.com/maralexofficial/github-key-helper/releases/latest/download/bootstrap.sh | sudo bash -s -- update
EOF
}

ALLOW_DOWNGRADE=false
while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --allow-downgrade) ALLOW_DOWNGRADE=true; shift ;;
        --channel|--channel=*|--version|--version=*)
            fail "Source selection lives in bootstrap.sh: curl -fsSL $BOOTSTRAP_URL | sudo bash -s -- update $1" ;;
        *) fail "Unknown argument: $1. See bash update.sh --help." ;;
    esac
done

[[ "$(uname -s)" == "Linux" ]] || fail "github-key-helper currently supports Linux only."
require_root_unless_test update
resolve_source update

[[ -f "$MARKER" ]] || fail "No github-key-helper installation found in $INSTALL_DIR (marker missing). Run install.sh first; nothing was changed."
CURRENT_VERSION="$(installed_version)"
NEW_VERSION="$(tree_version "$SOURCE_ROOT")"
[[ "$NEW_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] \
    || fail "Source tree has no valid VERSION ('$NEW_VERSION')."

if version_lt "$NEW_VERSION" "$CURRENT_VERSION"; then
    if [[ "$ALLOW_DOWNGRADE" != "true" && "${GITHUB_KEY_HELPER_PINNED_RELEASE:-}" != "v$NEW_VERSION" ]]; then
        fail "Refusing downgrade from $CURRENT_VERSION to $NEW_VERSION. Use --allow-downgrade, or pin the release explicitly: bash bootstrap.sh update --version v$NEW_VERSION"
    fi
    warn "Downgrading github-key-helper $CURRENT_VERSION -> $NEW_VERSION (explicitly allowed)."
fi

BACKUP_DIR="${INSTALL_DIR}.backup-$(date +%Y%m%d-%H%M%S)"
info "Updating github-key-helper $CURRENT_VERSION -> $NEW_VERSION..."
cp -a "$INSTALL_DIR" "$BACKUP_DIR"
info "Backup of the previous tree: $BACKUP_DIR"

rollback() {
    local status=$?
    if [[ $status -ne 0 ]]; then
        warn "Update failed, rolling back to $BACKUP_DIR..."
        rm -rf -- "$INSTALL_DIR"
        mv -- "$BACKUP_DIR" "$INSTALL_DIR"
        link_binaries
        warn "Rollback done; github-key-helper $CURRENT_VERSION is active again."
    fi
    exit "$status"
}
trap rollback EXIT

copy_tree "$SOURCE_ROOT" "$INSTALL_DIR"
link_binaries
verify_installation "$NEW_VERSION"
trap - EXIT
ok "Update complete: github-key-helper $NEW_VERSION."
detail "Previous tree kept as backup: $BACKUP_DIR"
detail "User keys and ~/.ssh/config were not touched."
