#!/usr/bin/env bash
# Checks each skill folder: the frontmatter, the size, the relative links,
# the Simple English modal verbs, and text that looks like a secret.
# Usage: scripts/check-skills.sh

set -euo pipefail

fail=0

problem() {
    printf 'FAIL %s\n' "$*"
    fail=1
}

check_skill() {
    local dir="$1" file name lines description link target

    file="$dir/SKILL.md"
    name=$(basename -- "$dir")

    if [ ! -f "$file" ]; then
        problem "$dir has no SKILL.md"
        return
    fi

    if [ "$(head -n 1 "$file")" != "---" ]; then
        problem "$file does not start with YAML frontmatter"
    fi

    if ! grep -qx "name: $name" "$file"; then
        problem "$file: the name in the frontmatter must be '$name'"
    fi

    if ! printf '%s' "$name" | grep -Eq '^[a-z0-9]+(-[a-z0-9]+)*$'; then
        problem "$file: the name must be lower case words with hyphens"
    fi

    description=$(sed -n 's/^description: //p' "$file" | head -n 1)
    if [ -z "$description" ]; then
        problem "$file: the frontmatter has no description"
    elif [ "${#description}" -gt 1024 ]; then
        problem "$file: the description has ${#description} characters (max 1024)"
    fi

    lines=$(wc -l <"$file")
    if [ "$lines" -ge 500 ]; then
        problem "$file: $lines lines (max 499). Move detail to references/."
    fi

    while IFS= read -r link; do
        case "$link" in
            http://* | https://* | \#*) continue ;;
        esac
        target="$dir/${link%%#*}"
        [ -e "$target" ] || problem "$file: the link $link does not resolve"
    done < <(grep -o '](\([^)]*\))' "$file" | sed 's/^](//; s/)$//')
}

check_text() {
    local hits

    # Simple English: use can, will and must. Code blocks are not checked.
    hits=$(awk '/^```/ { code = !code; next } !code' "$1" | grep -n -i -w -E 'should|would|might|could' || true)
    if [ -n "$hits" ]; then
        problem "$1 uses a banned modal verb:"
        printf '%s\n' "$hits" | sed 's/^/    /'
    fi

    # Text that looks like a real secret.
    if grep -n -E '(ghp_|github_pat_|sk-[A-Za-z0-9]{20}|AKIA[0-9A-Z]{16}|xox[bp]-|-----BEGIN [A-Z ]*PRIVATE KEY)' "$1"; then
        problem "$1 has text that looks like a secret"
    fi
}

main() {
    local dir file

    cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."

    for dir in skills/*/; do
        check_skill "${dir%/}"
    done

    while IFS= read -r file; do
        check_text "$file"
    done < <(find skills README.md -name '*.md')

    if [ "$fail" -ne 0 ]; then
        exit 1
    fi

    printf 'All skills pass.\n'
}

main "$@"
