#!/usr/bin/env bash
# mahi-packed-files/uninstall.sh
# Posix entry point. Run me with: bash mahi-packed-files/uninstall.sh
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
kit="$(cd "$here/.." && pwd)"
bash "$kit/lib/uninstall.sh" "$@"
rc=$?
printf '\n'
if [ "$rc" -eq 0 ]; then printf 'uninstall: OK\n'; else printf 'uninstall: FAILED %s\n' "$rc"; fi
exit "$rc"
