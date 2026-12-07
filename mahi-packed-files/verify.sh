#!/usr/bin/env bash
# mahi-packed-files/verify.sh
# Posix entry point. Run me with: bash mahi-packed-files/verify.sh
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
kit="$(cd "$here/.." && pwd)"
bash "$kit/lib/verify.sh" "$@"
rc=$?
exit "$rc"
