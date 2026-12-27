#!/usr/bin/env bash
set -uo pipefail

# github-key behavior in an isolated HOME: owner/repo creation,
# duplicate refusal, invalid inputs, output format.

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
# shellcheck disable=SC1091 # sourced via ROOT_DIR at runtime
source "$ROOT_DIR/tests/lib/harness.sh"

TEST_HOME="$(mktemp -d)"
trap 'rm -rf -- "$TEST_HOME"' EXIT
export HOME="$TEST_HOME"
KEY_TOOL="$ROOT_DIR/bin/github-key"

# Checkout is a dev tree: never the bare release version.
check_output "dev version" "github-key 1.0.0-dev" bash "$KEY_TOOL" --version
check_output "help mentions deploy key" "deploy key" bash "$KEY_TOOL" --help

output="$(bash "$KEY_TOOL" --no-passphrase maralexofficial/nexora-core-dev 2>&1)"
status=$?
if [[ $status -eq 0 ]]; then pass "create owner/repo key"; else fail_check "create owner/repo key" "$output"; fi
check "private key exists" test -f "$TEST_HOME/.ssh/github_maralexofficial_nexora-core-dev"
check "public key exists" test -f "$TEST_HOME/.ssh/github_maralexofficial_nexora-core-dev.pub"
check "private key mode 600" test "$(stat -c %a "$TEST_HOME/.ssh/github_maralexofficial_nexora-core-dev")" = "600"
check "ssh dir mode 700" test "$(stat -c %a "$TEST_HOME/.ssh")" = "700"
check "config mode 600" test "$(stat -c %a "$TEST_HOME/.ssh/config")" = "600"
check "alias in config" grep -q "^Host github-maralexofficial-nexora-core-dev$" "$TEST_HOME/.ssh/config"
check "IdentitiesOnly in config" grep -q "IdentitiesOnly yes" "$TEST_HOME/.ssh/config"
if [[ "$output" == *"[ OK ] SSH key created"* ]]; then pass "clean [ OK ] output"; else fail_check "clean [ OK ] output"; fi
if [[ "$output" == *"=========="* ]]; then fail_check "no banner output"; else pass "no banner output"; fi
if [[ "$output" == *"ssh-ed25519 "* ]]; then pass "public key printed plain"; else fail_check "public key printed plain"; fi
if [[ "$output" == *"https://github.com/maralexofficial/nexora-core-dev/settings/keys"* ]]; then
    pass "deploy key URL printed"
else
    fail_check "deploy key URL printed"
fi

check_fails "duplicate key refused" bash "$KEY_TOOL" --no-passphrase maralexofficial/nexora-core-dev
check "same repo other owner works" bash "$KEY_TOOL" --no-passphrase someoneelse/nexora-core-dev
check_fails "a/b/c rejected" bash "$KEY_TOOL" --no-passphrase a/b/c
check_fails "dotdot repo rejected" bash "$KEY_TOOL" --no-passphrase owner/..
check_fails "invalid owner rejected" bash "$KEY_TOOL" --no-passphrase -- -bad/repo
check_fails "space in repo rejected" bash "$KEY_TOOL" --no-passphrase "owner/repo name"
check_fails "unknown option rejected" bash "$KEY_TOOL" --bogus
check "repo-only naming still works" bash "$KEY_TOOL" --no-passphrase lonely-repo
check "repo-only key file" test -f "$TEST_HOME/.ssh/github_lonely-repo"

# Commented-out alias must not block creation.
printf '# Host github-maralexofficial-commented\n' >> "$TEST_HOME/.ssh/config"
check "commented alias does not block" bash "$KEY_TOOL" --no-passphrase maralexofficial/commented

harness_summary "github-key"
