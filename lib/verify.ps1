# lib/verify.ps1
# End-to-end check. Real tests, real exit code. Non-zero on any failure.

. "$PSScriptRoot\mahi-common.ps1"

$kit = Get-KitRoot
$home_ = Get-OpenCodeHome
$fails = 0

function Fail-One($msg) { Write-Bad $msg; $script:fails++ }

Write-Step ("kit    " + $kit)
Write-Step ("target " + $home_)

# 1 - persona
Write-Step "persona"
$personaDirs = @(@((Join-Path $home_ "persona"), (Join-Path $kit "forge\persona")) | Where-Object { Test-Path -LiteralPath $_ })
if ($personaDirs.Count -eq 0) { Fail-One "no persona directory found" }
foreach ($d in $personaDirs) {
    if (-not (Test-File (Join-Path $d "AGENTS.md") "AGENTS.md in $d")) { $fails++ }
}
$primary = $personaDirs[0]
if ($primary) {
    if (-not (Test-File (Join-Path $primary "CORE.txt") "CORE.txt")) { $fails++ }
    if (-not (Test-File (Join-Path $primary "ACTIVATION.txt") "ACTIVATION.txt")) { $fails++ }
    $act = Join-Path $primary "ACTIVATION.txt"
    if (Test-Path -LiteralPath $act) {
        $body = Get-Content -LiteralPath $act -Raw
        if ($body -match "MrMaHi is Here") { Write-Ok "activation banner carries MrMaHi" }
        else { Fail-One "ACTIVATION.txt does not carry the MrMaHi banner" }
    }
}

# 1b - skills
Write-Step "skills"
$installedSkills = Join-Path $home_ "skills"
$kitSkills = Join-Path $kit "forge\skills"
$skillRoot = if (Test-Path -LiteralPath $installedSkills) { $installedSkills } elseif (Test-Path -LiteralPath $kitSkills) { $kitSkills } else { $null }
if (-not $skillRoot) {
    Fail-One "no skill corpus found"
} else {
    # Both shapes in one walk: a dir carrying SKILL.md is a skill, otherwise it is a
    # lane and its children are the skills. Flat installed roots and lane trees agree.
    $skillDirs = @(
        Get-ChildItem -LiteralPath $skillRoot -Directory -ErrorAction SilentlyContinue | ForEach-Object {
            if (Test-Path -LiteralPath (Join-Path $_.FullName "SKILL.md")) { $_ }
            else { Get-ChildItem -LiteralPath $_.FullName -Directory -ErrorAction SilentlyContinue }
        } | Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $_.FullName "SKILL.md")) }
    )
    $router = @($skillDirs | Where-Object { $_.Name -eq "mahi-skill-router" })
    # Floor, not an exact count: the full corpus is 1418 installed, a -Lean build ships the
    # same kit with the payload-quoting skills pruned. An exact number here would make the
    # lean archive fail its own verification for doing what it was built to do.
    $skillMin = 1200
    if ($env:MAHI_SKILL_MIN -and ($env:MAHI_SKILL_MIN -match '^\d+$')) { $skillMin = [int]$env:MAHI_SKILL_MIN }
    if ($skillDirs.Count -ge $skillMin) { Write-Ok ("$($skillDirs.Count) skills in " + $skillRoot) }
    else { Fail-One ("only $($skillDirs.Count) skills found in " + $skillRoot + "; expected $skillMin+") }
    if ($router.Count -gt 0) { Write-Ok "mahi-skill-router present" } else { Fail-One "mahi-skill-router missing from the corpus" }
}

# 2 - chain
Write-Step "chain"
$chainDir = Join-Path $home_ "chain"
if (-not (Test-Path -LiteralPath $chainDir)) { $chainDir = Join-Path $kit "forge\chain" }
$man = Join-Path $chainDir "CHAIN.manifest.json"
if (Test-Path -LiteralPath $man) {
    try {
        $j = Get-Content -LiteralPath $man -Raw | ConvertFrom-Json
        $total = 0
        foreach ($f in $j.files) {
            $p = Join-Path $chainDir $f
            if (Test-Path -LiteralPath $p) { $total += (Get-Item -LiteralPath $p).Length }
            else { Fail-One ("chain file missing: " + $f) }
        }
        Write-Ok ("chain v$($j.version), $($j.files.Count) files, $total bytes")
    } catch {
        Fail-One ("manifest does not parse: " + $_.Exception.Message)
    }
} else {
    Fail-One ("no CHAIN.manifest.json in " + $chainDir)
}

# 3 - plugin transpile and behavior
Write-Step "forge tests"
$node = Get-Command node -ErrorAction SilentlyContinue
if ($node) {
    Push-Location $kit
    & $node.Source (Join-Path $kit "tests\run_forge_tests.cjs")
    $code = $LASTEXITCODE
    Pop-Location
    if ($code -ne 0) { Fail-One "forge tests reported failures" }
} else {
    Write-Warn2 "node not on PATH - forge tests skipped"
}

# 4 - mcp doctor
Write-Step "mcp doctor"
$py = Get-Command python -ErrorAction SilentlyContinue
if ($py) {
    & $py.Source (Join-Path $kit "tools\mcp_doctor.py")
    if ($LASTEXITCODE -ne 0) { Fail-One "mcp doctor reported a dead server" }
} else {
    Write-Warn2 "python not on PATH - mcp doctor skipped"
}

# 5 - surface
Write-Step "surface"
foreach ($rel in @("commands\active.md", "commands\chain.md", "commands\mcp.md", "commands\verify.md", "agents\mahi-bench.md")) {
    $candidates = @((Join-Path $home_ $rel), (Join-Path (Join-Path $kit "forge") $rel))
    $hit = $candidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if ($hit) { Write-Ok $rel } else { Fail-One ("surface file missing: " + $rel) }
}

Write-Host ""
if ($fails -eq 0) { Write-Host "verify: PASS" -ForegroundColor Green; exit 0 }
Write-Host ("verify: FAIL (" + $fails + ")") -ForegroundColor Red
exit 1
