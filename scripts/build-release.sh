#!/usr/bin/env bash
set -Eeuo pipefail

# Build the reproducible stable-release artifacts from an explicit
# runtime allowlist, never from "everything in the checkout": tests,
# CI configuration and local files cannot leak into a release. The
# same source tree and SOURCE_DATE_EPOCH always produce the same
# bytes (sorted entries, owner/group 0:0, fixed mtime, gzip -n,
# normalized modes). Files live in the tarball ROOT (no top-level
# directory); bootstrap.sh extracts without --strip-components and
# expects VERSION in the root.
#
# Usage:
#   bash scripts/build-release.sh [--tag vX.Y.Z] [--output-dir DIR]
#   bash scripts/build-release.sh --check-only [--tag vX.Y.Z]
#
# Outputs in the output directory (default: dist/):
#   github-key-helper-X.Y.Z.tar.gz
#   bootstrap.sh   (online entry point asset, mode 0755)
#   install.sh     (installer asset, mode 0755)
#   update.sh      (updater asset, mode 0755)
#   SHA256SUMS     (covers the tarball and all script assets)
#   RELEASE-NOTES.md (extracted from CHANGELOG.md, not an asset)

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
    printf '  --tag vX.Y.Z      Release tag; must match the VERSION file.\n'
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
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "VERSION is not X.Y.Z: '$VERSION'"
if [[ -z "$TAG" ]]; then
    TAG="v$VERSION"
fi
[[ "$TAG" == "v$VERSION" ]] || fail "Tag $TAG does not match VERSION $VERSION."
grep -q "^## \[$VERSION\]" "$ROOT_DIR/CHANGELOG.md" \
    || fail "CHANGELOG.md has no section for [$VERSION]."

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
ok "Tag $TAG, VERSION $VERSION and CHANGELOG.md agree; allowlist complete."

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

TARBALL="github-key-helper-$VERSION.tar.gz"
tar --sort=name --owner=0 --group=0 --numeric-owner \
    --mtime="@$SOURCE_DATE_EPOCH" \
    -cf - -C "$STAGE" . | gzip -n > "$OUTPUT_DIR/$TARBALL"
for asset in bootstrap.sh install.sh update.sh; do
    install -m 0755 "$ROOT_DIR/$asset" "$OUTPUT_DIR/$asset"
done

# Release notes: the CHANGELOG section for this version.
awk -v version="$VERSION" '
    $0 ~ "^## \\[" version "\\]" { capture = 1; print; next }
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
