# shellcheck shell=bash
# Shared helpers for bin/github-key:
# name validation and SSH config inspection. Expects lib/output.sh
# to be sourced first and SSH_DIR/CONFIG to be set by the caller.

valid_owner() {
    # GitHub usernames/organizations: alphanumeric or single hyphens,
    # never starting or ending with a hyphen, max. 39 characters.
    [[ "$1" =~ ^[A-Za-z0-9]+(-[A-Za-z0-9]+)*$ ]] && (( ${#1} <= 39 ))
}

valid_repo() {
    [[ "$1" =~ ^[A-Za-z0-9._-]+$ ]] && [[ "$1" != "." && "$1" != ".." ]] && (( ${#1} <= 100 ))
}

# Print the first IdentityFile value of the Host block containing $1.
# Exit 1 if there is no such block, exit 2 if the block has none.
# Exact alias match on real Host lines only: commented-out lines do
# not match, and dots in repository names are not regex wildcards.
# Note: aliases defined via Include directives are not seen here.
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

