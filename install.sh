#!/usr/bin/env bash
# Installs the ferrule skills into the skills folder of each agent config on this machine.
#
# Targets:
#   - $CLAUDE_CONFIG_DIR, if it is set and the folder exists
#   - ~/.claude, if it exists
#   - each ~/.claude-* folder that has settings.json or .claude.json
#   - ~/.codex/skills and ~/.agents/skills, if ~/.codex or ~/.agents exists
#
# Usage: ./install.sh [--dry-run] [--copy] [--help]
#
# The default is a symlink to this repo, so `git pull` updates every agent.
# A folder with the same name that is not a ferrule skill is never changed.

set -euo pipefail

DRY_RUN=0
MODE="link"
REPO=""
LINKED=0
COPIED=0
CURRENT=0
SKIPPED=0

usage() {
    cat <<'TEXT'
Usage: ./install.sh [--dry-run] [--copy] [--help]

Installs each folder in skills/ into the skills folder of every agent config
that exists on this machine.

  --dry-run  Print what the script will do. Change nothing.
  --copy     Copy the skills. The default is a symlink to this repo.
  --help     Print this text.

A folder with the same name that ferrule did not install is never changed.
TEXT
}

say() {
    if [ "$DRY_RUN" -eq 1 ]; then
        printf '[dry-run] %s\n' "$*"
    else
        printf '%s\n' "$*"
    fi
}

run() {
    if [ "$DRY_RUN" -eq 0 ]; then
        "$@"
    fi
}

parse_args() {
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --dry-run) DRY_RUN=1 ;;
            --copy) MODE="copy" ;;
            -h | --help)
                usage
                exit 0
                ;;
            *)
                printf 'Error: unknown option %s\n' "$1" >&2
                usage >&2
                exit 2
                ;;
        esac
        shift
    done
}

# Prints the physical path of an existing folder.
real_dir() {
    (cd -P -- "$1" 2>/dev/null && pwd)
}

# Prints one skills folder for each agent config, with no duplicates.
targets() {
    local candidates=() dir parent seen="" real

    if [ -n "${CLAUDE_CONFIG_DIR:-}" ] && [ -d "$CLAUDE_CONFIG_DIR" ]; then
        candidates+=("$CLAUDE_CONFIG_DIR/skills")
    fi

    if [ -d "$HOME/.claude" ]; then
        candidates+=("$HOME/.claude/skills")
    fi

    for dir in "$HOME"/.claude-*; do
        [ -d "$dir" ] || continue
        if [ -f "$dir/settings.json" ] || [ -f "$dir/.claude.json" ]; then
            candidates+=("$dir/skills")
        fi
    done

    for parent in "$HOME/.codex" "$HOME/.agents"; do
        if [ -d "$parent" ]; then
            candidates+=("$parent/skills")
        fi
    done

    for dir in "${candidates[@]}"; do
        parent=$(dirname -- "$dir")
        real="$(real_dir "$parent")/skills"
        case "$seen" in
            *"|$real|"*) continue ;;
        esac
        seen="$seen|$real|"
        printf '%s\n' "$real"
    done
}

# True when a path is a skill folder that ferrule installed: a copy with a
# .ferrule marker, or a symlink into a ferrule clone (the clone root has .ferrule).
is_ferrule() {
    local path="$1" target

    if [ -L "$path" ]; then
        target=$(readlink -- "$path")
        if [ -d "$path" ]; then
            [ -f "$path/../../.ferrule" ] && return 0
            target=$(real_dir "$path")
            [ -f "$(dirname -- "$(dirname -- "$target")")/.ferrule" ] && return 0
            return 1
        fi
        # A broken symlink: accept it only if it pointed into a ferrule skills folder.
        case "$target" in
            */ferrule/skills/*) return 0 ;;
        esac
        return 1
    fi

    [ -d "$path" ] && [ -f "$path/.ferrule" ]
}

remove_ferrule_path() {
    local path="$1"

    if [ -L "$path" ]; then
        run rm -- "$path"
    else
        run rm -r -- "$path"
    fi
}

place() {
    local src="$1" dest="$2"

    if [ "$MODE" = link ]; then
        run ln -s -- "$src" "$dest"
    else
        run cp -R -- "$src" "$dest"
        if [ "$DRY_RUN" -eq 0 ]; then
            printf 'ferrule skill copied from %s at %s\n' "$src" "$(git -C "$REPO" rev-parse --short HEAD 2>/dev/null || echo unknown)" >"$dest/.ferrule"
        fi
    fi
}

install_skill() {
    local src="$1" skills_dir="$2" name dest

    name=$(basename -- "$src")
    dest="$skills_dir/$name"

    if [ -L "$dest" ] || [ -e "$dest" ]; then
        if [ "$MODE" = link ] && [ -L "$dest" ] && [ "$(real_dir "$dest" || true)" = "$src" ]; then
            say "ok      $dest (already linked)"
            CURRENT=$((CURRENT + 1))
            return
        fi

        if ! is_ferrule "$dest"; then
            say "skip    $dest (a skill with this name exists and ferrule did not install it)"
            SKIPPED=$((SKIPPED + 1))
            return
        fi

        say "replace $dest (an older ferrule install)"
        remove_ferrule_path "$dest"
    fi

    place "$src" "$dest"

    if [ "$MODE" = link ]; then
        say "link    $dest -> $src"
        LINKED=$((LINKED + 1))
    else
        say "copy    $src -> $dest"
        COPIED=$((COPIED + 1))
    fi
}

main() {
    local skills_dir src found=0

    parse_args "$@"

    REPO=$(real_dir "$(dirname -- "${BASH_SOURCE[0]}")")
    if [ ! -f "$REPO/.ferrule" ] || [ ! -d "$REPO/skills" ]; then
        printf 'Error: %s is not a ferrule clone.\nFix: Run install.sh from the root of the ferrule repo.\n' "$REPO" >&2
        exit 1
    fi

    while IFS= read -r skills_dir; do
        found=1
        if [ ! -d "$skills_dir" ]; then
            say "mkdir   $skills_dir"
            run mkdir -p -- "$skills_dir"
        fi

        for src in "$REPO"/skills/*/; do
            src="${src%/}"
            [ -f "$src/SKILL.md" ] || continue
            install_skill "$src" "$skills_dir"
        done
    done < <(targets)

    if [ "$found" -eq 0 ]; then
        printf 'Error: no agent config folder found.\nFix: Start Claude Code one time, or set CLAUDE_CONFIG_DIR.\n' >&2
        exit 1
    fi

    say "done: $LINKED linked, $COPIED copied, $CURRENT already current, $SKIPPED skipped"
}

main "$@"
