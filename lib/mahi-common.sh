#!/usr/bin/env bash
# lib/mahi-common.sh
# Shared helpers for the install / uninstall / verify trio, posix side.
# Source this file: . "$(dirname "${BASH_SOURCE[0]}")/mahi-common.sh"

set -u

# --- output -----------------------------------------------------------------

if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
    _C_STEP=$'\033[36m'; _C_OK=$'\033[32m'; _C_WARN=$'\033[33m'; _C_BAD=$'\033[31m'; _C_OFF=$'\033[0m'
else
    _C_STEP=''; _C_OK=''; _C_WARN=''; _C_BAD=''; _C_OFF=''
fi

say_step() { printf '%s== %s%s\n' "$_C_STEP" "$*" "$_C_OFF"; }
say_ok()   { printf '%sOK   %s%s\n' "$_C_OK" "$*" "$_C_OFF"; }
say_warn() { printf '%sWARN %s%s\n' "$_C_WARN" "$*" "$_C_OFF"; }
say_bad()  { printf '%sFAIL %s%s\n' "$_C_BAD" "$*" "$_C_OFF"; }

# --- paths ------------------------------------------------------------------

# lib sits directly under the kit root.
kit_root() {
    local libdir
    libdir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    (cd "$libdir/.." && pwd)
}

# MAHI_OPENCODE_HOME wins, then XDG, then ~/.config/opencode.
opencode_home() {
    if [ -n "${MAHI_OPENCODE_HOME:-}" ]; then
        printf '%s' "$MAHI_OPENCODE_HOME"
        return 0
    fi
    printf '%s/opencode' "${XDG_CONFIG_HOME:-$HOME/.config}"
}

stamp() { date +%Y%m%d-%H%M%S; }

# Portable UTC ISO-8601 without GNU-only flags.
iso_now() { date -u +%Y-%m-%dT%H:%M:%SZ; }

# Relative path of $1 under the opencode home, for the backup mirror.
rel_under_home() {
    local target="$1" h
    h="$(opencode_home)"
    case "$target" in
        "$h"/*) printf '%s' "${target#"$h"/}" ;;
        "$h")   printf '.' ;;
        *)      printf '%s' "$(basename "$target")" ;;
    esac
}

# --- operations -------------------------------------------------------------

# Move an existing target into the backup mirror, then copy the source in.
# Returns 1 when the source is absent.
install_tree() {
    local src="$1" dst="$2" bakroot="$3" rel bak
    if [ ! -e "$src" ]; then
        say_bad "missing source $src"
        return 1
    fi
    if [ -e "$dst" ] || [ -L "$dst" ]; then
        rel="$(rel_under_home "$dst")"
        bak="$bakroot/$rel"
        mkdir -p "$(dirname "$bak")"
        rm -rf "$bak"
        mv "$dst" "$bak"
        say_warn "backed up $rel"
    fi
    mkdir -p "$(dirname "$dst")"
    rm -rf "$dst"
    cp -R "$src" "$dst"
    say_ok "installed $dst"
    return 0
}

remove_tree() {
    local target="$1"
    if [ ! -e "$target" ] && [ ! -L "$target" ]; then
        say_warn "absent $target"
        return 0
    fi
    rm -rf "$target"
    say_ok "removed $target"
}

# Non-empty regular file check.
test_file() {
    local path="$1" label="$2" size
    if [ -f "$path" ]; then
        size=$(wc -c < "$path" | tr -d ' ')
        if [ "${size:-0}" -gt 0 ]; then
            say_ok "$label ($size bytes)"
            return 0
        fi
    fi
    say_bad "$label missing or empty: $path"
    return 1
}

# Flatten the three skill corpora into $dst/<skill>/SKILL.md.
# A lane dir holds skills one level down, or is itself a skill when it carries
# SKILL.md at its root. Both shapes are walked. Duplicate names are first-wins.
install_skills() {
    local kit="$1" dst="$2" bakroot="$3"
    local list seenfile copied=0 skipped=0 lane skill rel bak name

    # Collect candidate skill dirs into a temp list, one absolute path per line.
    list="$(mktemp "${TMPDIR:-/tmp}/mahi-skills.XXXXXX")"
    trap 'rm -f "$list"' RETURN

    if [ -d "$kit/forge/skills" ]; then
        for lane in "$kit"/forge/skills/*/; do
            [ -d "$lane" ] || continue
            lane="${lane%/}"
            if [ -f "$lane/SKILL.md" ]; then
                printf '%s\n' "$lane" >> "$list"
                continue
            fi
            for skill in "$lane"/*/; do
                [ -d "$skill" ] || continue
                skill="${skill%/}"
                [ -f "$skill/SKILL.md" ] && printf '%s\n' "$skill" >> "$list"
            done
        done
    fi

    for rel in forge/curated-skills forge/mcp-skills; do
        [ -d "$kit/$rel" ] || continue
        for skill in "$kit/$rel"/*/; do
            [ -d "$skill" ] || continue
            skill="${skill%/}"
            [ -f "$skill/SKILL.md" ] && printf '%s\n' "$skill" >> "$list"
        done
    done

    if [ ! -s "$list" ]; then
        say_warn "no skill corpora found under forge"
        return 0
    fi

    if [ -e "$dst" ] || [ -L "$dst" ]; then
        rel="$(rel_under_home "$dst")"
        bak="$bakroot/$rel"
        mkdir -p "$(dirname "$bak")"
        rm -rf "$bak"
        mv "$dst" "$bak"
        say_warn "backed up $rel"
    fi
    mkdir -p "$dst"

    # Sorted so first-wins is deterministic across filesystem orderings.
    # Names land in a seenfile because bash 3.2 has no associative arrays.
    seenfile="$(mktemp "${TMPDIR:-/tmp}/mahi-seen.XXXXXX")"
    while IFS= read -r skill; do
        name="$(basename "$skill")"
        if grep -qxF -- "$name" "$seenfile"; then
            skipped=$((skipped + 1))
            continue
        fi
        printf '%s\n' "$name" >> "$seenfile"
        cp -R "$skill" "$dst/$name"
        copied=$((copied + 1))
    done < <(sort "$list")

    rm -f "$list" "$seenfile"
    say_ok "installed $copied skills into $dst ($skipped duplicate names skipped)"
    MAHI_SKILL_COUNT=$copied
    return 0
}

