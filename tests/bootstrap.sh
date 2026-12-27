#!/usr/bin/env bash
set -uo pipefail

# Bootstrap channel tests with PATH stubs for curl and git:
# stable verified + fail-closed without release, dev clone from
# the local clone origin, selection never forwarded.

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
# shellcheck disable=SC1091 # sourced via ROOT_DIR at runtime
source "$ROOT_DIR/tests/lib/harness.sh"

WORK="$(mktemp -d)"
trap 'rm -rf -- "$WORK"' EXIT
mkdir -p "$WORK/stub-bin" "$WORK/dist" "$WORK/tree"
bash "$ROOT_DIR/scripts/build-release.sh" --output-dir "$WORK/dist" >/dev/null 2>&1
tar -xzf "$WORK/dist/github-key-helper-1.0.0.tar.gz" -C "$WORK/tree"
mkdir -p "$WORK/dev-tree"
tar -xzf "$WORK/dist/github-key-helper-1.0.0.tar.gz" -C "$WORK/dev-tree"
echo "1.0.0-dev" > "$WORK/dev-tree/VERSION"
echo "abc1234" > "$WORK/dev-tree/COMMIT"

cat > "$WORK/stub-bin/curl" <<'STUB'
#!/usr/bin/env bash
# Stub curl: serves a fake GitHub release from $STUB_DIST.
out="" url=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        -o) out="$2"; shift 2 ;;
        http://*|https://*) url="$1"; shift ;;
        *) shift ;;
    esac
done
echo "curl $url" >> "$STUB_LOG"
case "$url" in
    *api.github.com*)
        if [[ "${STUB_MODE:-ok}" == "norelease" ]]; then
            echo "curl: (22) 404" >&2
            exit 22
        fi
        cat > "$out" <<JSON
{"tag_name": "v1.0.0", "assets": [
 {"browser_download_url": "https://example.invalid/releases/v1.0.0/github-key-helper-1.0.0.tar.gz"},
 {"browser_download_url": "https://example.invalid/releases/v1.0.0/SHA256SUMS"}]}
JSON
        ;;
    *github-key-helper-1.0.0.tar.gz)
        cp "$STUB_DIST/github-key-helper-1.0.0.tar.gz" "$out"
        ;;
    *SHA256SUMS)
        if [[ "${STUB_MODE:-ok}" == "badsum" ]]; then
            echo "0000000000000000000000000000000000000000000000000000000000000000  github-key-helper-1.0.0.tar.gz" > "$out"
        else
            cp "$STUB_DIST/SHA256SUMS" "$out"
        fi
        ;;
    *)
        echo "stub curl: unexpected URL $url" >&2
        exit 22
        ;;
esac
STUB

cat > "$WORK/stub-bin/git" <<'STUB'
#!/usr/bin/env bash
# Stub git: origin lookup and clone from the fixture tree.
echo "git $*" >> "$STUB_LOG"
args=" $* "
if [[ "$args" == *" remote get-url origin "* ]]; then
    if [[ -n "${STUB_ORIGIN:-}" ]]; then
        echo "$STUB_ORIGIN"
        exit 0
    fi
    exit 1
fi
if [[ "$args" == *" clone "* ]]; then
    dest="${@: -1}"
    mkdir -p "$dest"
    cp -a "$STUB_TREE/." "$dest/"
    exit 0
fi
exit 1
STUB
chmod +x "$WORK/stub-bin/curl" "$WORK/stub-bin/git"

export PATH="$WORK/stub-bin:$PATH"
export STUB_DIST="$WORK/dist"
export STUB_TREE="$WORK/dev-tree"
export STUB_LOG="$WORK/stub.log"
export HOME="$WORK/home"
mkdir -p "$HOME"
cd "$WORK" || exit 1

run_bootstrap() {
    local root="$1"
    shift
    GITHUB_KEY_HELPER_ROOT="$root" GITHUB_KEY_HELPER_TEST_INSTALL=true \
        bash "$ROOT_DIR/bootstrap.sh" "$@"
}

# Stable: verified install into a test root.
: > "$STUB_LOG"
check "stable install via bootstrap" run_bootstrap "$WORK/root-stable" install
check_output "stable installed version" "github-key 1.0.0" \
    "$WORK/root-stable/usr/local/bin/github-key" --version
check "stable used releases/latest API" grep -q "releases/latest" "$STUB_LOG"

# Stable pinned.
check "pinned update via bootstrap" run_bootstrap "$WORK/root-stable" update --version v1.0.0
check "pinned used tags API" grep -q "releases/tags/v1.0.0" "$STUB_LOG"

# Fail closed without a release: no install, no main fallback.
export STUB_MODE=norelease
check_fails "no release fails closed" run_bootstrap "$WORK/root-none" install
check "nothing installed without release" test ! -e "$WORK/root-none/opt/github-key-helper"
unset STUB_MODE

# Checksum mismatch fails closed.
export STUB_MODE=badsum
check_fails "checksum mismatch fails closed" run_bootstrap "$WORK/root-bad" install
check "nothing installed on bad checksum" test ! -e "$WORK/root-bad/opt/github-key-helper"
unset STUB_MODE

# Dev without clone and without override fails closed.
export STUB_ORIGIN=""
check_fails "dev without clone fails closed" run_bootstrap "$WORK/root-dev-none" install --channel dev

# Dev clones main from the local clone origin verbatim (SSH alias).
export STUB_ORIGIN="git@github-maralexofficial-github-key-helper:maralexofficial/github-key-helper.git"
: > "$STUB_LOG"
check "dev install clones from origin" run_bootstrap "$WORK/root-dev" install --channel dev
check "clone used origin verbatim" grep -q "clone --quiet --depth 1 --branch main git@github-maralexofficial-github-key-helper:maralexofficial/github-key-helper.git" "$STUB_LOG"
check_output "dev installed version" "github-key 1.0.0-dev+abc1234" \
    "$WORK/root-dev/usr/local/bin/github-key" --version

# Dev with explicit repository override (slug) wins over origin.
: > "$STUB_LOG"
check "dev install with override" env GITHUB_KEY_HELPER_REPOSITORY="someoneelse/github-key-helper" \
    GITHUB_KEY_HELPER_ROOT="$WORK/root-dev-override" GITHUB_KEY_HELPER_TEST_INSTALL=true \
    bash "$ROOT_DIR/bootstrap.sh" install --channel dev
check "override clone URL used" grep -q "clone --quiet --depth 1 --branch main https://github.com/someoneelse/github-key-helper.git" "$STUB_LOG"
unset STUB_ORIGIN

# Selection consumed (install.sh would refuse --channel);
# unknown arguments must still reach the installer.
check_fails "unknown arg forwarded to installer" run_bootstrap "$WORK/root-fwd" install --bogus
check_fails "version+dev combination refused" run_bootstrap "$WORK/root-x" install --channel dev --version v1.0.0
check_fails "unknown mode refused" bash "$ROOT_DIR/bootstrap.sh" frobnicate

harness_summary "bootstrap"
