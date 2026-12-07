# lib/install.ps1
# Install the bench into the OpenCode home. Idempotent, backs up what it replaces.

. "$PSScriptRoot\mahi-common.ps1"

$kit  = Get-KitRoot
$home_ = Get-OpenCodeHome
$stamp = Get-Stamp
$bak  = Join-Path $home_ (".mahi-backup\" + $stamp)

Write-Step ("kit    " + $kit)
Write-Step ("target " + $home_)
New-Item -ItemType Directory -Force -Path $home_ | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $home_ ".mahi-forge") | Out-Null

# Carry forward any earlier backup stamps so uninstall can clear the whole tree,
# not just the newest one. Re-installing over a kit that was never uninstalled
# used to leave the old stamp behind as permanent litter.
$prior = Join-Path $home_ ".mahi-forge\installed.json"
$chain = New-Object System.Collections.Generic.List[string]
if (Test-Path -LiteralPath $prior) {
    try {
        $old = Get-Content -LiteralPath $prior -Raw | ConvertFrom-Json
        foreach ($b in @($old.backups)) { if ($b -and ($chain -notcontains $b)) { $chain.Add($b) } }
        if ($old.backup -and ($chain -notcontains $old.backup)) { $chain.Add($old.backup) }
    } catch { Write-Warn2 "previous install record unreadable; starting a fresh chain" }
}

# A -Split build ships its example text beside the installer. Restore and hash-verify
# it before any tree is copied, so the installed home matches the single-archive build
# byte for byte.
Write-Step "payload restore"
try { $null = Restore-Payloads -Kit $kit }
catch { Write-Warn2 ("payload restore raised " + $_.Exception.Message + " - continuing with the lean tree") }

$ok = $true

$ok = (Install-Tree -Source (Join-Path $kit "forge\persona") -Target (Join-Path $home_ "persona") -BackupRoot $bak) -and $ok
$ok = (Install-Tree -Source (Join-Path $kit "forge\chain")   -Target (Join-Path $home_ "chain")   -BackupRoot $bak) -and $ok
$ok = (Install-Tree -Source (Join-Path $kit "forge\commands")-Target (Join-Path $home_ "commands")-BackupRoot $bak) -and $ok
$ok = (Install-Tree -Source (Join-Path $kit "forge\agents")  -Target (Join-Path $home_ "agents")  -BackupRoot $bak) -and $ok
$ok = (Install-Tree -Source (Join-Path $kit "forge\plugins\mahi-forge") -Target (Join-Path $home_ "plugins\mahi-forge") -BackupRoot $bak) -and $ok

# Skill corpora: 1400+ skills from the three trees, flattened to one dir per skill.
$skillCount = Install-Skills -Kit $kit -Target (Join-Path $home_ "skills") -BackupRoot $bak
if ($skillCount -lt 1) { $ok = $false }

# Runtimes first: if python or node is missing, install it now so the bootstrap
# below has what it needs. Warn-never-fail - a still-missing runtime just skips steps.
Write-Step "runtime ensure (python + node)"
$ensure = Join-Path $kit "lib\ensure-runtimes.ps1"
if (Test-Path -LiteralPath $ensure) {
    Invoke-Quiet "powershell" @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $ensure) | Out-Null
    # ensure-runtimes may have installed python/node and written the machine PATH.
    # The child cannot patch our process, so re-read both PATH hives here; every
    # later step (bootstrap child, fragment, verify child) inherits the merge.
    $mp = [Environment]::GetEnvironmentVariable("Path", "Machine")
    $up = [Environment]::GetEnvironmentVariable("Path", "User")
    if ($mp -or $up) { $env:Path = (@($mp, $up) | Where-Object { $_ }) -join ';' }
} else {
    Write-Warn2 "lib\ensure-runtimes.ps1 missing - skipping runtime check"
}

# Runtime the zip does not carry: the shared venv, node_modules, compiled entries.
# Idempotent - a tree that is already built costs one npm ci re-run, no more.
Write-Step "bootstrap (python venv + node_modules + tsc)"
$bootstrap = Join-Path $kit "lib\bootstrap.ps1"
if (Test-Path -LiteralPath $bootstrap) {
    $bootRc = Invoke-Quiet "powershell" @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $bootstrap)
    if ($bootRc -ne 0) { Write-Warn2 "bootstrap reported failures (rc=$bootRc) - mcp servers may stay blocked; re-run lib\bootstrap.ps1 once npm/python are reachable" }
} else {
    Write-Warn2 "lib\bootstrap.ps1 missing - skipping dependency restore"
}

# MCP config fragment. Never merged into opencode.json by force - written beside it.
Write-Step "mcp config fragment"
$frag = Join-Path $home_ "mcp.mahi.json"
$py = Find-Runtime 'python'
if ($py) {
    Invoke-Quiet $py.Source @((Join-Path $kit "tools\mcp_doctor.py"), "--emit-config", "--out", $frag) | Out-Null
    if (Test-Path -LiteralPath $frag) {
        Write-Ok ("wrote " + $frag)
    } else {
        Write-Warn2 "config fragment not written; run tools/mcp_doctor.py --emit-config manually"
    }
} else {
    Write-Warn2 "python not on PATH - skipping the mcp config fragment"
}

# Stamp the state dir so uninstall knows what this kit installed.
$manifest = Join-Path $home_ ".mahi-forge\installed.json"
$record = [ordered]@{
    kit       = $kit
    stamp     = $stamp
    backup    = $bak
    backups   = @($chain) + $bak
    generated = (Get-Date).ToString("o")
    paths     = @("persona", "chain", "commands", "agents", "plugins\mahi-forge", "skills", "mcp.mahi.json")
}
$record | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $manifest -Encoding UTF8
Write-Ok ("state " + $manifest)

Write-Step "live check"
$verify = Invoke-Quiet "powershell" @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", (Join-Path $kit "lib\verify.ps1"))

if (-not $ok) { Write-Bad "install completed with errors"; exit 1 }
if ($verify -ne 0) { Write-Warn2 "installed, but verify reported failures"; exit $verify }
Write-Ok "install complete"
exit 0