# The -Split build ships the trigger-dense example text in a companion archive. Restore
# it over the kit tree and check every file against the flat checksum list inside.
# Same resolution order as the PowerShell twin: MAHI_PAYLOAD_ZIP, kit root, kit parent.
restore_payloads() {
    kit="$1"
    # A -Lean build carries BUILD-VARIANT.txt and ships no companion corpus, so a leftover
    # payloads archive beside it must not trigger a passphrase prompt.
    if [ -f "$kit/BUILD-VARIANT.txt" ]; then
        say_ok "lean build - this archive carries no companion corpus"
        return 1
    fi
    archive=""
    for c in "${MAHI_PAYLOAD_ZIP:-}" "$kit/MAHI-KIT-PAYLOADS.zip" "$(dirname "$kit")/MAHI-KIT-PAYLOADS.zip"; do
        if [ -n "$c" ] && [ -f "$c" ]; then archive="$c"; break; fi
    done
    if [ -z "$archive" ]; then
        say_warn "no payload archive - installing without the withheld example text (set MAHI_PAYLOAD_ZIP to re-add it)"
        return 1
    fi
    if ! have unzip; then
        say_warn "unzip not found - extract $archive over the kit root by hand"
        return 1
    fi
    sha_tool=""
    if have sha256sum; then sha_tool="sha256sum"
    elif have shasum; then sha_tool="shasum -a 256"
    fi

    tmp="$(mktemp -d "${TMPDIR:-/tmp}/mahi-payloads.XXXXXX")" || { say_bad "mktemp failed"; return 1; }
    if ! unzip -qq "$archive" -d "$tmp"; then say_bad "cannot unpack $archive"; rm -rf "$tmp"; return 1; fi
    sums="$tmp/_payload-checksums.txt"
    if [ ! -f "$sums" ] && [ -f "$tmp/payload.aes" ]; then
        # The MAHIPAY1 container is opened by lib/payload-crypto.ps1 on Windows. There is no
        # stdlib AES in bash, and inventing one here would be worse than asking for the
        # plain companion archive, which -Split also produces.
        say_warn "payload archive is sealed (payload.aes) - the posix installer cannot open it"
        say_warn "use MAHI-KIT-PAYLOADS.zip from a plain -Split build, or run the Windows installer"
        rm -rf "$tmp"
        return 1
    fi
    if [ ! -f "$sums" ]; then
        say_bad "payload archive has no _payload-checksums.txt: $archive"
        rm -rf "$tmp"
        return 1
    fi

    bad=0; n=0
    while IFS= read -r line; do
        want="${line%% *}"
        rel="${line#* }"
        rel="${rel#\*}"
        if [ -z "$want" ] || [ -z "$rel" ]; then continue; fi
        n=$((n + 1))
        src="$tmp/$rel"
        if [ ! -f "$src" ]; then bad=$((bad + 1)); say_bad "payload missing $rel"; continue; fi
        if [ -n "$sha_tool" ]; then
            got="$($sha_tool "$src" | cut -d' ' -f1)"
            if [ "$got" != "$want" ]; then bad=$((bad + 1)); say_bad "payload hash mismatch $rel"; continue; fi
        fi
        mkdir -p "$(dirname "$kit/$rel")"
        cp -f "$src" "$kit/$rel"
        # drop the sibling notice the splitter left for non-markdown files
        rm -f "$kit/$rel.withheld.txt"
    done < "$sums"
    rm -rf "$tmp"

    if [ "$bad" -ne 0 ]; then
        say_bad "payload restore rejected $bad of $n files"
        return 1
    fi
    if [ -z "$sha_tool" ]; then
        say_warn "no sha256 tool found - restored $n payload files unverified"
    else
        say_ok "restored $n payload files from $archive (sha256 verified)"
    fi
    return 0
}

# Run a command, echo nothing on success, the captured output on failure.
have() { command -v "$1" >/dev/null 2>&1; }

# First interpreter that actually executes. Windows ships a python3 alias stub
# that answers command -v and then fails, so presence alone is not enough.
find_python() {
    local c
    for c in python3 python; do
        if command -v "$c" >/dev/null 2>&1 && "$c" -c 'pass' >/dev/null 2>&1; then
            printf '%s' "$c"
            return 0
        fi
    done
    return 1
}

# --- tiny json ---------------------------------------------------------------

# Quote a string as a JSON value. Escapes backslash, quote and control chars.
json_str() {
    printf '"%s"' "$(printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g' -e 's/\t/\\t/g')"
}

# Pull a top-level string value out of the state record. No jq dependency.
json_get() {
    local file="$1" key="$2" out
    out=$(grep -o "\"$key\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" "$file" 2>/dev/null | head -n 1)
    out=${out#*:}
    out=$(printf '%s' "$out" | sed -e 's/^[[:space:]]*"//' -e 's/"[[:space:]]*$//')
    printf '%s' "$out"
}
