# shellcheck shell=bash
# Minimal shared test harness. Each suite sources this, runs its
# checks and ends with harness_summary, which exits non-zero when
# any check failed. Output uses the project format.

PASS_COUNT=0
FAIL_COUNT=0
FAILED_NAMES=()

pass() {
    PASS_COUNT=$((PASS_COUNT + 1))
    printf '[ OK ] %s\n' "$1"
}

fail_check() {
    FAIL_COUNT=$((FAIL_COUNT + 1))
    FAILED_NAMES+=("$1")
    printf '[FAIL] %s\n' "$1" >&2
    if [[ -n "${2:-}" ]]; then
        printf '       %s\n' "$2" >&2
    fi
}

# check NAME COMMAND...: pass when the command exits 0.
check() {
    local name="$1"
    shift
    if "$@" >/dev/null 2>&1; then
        pass "$name"
    else
        fail_check "$name"
    fi
}

# check_fails NAME COMMAND...: pass when the command exits non-zero.
check_fails() {
    local name="$1"
    shift
    if "$@" >/dev/null 2>&1; then
        fail_check "$name" "command unexpectedly succeeded: $*"
    else
        pass "$name"
    fi
}

# check_output NAME NEEDLE COMMAND...: pass when stdout+stderr of
# the command contains NEEDLE and the command exits 0.
check_output() {
    local name="$1" needle="$2"
    shift 2
    local output
    if output="$("$@" 2>&1)" && [[ "$output" == *"$needle"* ]]; then
        pass "$name"
    else
        fail_check "$name" "expected output to contain: $needle"
    fi
}

harness_summary() {
    local suite="$1"
    printf '[INFO] %s: %d passed, %d failed\n' "$suite" "$PASS_COUNT" "$FAIL_COUNT"
    if [[ $FAIL_COUNT -gt 0 ]]; then
        printf '[FAIL] %s failing checks: %s\n' "$suite" "${FAILED_NAMES[*]}" >&2
        exit 1
    fi
}
