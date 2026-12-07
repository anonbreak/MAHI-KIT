#!/usr/bin/env bash
# lib/bootstrap.sh
# Rebuild the runtime the zip does not carry: the shared python venv, each node
# server's node_modules, and each server's compiled entrypoint.
#
# Thin wrapper over tools/mcp_pack.py prepare, which owns the single shared venv at
# mcp/.venv, the npm install, and the direct tsc invocation. POSIX twin of
# lib/bootstrap.ps1. Idempotent; safe to re-run. Never touches the installed trees.

. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/mahi-common.sh"

kit="$(kit_root)"
packer="$kit/tools/mcp_pack.py"
doctor="$kit/tools/mcp_doctor.py"

if [ ! -f "$packer" ]; then
    say_bad "packer missing: $packer"
    exit 1
fi

pyname="$(find_python)" || pyname=""
if [ -z "$pyname" ]; then
    say_bad "python off PATH; cannot restore the mcp runtimes"
    say_warn "re-run once python is available: python $packer prepare"
    exit 1
fi

say_step "prepare (venv + node_modules + tsc)"
run_python "$pyname" "$packer" prepare --server all
rc=$?
if [ $rc -ne 0 ]; then
    say_bad "prepare failed (rc=$rc)"
else
    say_ok "prepare complete"
fi

say_step "doctor"
doctrc=0
if [ -f "$doctor" ]; then
    run_python "$pyname" "$doctor"
    doctrc=$?
    [ "$doctrc" -eq 0 ] || say_warn "doctor reports a dead server; see the lines above"
else
    say_warn "tools/mcp_doctor.py missing"
fi

if [ "$rc" -ne 0 ]; then exit "$rc"; fi
if [ "$doctrc" -ne 0 ]; then exit "$doctrc"; fi
say_ok "bootstrap complete"
exit 0
