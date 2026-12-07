#!/usr/bin/env bash
# lib/uninstall.sh
# Remove what install.sh placed, restore the backup it took, leave the rest alone.

. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/mahi-common.sh"

kit="$(kit_root)"
home_="$(opencode_home)"
manifest="$home_/.mahi-forge/installed.json"

backup=""
if [ -f "$manifest" ]; then
    backup="$(json_get "$manifest" backup)"
    say_step "backup ${backup:-<none>}"
else
    say_warn "no install record; removing the known paths only"
fi

paths="persona chain commands agents plugins/mahi-forge skills"

for p in $paths; do
    remove_tree "$home_/$p"
done
remove_tree "$home_/mcp.mahi.json"

# Prune parent dirs left empty (plugins when mahi-forge was the only entry).
for p in $paths; do
    parent="$(dirname "$home_/$p")"
    while [ -n "$parent" ] && [ "${#parent}" -gt "${#home_}" ] && [ -d "$parent" ]; do
        if [ -z "$(ls -A "$parent" 2>/dev/null)" ]; then
            rmdir "$parent" 2>/dev/null && { say_ok "pruned $parent"; parent="$(dirname "$parent")"; }
        else
            break
        fi
    done
done

# Restore anything the backup holds.
if [ -n "$backup" ] && [ -d "$backup" ]; then
    say_step "restoring backup"
    for entry in "$backup"/*; do
        [ -e "$entry" ] || continue
        name="$(basename "$entry")"
        dest="$home_/$name"
        if [ -e "$dest" ] || [ -L "$dest" ]; then rm -rf "$dest"; fi
        mv "$entry" "$dest"
        say_ok "restored $name"
    done
    rm -rf "$backup"
fi

# Drop the empty state dir last.
state="$home_/.mahi-forge"
if [ -d "$state" ]; then
    rm -rf "$state"
    say_ok "removed $state"
fi

say_ok "uninstall complete"
exit 0
