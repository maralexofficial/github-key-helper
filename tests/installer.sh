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
check "release build for installer test" test -f "$WORK/dist/github-key-helper-1.0.1.tar.gz"
mkdir -p "$WORK/tree"
tar -xzf "$WORK/dist/github-key-helper-1.0.1.tar.gz" -C "$WORK/tree"
check "clean tree has bin/github-key" test -f "$WORK/tree/bin/github-key"
check "clean tree has no tests" test ! -e "$WORK/tree/tests"
check "release tarball VERSION is bare" test "$(tar -xOf "$WORK/dist/github-key-helper-1.0.1.tar.gz" ./VERSION)" = "1.0.1"
check "release tarball has no COMMIT" bash -c "! tar -tzf '$WORK/dist/github-key-helper-1.0.1.tar.gz' | grep -q COMMIT"
check_fails "wrong release tag refused" bash "$ROOT_DIR/scripts/build-release.sh" --tag v9.9.9 --check-only
check "matching dev-base tag accepted" bash "$ROOT_DIR/scripts/build-release.sh" --tag v1.0.1 --check-only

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
check_output "installed version" "github-key 1.0.1" "$BIN_DIR/github-key" --version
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

# Dev install: VERSION -dev plus pinned COMMIT reports
# 1.0.1-dev+<commit> in --version and the install marker.
cp -a "$WORK/tree" "$WORK/dev-tree"
echo "1.0.1-dev" > "$WORK/dev-tree/VERSION"
echo "abc1234" > "$WORK/dev-tree/COMMIT"
check "dev install" env GITHUB_KEY_HELPER_ROOT="$WORK/root-dev" \
    bash "$WORK/dev-tree/install.sh"
check_output "dev installed version" "github-key 1.0.1-dev+abc1234" \
    "$WORK/root-dev/usr/local/bin/github-key" --version
check "dev COMMIT pinned" grep -qx "abc1234" \
    "$WORK/root-dev/opt/github-key-helper/COMMIT"
check "dev marker carries version" grep -qx "version=1.0.1-dev+abc1234" \
    "$WORK/root-dev/opt/github-key-helper/.github-key-helper-install"
# Release update over a dev install drops the stale COMMIT.
check "release update over dev" env GITHUB_KEY_HELPER_ROOT="$WORK/root-dev" \
    bash "$WORK/tree/update.sh"
check_output "release version after dev" "github-key 1.0.1" \
    "$WORK/root-dev/usr/local/bin/github-key" --version
check "stale COMMIT removed" test ! -e "$WORK/root-dev/opt/github-key-helper/COMMIT"
# Dev tree without COMMIT file: commit comes from the git clone.
cp -a "$WORK/tree" "$WORK/dev-git"
echo "1.0.1-dev" > "$WORK/dev-git/VERSION"
git -C "$WORK/dev-git" init -q
git -C "$WORK/dev-git" -c user.email=t@t -c user.name=t add -A
git -C "$WORK/dev-git" -c user.email=t@t -c user.name=t commit -qm dev
dev_commit="$(git -C "$WORK/dev-git" rev-parse --short HEAD)"
check "dev git install" env GITHUB_KEY_HELPER_ROOT="$WORK/root-dev-git" \
    bash "$WORK/dev-git/install.sh"
check_output "dev git version" "github-key 1.0.1-dev+$dev_commit" \
    "$WORK/root-dev-git/usr/local/bin/github-key" --version

check "uninstall" bash "$WORK/tree/uninstall.sh" --yes
check "tree removed" test ! -e "$INSTALL_DIR"
check "symlink removed" test ! -e "$BIN_DIR/github-key"
check "user key untouched" test -f "$HOME/.ssh/github_maralexofficial_demo"
check "user config untouched by uninstall" grep -q "github-maralexofficial-demo" "$HOME/.ssh/config"
check_fails "uninstall without marker refused" bash "$WORK/tree/uninstall.sh" --yes
check_fails "update without marker refused" bash "$WORK/tree/update.sh"

harness_summary "installer"
