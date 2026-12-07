# lib/bootstrap.ps1
# Rebuild the runtime the zip does not carry: the shared python venv, each node
# server's node_modules, and each server's compiled entrypoint.
#
# Thin wrapper over tools/mcp_pack.py prepare, which owns the single shared venv at
# mcp/.venv, the npm install, and the direct tsc invocation. Kept as a separate entry
# point so install.ps1 and a manual re-run use one path. Idempotent; safe to re-run.
# Never touches the installed trees in the OpenCode home.

. "$PSScriptRoot\mahi-common.ps1"

$kit    = Get-KitRoot
$packer = Join-Path $kit "tools\mcp_pack.py"
$doctor = Join-Path $kit "tools\mcp_doctor.py"

if (-not (Test-Path -LiteralPath $packer)) {
    Write-Bad ("packer missing: " + $packer)
    exit 1
}

$py = Get-Command python -ErrorAction SilentlyContinue
if (-not $py) { $py = Get-Command python3 -ErrorAction SilentlyContinue }
if (-not $py) {
    Write-Bad "python off PATH; cannot restore the mcp runtimes"
    Write-Warn2 ("re-run once python is available: python """ + $packer + """ prepare")
    exit 1
}

Write-Step "prepare (venv + node_modules + tsc)"
$rc = Invoke-Quiet $py.Source @($packer, "prepare", "--server", "all")
if ($rc -ne 0) {
    Write-Bad ("prepare failed (rc=" + $rc + ")")
} else {
    Write-Ok "prepare complete"
}

Write-Step "doctor"
if (Test-Path -LiteralPath $doctor) {
    $doctorRc = Invoke-Quiet $py.Source @($doctor)
    if ($doctorRc -ne 0) { Write-Warn2 "doctor reports a blocked server; see the lines above" }
} else {
    Write-Warn2 "tools\mcp_doctor.py missing"
}

if ($rc -ne 0) { exit $rc }
Write-Ok "bootstrap complete"
exit 0
