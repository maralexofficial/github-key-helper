#!/usr/bin/env bash
set -Eeuo pipefail

# github-key-helper uninstaller. Removes only the marked program
# tree and its symlink. SSH keys and ~/.ssh/config are
# expressly left untouched: they belong to the users, not to this
# tool. Confirmation required unless --yes.

SCRIPT_DIR=""
if [[ -n "${BASH_SOURCE[0]:-}" ]]; then
    SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" 2>/dev/null && pwd -P)" || SCRIPT_DIR=""
fi
if [[ -z "$SCRIPT_DIR" || ! -f "$SCRIPT_DIR/lib/install-common.sh" ]]; then
    printf '[FAIL] No local github-key-helper tree found; run bash uninstall.sh from the installed tree or a clone.\n' >&2
    exit 1
fi
# shellcheck source=lib/output.sh
source "$SCRIPT_DIR/lib/output.sh"
# shellcheck source=lib/install-common.sh
source "$SCRIPT_DIR/lib/install-common.sh"

usage() {
    cat <<'EOF'
Usage: bash uninstall.sh [--yes]

Remove the github-key-helper program tree (/opt/github-key-helper)
and the /usr/local/bin symlink. SSH keys and ~/.ssh/config are
never touched.
EOF
}

ASSUME_YES=false
while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --yes) ASSUME_YES=true; shift ;;
        *) fail "Unknown argument: $1. See bash uninstall.sh --help." ;;
    esac
done

require_root_unless_test uninstall
[[ -f "$MARKER" ]] || fail "No github-key-helper installation found in $INSTALL_DIR (marker missing). Refusing to remove anything."
grep -Fxq "$MARKER_LINE" "$MARKER" \
    || fail "Marker in $INSTALL_DIR does not belong to github-key-helper. Refusing to remove anything."

info "Uninstalling github-key-helper $(installed_version)..."
detail "Remove: $INSTALL_DIR"
detail "Remove: $BIN_DIR/github-key (symlink)"
detail "Keep:   all SSH keys and ~/.ssh/config (untouched)"
if [[ "$ASSUME_YES" != "true" ]]; then
    printf '       Continue? [y/N] ' >&2
    read -r confirm || confirm=""
    case "$confirm" in
        y|Y|yes|YES|j|J|ja|JA) ;;
        *) info "Aborted, nothing was changed."; exit 0 ;;
    esac
fi

if [[ -L "$BIN_DIR/github-key" ]]; then
    target="$(readlink "$BIN_DIR/github-key")"
    if [[ "$target" == "$INSTALL_DIR/bin/github-key" ]]; then
        rm -f -- "$BIN_DIR/github-key"
    else
        warn "Leaving $BIN_DIR/github-key alone: it points to $target, not into $INSTALL_DIR."
    fi
fi
rm -rf -- "$INSTALL_DIR"
ok "Uninstall complete. SSH keys and ~/.ssh/config were not touched."
