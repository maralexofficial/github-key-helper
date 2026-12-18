# shellcheck shell=bash
# The one output format for every github-key-helper script.
#   [INFO] progress and facts        (stdout)
#   [ OK ] a step finished           (stdout)
#   [WARN] something needs attention (stderr)
#   [FAIL] fatal error               (stderr, then exit 1)
# Indented detail lines carry values and numbered next steps.
# No banners, no emojis. The public key itself is printed as a plain
# line so it stays copyable.

info() { printf '[INFO] %s\n' "$*"; }
ok() { printf '[ OK ] %s\n' "$*"; }
warn() { printf '[WARN] %s\n' "$*" >&2; }
fail() { printf '[FAIL] %s\n' "$*" >&2; exit 1; }
detail() { printf '       %s\n' "$*"; }
