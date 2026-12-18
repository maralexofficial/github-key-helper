#!/usr/bin/env bash
set -uo pipefail

# Run every suite and report honest pass/fail totals.

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
SUITES=(github-key installer bootstrap)
FAILED_SUITES=()

for suite in "${SUITES[@]}"; do
    printf '[INFO] Suite: %s\n' "$suite"
    if bash "$ROOT_DIR/tests/$suite.sh"; then
        printf '[ OK ] Suite %s passed.\n' "$suite"
    else
        printf '[FAIL] Suite %s failed.\n' "$suite" >&2
        FAILED_SUITES+=("$suite")
    fi
done

if [[ ${#FAILED_SUITES[@]} -gt 0 ]]; then
    printf '[FAIL] Failing suites: %s\n' "${FAILED_SUITES[*]}" >&2
    exit 1
fi
printf '[ OK ] All %d suites passed.\n' "${#SUITES[@]}"
