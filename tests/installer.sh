#!/usr/bin/env bash
set -uo pipefail

# install/update/uninstall in a test root, always from a clean
# extracted tree (never the checkout): build the release tarball,
# extract it elsewhere and install from there.

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
# shellcheck disable=SC1091 # sourced via ROOT_DIR at runtime
source "$ROOT_DIR/tests/lib/harness.sh"

WORK="$(mktemp -d)"
trap 'rm -rf -- "$WORK"' EXIT

bash "$ROOT_DIR/scripts/build-release.sh" --output-dir "$WORK/dist" >/dev/null 2>&1
check "release build for installer test" test -f "$WORK/dist/github-key-helper-1.0.0.tar.gz"
mkdir -p "$WORK/tree"
tar -xzf "$WORK/dist/github-key-helper-1.0.0.tar.gz" -C "$WORK/tree"
check "clean tree has bin/github-key" test -f "$WORK/tree/bin/github-key"
check "clean tree has no tests" test ! -e "$WORK/tree/tests"

export GITHUB_KEY_HELPER_ROOT="$WORK/root"
export GITHUB_KEY_HELPER_TEST_INSTALL=true
export HOME="$WORK/home"
mkdir -p "$HOME/.ssh"
echo "sentinel" > "$HOME/.ssh/config"
INSTALL_DIR="$WORK/root/opt/github-key-helper"
BIN_DIR="$WORK/root/usr/local/bin"

check "install from clean tree" bash "$WORK/tree/install.sh"
check "marker exists" test -f "$INSTALL_DIR/.github-key-helper-install"
check "symlink created" test -L "$BIN_DIR/github-key"
check_output "installed version" "github-key 1.0.0" "$BIN_DIR/github-key" --version
check_fails "reinstall refused" bash "$WORK/tree/install.sh"

# Installed tool works end to end through the symlink.
check "installed tool creates key" "$BIN_DIR/github-key" --no-passphrase maralexofficial/demo
check "key created via symlink" test -f "$HOME/.ssh/github_maralexofficial_demo"

check "update same version" bash "$WORK/tree/update.sh"
backup_count="$(find "$WORK/root/opt" -maxdepth 1 -name 'github-key-helper.backup-*' | wc -l)"
check "update backup kept" test "$backup_count" -ge 1

# Downgrade refusal: fake an older source tree.
cp -a "$WORK/tree" "$WORK/old-tree"
echo "0.9.0" > "$WORK/old-tree/VERSION"
sed -i 's/VERSION="1.0.0"/VERSION="0.9.0"/' "$WORK/old-tree/bin/github-key"
check_fails "downgrade refused" bash "$WORK/old-tree/update.sh"
check "downgrade with flag" bash "$WORK/old-tree/update.sh" --allow-downgrade
check_output "downgraded version" "github-key 0.9.0" "$BIN_DIR/github-key" --version
check "update back" bash "$WORK/tree/update.sh"

# Piped-alone refusal: no local tree, bootstrap hint expected.
piped_output="$(bash -s -- < "$WORK/tree/install.sh" 2>&1)"
piped_status=$?
if [[ $piped_status -ne 0 && "$piped_output" == *"bootstrap.sh"* ]]; then
    pass "piped install.sh refuses with bootstrap hint"
else
    fail_check "piped install.sh refuses with bootstrap hint" "$piped_output"
fi

check "uninstall" bash "$WORK/tree/uninstall.sh" --yes
check "tree removed" test ! -e "$INSTALL_DIR"
check "symlink removed" test ! -e "$BIN_DIR/github-key"
check "user key untouched" test -f "$HOME/.ssh/github_maralexofficial_demo"
check "user config untouched by uninstall" grep -q "github-maralexofficial-demo" "$HOME/.ssh/config"
check_fails "uninstall without marker refused" bash "$WORK/tree/uninstall.sh" --yes
check_fails "update without marker refused" bash "$WORK/tree/update.sh"

harness_summary "installer"
