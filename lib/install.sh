#!/usr/bin/env bash
# lib/install.sh
# Install the bench into the OpenCode home. Idempotent, backs up what it replaces.

. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/mahi-common.sh"

kit="$(kit_root)"
home_="$(opencode_home)"
st=$(stamp)
bak="$home_/.mahi-backup/$st"

say_step "kit    $kit"
say_step "target $home_"
mkdir -p "$home_" "$home_/.mahi-forge"

# A -Split build ships its example text beside the installer. Restore and checksum-verify
# it before any tree is copied, so the installed home matches the single-archive build.
say_step "payload restore"
restore_payloads "$kit" || true

ok=0

install_tree "$kit/forge/persona"   "$home_/persona"   "$bak" || ok=1
install_tree "$kit/forge/chain"     "$home_/chain"     "$bak" || ok=1
install_tree "$kit/forge/commands"  "$home_/commands"  "$bak" || ok=1
install_tree "$kit/forge/agents"    "$home_/agents"    "$bak" || ok=1
install_tree "$kit/forge/plugins/mahi-forge" "$home_/plugins/mahi-forge" "$bak" || ok=1

# Skill corpora: 1400+ skills from the three trees, flattened to one dir per skill.
MAHI_SKILL_COUNT=0
install_skills "$kit" "$home_/skills" "$bak" || ok=1
if [ "${MAHI_SKILL_COUNT:-0}" -lt 1 ]; then ok=1; fi

# Runtimes first: if python or node is missing, install it now so the bootstrap
# below has what it needs. Warn-never-fail - a still-missing runtime just skips steps.
say_step "runtime ensure (python + node)"
ensure="$kit/lib/ensure-runtimes.sh"
if [ -f "$ensure" ]; then
    bash "$ensure" || true
else
    say_warn "lib/ensure-runtimes.sh missing - skipping runtime check"
fi

# Runtime the zip does not carry: per-server venvs and node_modules. Skipped when the
# tree is already built, so a full kit install pays nothing extra.
say_step "bootstrap (python venvs + node_modules)"
bootstrap="$kit/lib/bootstrap.sh"
if [ -f "$bootstrap" ]; then
    bash "$bootstrap" || say_warn "bootstrap reported failures - mcp servers may stay blocked; re-run lib/bootstrap.sh once npm/python are reachable"
else
    say_warn "lib/bootstrap.sh missing - skipping dependency restore"
fi

# MCP config fragment. Never merged into opencode.json by force - written beside it.
say_step "mcp config fragment"
frag="$home_/mcp.mahi.json"
pyname=$(find_python)
if [ -n "$pyname" ]; then
    run_python "$pyname" "$kit/tools/mcp_doctor.py" --emit-config --out "$frag"
    if [ -f "$frag" ]; then
        say_ok "wrote $frag"
    else
        say_warn "config fragment not written; run tools/mcp_doctor.py --emit-config manually"
    fi
else
    say_warn "python not on PATH - skipping the mcp config fragment"
fi

# Stamp the state dir so uninstall knows what this kit installed.
manifest="$home_/.mahi-forge/installed.json"
{
    printf '{\n'
    printf '  "kit": %s,\n'   "$(json_str "$kit")"
    printf '  "stamp": %s,\n' "$(json_str "$st")"
    printf '  "backup": %s,\n' "$(json_str "$bak")"
    printf '  "generated": %s,\n' "$(json_str "$(iso_now)")"
    printf '  "paths": ["persona", "chain", "commands", "agents", "plugins/mahi-forge", "skills", "mcp.mahi.json"]\n'
    printf '}\n'
} > "$manifest"
say_ok "state $manifest"

say_step "live check"
bash "$kit/lib/verify.sh"
verify=$?

if [ "$ok" -ne 0 ]; then say_bad "install completed with errors"; exit 1; fi
if [ "$verify" -ne 0 ]; then say_warn "installed, but verify reported failures"; exit "$verify"; fi
say_ok "install complete"
exit 0
