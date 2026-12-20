# shellcheck shell=bash
# Name validation and SSH config inspection for bin/github-key.
# Contract: lib/output.sh sourced first, SSH_DIR/CONFIG set.

valid_owner() {
    # GitHub owner rules: single hyphens only, max. 39 chars.
    [[ "$1" =~ ^[A-Za-z0-9]+(-[A-Za-z0-9]+)*$ ]] && (( ${#1} <= 39 ))
}

valid_repo() {
    [[ "$1" =~ ^[A-Za-z0-9._-]+$ ]] && [[ "$1" != "." && "$1" != ".." ]] && (( ${#1} <= 100 ))
}

# First IdentityFile of the Host block containing $1 (exit 1:
# no block, 2: none set). Exact alias match only; Include unseen.
config_identity() {
    [[ -f "$CONFIG" ]] || return 1
    awk -v alias="$1" '
        /^[[:space:]]*#/ { next }
        {
            line = $0
            sub(/^[[:space:]]*/, "", line)
            if (line ~ /^[Hh][Oo][Ss][Tt]([[:space:]=]|$)/) {
                rest = line
                sub(/^[Hh][Oo][Ss][Tt][[:space:]]*=?[[:space:]]*/, "", rest)
                n = split(rest, parts, /[[:space:]]+/)
                in_block = 0
                for (i = 1; i <= n; i++) {
                    if (parts[i] == alias) { in_block = 1; found_block = 1 }
                }
                next
            }
            if (line ~ /^[Mm][Aa][Tt][Cc][Hh]([[:space:]=]|$)/) {
                in_block = 0
                next
            }
            if (in_block && line ~ /^[Ii][Dd][Ee][Nn][Tt][Ii][Tt][Yy][Ff][Ii][Ll][Ee]([[:space:]=]|$)/) {
                value = line
                sub(/^[Ii][Dd][Ee][Nn][Tt][Ii][Tt][Yy][Ff][Ii][Ll][Ee][[:space:]]*=?[[:space:]]*/, "", value)
                print value
                found_identity = 1
                exit 0
            }
        }
        END {
            if (found_identity) exit 0
            if (found_block) exit 2
            exit 1
        }
    ' "$CONFIG"
}

alias_exists() {
    local status
    config_identity "$1" >/dev/null && status=0 || status=$?
    [[ $status -ne 1 ]]
}

