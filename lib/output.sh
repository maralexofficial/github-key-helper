# shellcheck shell=bash
# The one output format: [INFO]/[ OK ] stdout, [WARN]/[FAIL]
# stderr, indented details, public key plain. docs/USAGE.md.

info() { printf '[INFO] %s\n' "$*"; }
ok() { printf '[ OK ] %s\n' "$*"; }
warn() { printf '[WARN] %s\n' "$*" >&2; }
fail() { printf '[FAIL] %s\n' "$*" >&2; exit 1; }
detail() { printf '       %s\n' "$*"; }
