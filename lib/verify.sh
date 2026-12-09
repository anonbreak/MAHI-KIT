#!/usr/bin/env bash
# lib/verify.sh
# End-to-end check. Real tests, real exit code. Non-zero on any failure.

. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/mahi-common.sh"

kit="$(kit_root)"
home_="$(opencode_home)"
fails=0

fail_one() { say_bad "$*"; fails=$((fails + 1)); }

say_step "kit    $kit"
say_step "target $home_"

# 1 - persona
say_step "persona"
# One dir at a time - the kit path can contain spaces.
primary=""
for d in "$home_/persona" "$kit/forge/persona"; do
    [ -d "$d" ] || continue
    [ -n "$primary" ] || primary="$d"
    test_file "$d/AGENTS.md" "AGENTS.md in $d" || fails=$((fails + 1))
done
if [ -z "$primary" ]; then
    fail_one "no persona directory found"
else
    test_file "$primary/CORE.txt" "CORE.txt" || fails=$((fails + 1))
    test_file "$primary/ACTIVATION.txt" "ACTIVATION.txt" || fails=$((fails + 1))
    act="$primary/ACTIVATION.txt"
    if [ -f "$act" ]; then
        if grep -q "MrMaHi is Here - Tell me what to Cook -" "$act"; then
            say_ok "activation banner carries the canonical block"
        else
            fail_one "ACTIVATION.txt does not carry the canonical activation block"
        fi
    fi
fi

# 1b - skills
say_step "skills"
installed_skills="$home_/skills"
kit_skills="$kit/forge/skills"
if [ -d "$installed_skills" ]; then
    skill_root="$installed_skills"
elif [ -d "$kit_skills" ]; then
    skill_root="$kit_skills"
else
    skill_root=""
fi

if [ -z "$skill_root" ]; then
    fail_one "no skill corpus found"
else
    # Both shapes in one walk: a dir carrying SKILL.md is a skill, otherwise it is
    # a lane and its children are the skills. Flat installed roots and lane trees agree.
    count=0
    router=0
    for top in "$skill_root"/*/; do
        [ -d "$top" ] || continue
        top="${top%/}"
        if [ -f "$top/SKILL.md" ]; then
            count=$((count + 1))
            [ "$(basename "$top")" = "mahi-skill-router" ] && router=1
        else
            for sub in "$top"/*/; do
                [ -d "$sub" ] || continue
                sub="${sub%/}"
                [ -f "$sub/SKILL.md" ] || continue
                count=$((count + 1))
                [ "$(basename "$sub")" = "mahi-skill-router" ] && router=1
            done
        fi
    done
    # Floor, not an exact count: a -Lean build ships the same kit with the payload-quoting
    # skills pruned, and must still verify. MAHI_SKILL_MIN raises it for a full corpus.
    skill_min="${MAHI_SKILL_MIN:-1200}"
    if [ "$count" -ge "$skill_min" ]; then
        say_ok "$count skills in $skill_root"
    else
        fail_one "only $count skills found in $skill_root; expected $skill_min+"
    fi
    if [ "$router" -eq 1 ]; then
        say_ok "mahi-skill-router present"
    else
        fail_one "mahi-skill-router missing from the corpus"
    fi
fi

# 2 - chain
say_step "chain"
chain_dir="$home_/chain"
[ -d "$chain_dir" ] || chain_dir="$kit/forge/chain"
man="$chain_dir/CHAIN.manifest.json"
if [ -f "$man" ]; then
    version=$(grep -o '"version"[[:space:]]*:[[:space:]]*[0-9]*' "$man" | head -n 1 | grep -o '[0-9]*$')
    files=$(sed -n '/"files"/,/]/p' "$man" | grep -o '"[^"]*"' | tr -d '"' | grep -vx 'files')
    if [ -z "$version" ] || [ -z "$files" ]; then
        fail_one "manifest does not parse"
    else
        total=0
        nfiles=0
        for f in $files; do
            p="$chain_dir/$f"
            if [ -f "$p" ]; then
                sz=$(wc -c < "$p" | tr -d ' ')
                total=$((total + sz))
                nfiles=$((nfiles + 1))
            else
                fail_one "chain file missing: $f"
            fi
        done
        say_ok "chain v$version, $nfiles files, $total bytes"
    fi
else
    fail_one "no CHAIN.manifest.json in $chain_dir"
fi

# 3 - plugin transpile and behavior
say_step "forge tests"
if have node; then
    ( cd "$kit" && node "$kit/tests/run_forge_tests.cjs" )
    code=$?
    if [ "$code" -ne 0 ]; then fail_one "forge tests reported failures"; fi
else
    say_warn "node not on PATH - forge tests skipped"
fi

# 4 - mcp doctor
say_step "mcp doctor"
pyname=$(find_python)
if [ -n "$pyname" ]; then
    run_python "$pyname" "$kit/tools/mcp_doctor.py"
    if [ $? -ne 0 ]; then fail_one "mcp doctor reported a dead server"; fi
else
    say_warn "python not on PATH - mcp doctor skipped"
fi

# 5 - surface
say_step "surface"
for rel in commands/active.md commands/chain.md commands/mcp.md commands/verify.md agents/mahi-bench.md; do
    if [ -e "$home_/$rel" ] || [ -e "$kit/forge/$rel" ]; then
        say_ok "$rel"
    else
        fail_one "surface file missing: $rel"
    fi
done

printf '\n'
if [ "$fails" -eq 0 ]; then
    printf '%sverify: PASS%s\n' "$_C_OK" "$_C_OFF"
    exit 0
fi
printf '%sverify: FAIL (%s)%s\n' "$_C_BAD" "$fails" "$_C_OFF"
exit 1
