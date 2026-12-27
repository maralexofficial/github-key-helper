#!/usr/bin/env bash
set -Eeuo pipefail

# Build reproducible release artifacts from the explicit
# runtime allowlist; tests/CI/local files cannot leak in.
# Assets, tarball layout, reproducibility: docs/RELEASING.md.

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
OUTPUT_DIR="dist"
TAG=""
CHECK_ONLY=false
SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-1704067200}"

info() { printf '[INFO] %s\n' "$*"; }
ok() { printf '[ OK ] %s\n' "$*"; }
fail() { printf '[FAIL] %s\n' "$*" >&2; exit 1; }

usage() {
    printf 'Usage: bash scripts/build-release.sh [--tag vX.Y.Z] [--output-dir DIR] [--check-only]\n'
    printf '  --tag vX.Y.Z      Release tag; must match the VERSION base.\n'
    printf '  --output-dir DIR  Artifact directory (default: dist).\n'
    printf '  --check-only      Validate tag/VERSION/CHANGELOG/allowlist only.\n'
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help) usage; exit 0 ;;
        --tag) [[ $# -ge 2 ]] || fail "--tag needs a value: vX.Y.Z."; TAG="$2"; shift 2 ;;
        --tag=*) TAG="${1#--tag=}"; shift ;;
        --output-dir) [[ $# -ge 2 ]] || fail "--output-dir needs a value."; OUTPUT_DIR="$2"; shift 2 ;;
        --output-dir=*) OUTPUT_DIR="${1#--output-dir=}"; shift ;;
        --check-only) CHECK_ONLY=true; shift ;;
        *) fail "Unknown argument: $1. See bash scripts/build-release.sh --help." ;;
    esac
done

VERSION="$(tr -d '[:space:]' < "$ROOT_DIR/VERSION")"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-dev)?$ ]] \
    || fail "VERSION is not X.Y.Z or X.Y.Z-dev: '$VERSION'"
# Main carries X.Y.Z-dev; only the release artifact is bare X.Y.Z.
BASE_VERSION="${VERSION%-dev}"
if [[ -z "$TAG" ]]; then
    TAG="v$BASE_VERSION"
fi
[[ "$TAG" == "v$BASE_VERSION" ]] \
    || fail "Tag $TAG does not match VERSION $VERSION (base $BASE_VERSION)."
# On main the upcoming release lives under [Unreleased]; a dated
# [X.Y.Z] section also satisfies the agreement check.
grep -qE "^## \[($BASE_VERSION|Unreleased)\]" "$ROOT_DIR/CHANGELOG.md" \
    || fail "CHANGELOG.md has no [$BASE_VERSION] or [Unreleased] section."

# Explicit runtime allowlist: exactly what the installed tree needs.
ALLOWLIST=(
    VERSION
    README.md
    LICENSE
    bootstrap.sh
    install.sh
    update.sh
    uninstall.sh
    bin/github-key
    lib/output.sh
    lib/common.sh
    lib/install-common.sh
    docs/INSTALL.md
    docs/USAGE.md
    docs/SECURITY.md
    docs/RELEASING.md
)
for file in "${ALLOWLIST[@]}"; do
    [[ -f "$ROOT_DIR/$file" ]] || fail "Allowlist file missing: $file"
done
ok "Tag $TAG, VERSION $VERSION (base $BASE_VERSION) and CHANGELOG.md agree; allowlist complete."

if [[ "$CHECK_ONLY" == "true" ]]; then
    info "Check only, no artifacts built."
    exit 0
fi

mkdir -p "$OUTPUT_DIR"
OUTPUT_DIR="$(cd -- "$OUTPUT_DIR" && pwd -P)"
STAGE="$(mktemp -d)"
trap 'rm -rf -- "$STAGE"' EXIT

for file in "${ALLOWLIST[@]}"; do
    mkdir -p "$STAGE/$(dirname -- "$file")"
    install -m 0644 "$ROOT_DIR/$file" "$STAGE/$file"
done
chmod 0755 "$STAGE/bootstrap.sh" "$STAGE/install.sh" "$STAGE/update.sh" \
    "$STAGE/uninstall.sh" "$STAGE/bin/github-key"
# Bare release identity in the artifact: no -dev, no COMMIT.
printf '%s\n' "$BASE_VERSION" > "$STAGE/VERSION"
rm -f "$STAGE/COMMIT"

TARBALL="github-key-helper-$BASE_VERSION.tar.gz"
tar --sort=name --owner=0 --group=0 --numeric-owner \
    --mtime="@$SOURCE_DATE_EPOCH" \
    -cf - -C "$STAGE" . | gzip -n > "$OUTPUT_DIR/$TARBALL"
for asset in bootstrap.sh install.sh update.sh; do
    install -m 0755 "$ROOT_DIR/$asset" "$OUTPUT_DIR/$asset"
done

# Release notes: the [X.Y.Z] section, or [Unreleased] renamed to it.
awk -v version="$BASE_VERSION" '
    $0 ~ "^## \\[" version "\\]" { capture = 1; print; next }
    $0 ~ "^## \\[Unreleased\\]" && !capture {
        capture = 1; print "## [" version "]"; next
    }
    capture && /^## \[/ { exit }
    capture { print }
' "$ROOT_DIR/CHANGELOG.md" > "$OUTPUT_DIR/RELEASE-NOTES.md"
[[ -s "$OUTPUT_DIR/RELEASE-NOTES.md" ]] || fail "Release notes extraction produced an empty file."

(
    cd "$OUTPUT_DIR"
    sha256sum "$TARBALL" bootstrap.sh install.sh update.sh > SHA256SUMS
    sha256sum -c SHA256SUMS >/dev/null
)
ok "Release artifacts built in $OUTPUT_DIR:"
detail_list() { printf '       %s\n' "$*"; }
detail_list "$TARBALL"
detail_list "bootstrap.sh, install.sh, update.sh"
detail_list "SHA256SUMS (covers every asset, verified)"
detail_list "RELEASE-NOTES.md"
