# shellcheck shell=bash
# Shared installer logic for install.sh, update.sh and uninstall.sh. Canonical layout:
#   program tree  /opt/github-key-helper (bin/, lib/, VERSION,
#                 bootstrap/install/update/uninstall)
#   symlinks      /usr/local/bin/github-key
#   marker        /opt/github-key-helper/.github-key-helper-install
# User keys and ~/.ssh/config are never touched by the installer.
# Test overrides: GITHUB_KEY_HELPER_ROOT prefixes all paths,
# _INSTALL_DIR/_BIN_DIR override single paths, _TEST_INSTALL=true
# skips the root and standard-path checks, _SOURCE_DIR forces the
# source tree, _ALLOW_REINSTALL=true permits a full reinstall.

ROOT="${GITHUB_KEY_HELPER_ROOT:-}"
INSTALL_DIR="${GITHUB_KEY_HELPER_INSTALL_DIR:-${ROOT}/opt/github-key-helper}"
BIN_DIR="${GITHUB_KEY_HELPER_BIN_DIR:-${ROOT}/usr/local/bin}"
TEST_INSTALL="${GITHUB_KEY_HELPER_TEST_INSTALL:-false}"
SOURCE_DIR_OVERRIDE="${GITHUB_KEY_HELPER_SOURCE_DIR:-}"
MARKER="$INSTALL_DIR/.github-key-helper-install"
MARKER_LINE="github-key-helper:system:v1"
BOOTSTRAP_URL="https://github.com/maralexofficial/github-key-helper/releases/latest/download/bootstrap.sh"

# Files copied into the installed program tree (runtime allowlist).
TREE_FILES=(
    VERSION
    bootstrap.sh install.sh update.sh uninstall.sh
    bin/github-key
    lib/output.sh lib/common.sh lib/install-common.sh
)

require_root_unless_test() {
    local mode="$1"
    if [[ "$TEST_INSTALL" == "true" ]]; then
        return 0
    fi
    [[ "$INSTALL_DIR" == "/opt/github-key-helper" ]] \
        || fail "Refusing a non-standard installation directory outside test mode: $INSTALL_DIR"
    [[ "$BIN_DIR" == "/usr/local/bin" ]] \
        || fail "Refusing an overridden bin directory outside test mode: $BIN_DIR"
    if [[ "$(id -u)" -ne 0 ]]; then
        fail "Run as root: curl -fsSL $BOOTSTRAP_URL | sudo bash -s -- $mode"
    fi
}

# Local-tree only: the source is the explicit override (bootstrap,
# tests) or the tree this script runs in. Piped alone without a tree
# it refuses and points at bootstrap.sh; there is no download here.
resolve_source() {
    local mode="$1"
    SOURCE_ROOT=""
    if [[ -n "$SOURCE_DIR_OVERRIDE" ]]; then
        SOURCE_ROOT="$SOURCE_DIR_OVERRIDE"
    else
        local script_path="${BASH_SOURCE[1]:-${BASH_SOURCE[0]:-}}"
        if [[ -n "$script_path" && -f "$script_path" ]]; then
            local script_dir
            script_dir="$(cd -- "$(dirname -- "$script_path")" && pwd -P)"
            if [[ -f "$script_dir/bin/github-key" && -f "$script_dir/VERSION" ]]; then
                SOURCE_ROOT="$script_dir"
            fi
        fi
    fi
    if [[ -z "$SOURCE_ROOT" || ! -f "$SOURCE_ROOT/bin/github-key" || ! -f "$SOURCE_ROOT/VERSION" ]]; then
        fail "No local github-key-helper tree found. This script is local-tree only; online entry is bootstrap.sh: curl -fsSL $BOOTSTRAP_URL | sudo bash -s -- $mode"
    fi
}

tree_version() {
    tr -d '[:space:]' < "$1/VERSION" 2>/dev/null || true
}

installed_version() {
    if [[ -f "$MARKER" && -f "$INSTALL_DIR/VERSION" ]]; then
        tree_version "$INSTALL_DIR"
    fi
}

# Copy the runtime allowlist from $1 into $2 with normalized modes.
copy_tree() {
    local source="$1" target="$2" file
    mkdir -p "$target/bin" "$target/lib"
    for file in "${TREE_FILES[@]}"; do
        [[ -f "$source/$file" ]] || fail "Source tree is incomplete: missing $file"
        install -m 0644 "$source/$file" "$target/$file"
    done
    chmod 0755 "$target/bootstrap.sh" "$target/install.sh" \
        "$target/update.sh" "$target/uninstall.sh" \
        "$target/bin/github-key"
    printf '%s\n' "$MARKER_LINE" > "$target/.github-key-helper-install"
    chmod 0644 "$target/.github-key-helper-install"
}

link_binaries() {
    mkdir -p "$BIN_DIR"
    ln -sfn "$INSTALL_DIR/bin/github-key" "$BIN_DIR/github-key"
}

verify_installation() {
    local expected="$1" actual
    actual="$("$BIN_DIR/github-key" --version 2>/dev/null || true)"
    [[ "$actual" == "github-key $expected" ]] \
        || fail "Verification failed: github-key reports '$actual', expected 'github-key $expected'."
    ok "Verified: github-key $expected."
}

# version_lt A B: true when A is older than B (plain X.Y.Z).
version_lt() {
    local a="$1" b="$2" i
    local -a av bv
    IFS=. read -r -a av <<<"$a"
    IFS=. read -r -a bv <<<"$b"
    for i in 0 1 2; do
        if (( 10#${av[$i]:-0} < 10#${bv[$i]:-0} )); then return 0; fi
        if (( 10#${av[$i]:-0} > 10#${bv[$i]:-0} )); then return 1; fi
    done
    return 1
}
