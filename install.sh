#!/usr/bin/env bash
set -Eeuo pipefail

# Installer, local-tree only; online entry is bootstrap.sh.
# Refuses to run over an existing installation. docs/INSTALL.md.

SCRIPT_DIR=""
if [[ -n "${BASH_SOURCE[0]:-}" ]]; then
    SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" 2>/dev/null && pwd -P)" || SCRIPT_DIR=""
fi
if [[ -z "$SCRIPT_DIR" || ! -f "$SCRIPT_DIR/lib/install-common.sh" ]]; then
    printf '[FAIL] No local github-key-helper tree found. Online entry is bootstrap.sh: curl -fsSL https://github.com/maralexofficial/github-key-helper/releases/latest/download/bootstrap.sh | sudo bash -s -- install\n' >&2
    exit 1
fi
# shellcheck source=lib/output.sh
source "$SCRIPT_DIR/lib/output.sh"
# shellcheck source=lib/common.sh
source "$SCRIPT_DIR/lib/common.sh"
# shellcheck source=lib/install-common.sh
source "$SCRIPT_DIR/lib/install-common.sh"

usage() {
    cat <<'EOF'
Usage: bash install.sh

Install github-key-helper system-wide (/opt/github-key-helper,
symlinks in /usr/local/bin) from the local tree this script runs in
(git clone or extracted release payload). Online installation goes
through bootstrap.sh (stable by default, SHA-256 verified;
--version vX.Y.Z pins a release, --channel dev installs main):
  curl -fsSL https://github.com/maralexofficial/github-key-helper/releases/latest/download/bootstrap.sh | sudo bash -s -- install
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --channel|--channel=*|--version|--version=*)
            fail "Source selection lives in bootstrap.sh: curl -fsSL $BOOTSTRAP_URL | sudo bash -s -- install $1" ;;
        *) fail "Unknown argument: $1. See bash install.sh --help." ;;
    esac
done

[[ "$(uname -s)" == "Linux" ]] || fail "github-key-helper currently supports Linux only."
require_root_unless_test install
resolve_source install

VERSION_TO_INSTALL="$(tree_version "$SOURCE_ROOT")"
[[ "$VERSION_TO_INSTALL" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-dev)?$ ]] \
    || fail "Source tree has no valid VERSION ('$VERSION_TO_INSTALL')."
DISPLAY_TO_INSTALL="$(tree_display_version "$SOURCE_ROOT")"

if [[ -f "$MARKER" && "${GITHUB_KEY_HELPER_ALLOW_REINSTALL:-false}" != "true" ]]; then
    fail "github-key-helper $(installed_version) is already installed in $INSTALL_DIR. Use update.sh (or bootstrap.sh update); set GITHUB_KEY_HELPER_ALLOW_REINSTALL=true only for an explicit full reinstall."
fi
if [[ -e "$BIN_DIR/github-key" && ! -L "$BIN_DIR/github-key" ]]; then
    fail "$BIN_DIR/github-key exists and is not a symlink. Refusing to overwrite it; nothing was changed."
fi

info "Installing github-key-helper $DISPLAY_TO_INSTALL..."
detail "Program tree: $INSTALL_DIR"
detail "Symlink:      $BIN_DIR/github-key"
mkdir -p "$INSTALL_DIR"
copy_tree "$SOURCE_ROOT" "$INSTALL_DIR"
link_binaries
verify_installation "$DISPLAY_TO_INSTALL"
ok "Installation complete."
detail "Create a key:  github-key OWNER/REPOSITORY"
