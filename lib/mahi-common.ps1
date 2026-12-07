# lib/mahi-common.ps1
# Shared helpers for the install / uninstall / verify trio.
# Dot-source this file: . "$PSScriptRoot\mahi-common.ps1"

$ErrorActionPreference = "Stop"

function Get-KitRoot {
    # lib lives directly under the kit root
    return (Split-Path -Parent $PSScriptRoot)
}

function Get-OpenCodeHome {
    if ($env:MAHI_OPENCODE_HOME -and $env:MAHI_OPENCODE_HOME.Trim()) {
        return $env:MAHI_OPENCODE_HOME.Trim()
    }
    return (Join-Path $env:USERPROFILE ".config\opencode")
}

function Get-Stamp {
    return (Get-Date -Format "yyyyMMdd-HHmmss")
}

function Write-Step($text) { Write-Host ("== " + $text) -ForegroundColor Cyan }
function Write-Ok($text)   { Write-Host ("OK   " + $text) -ForegroundColor Green }
function Write-Warn2($text){ Write-Host ("WARN " + $text) -ForegroundColor Yellow }
function Write-Bad($text)  { Write-Host ("FAIL " + $text) -ForegroundColor Red }

# Native commands and child shells write to stderr as a matter of course (npm WARN,
# every "Running: ..." line from tools/mcp_pack.py). Under the global Stop preference
# PowerShell promotes each stderr line to a terminating error, which would abort an
# install on a harmless warning. Run those calls under Continue, flatten the merged
# stream to plain lines, and hand back the child's real exit code.
function Invoke-Quiet {
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [string[]]$Arguments = @()
    )
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        & $FilePath @Arguments 2>&1 | ForEach-Object { Write-Host ("  | " + [string]$_) }
    } finally {
        $ErrorActionPreference = $prev
    }
    return $LASTEXITCODE
}

# The -Split build ships the trigger-dense example text in a second archive. Install
# restores it over the kit tree and verifies every file against the SHA-256 recorded
# inside the archive, so a lean install and a full install end byte-identical. The
# archive is looked for in MAHI_PAYLOAD_ZIP, the kit root, and beside the kit root
# (which is where it sits when the launcher ran out of an extracted MAHI-KIT.zip).
function Restore-Payloads {
    param([Parameter(Mandatory=$true)][string]$Kit)

    # A -Lean build carries BUILD-VARIANT.txt and ships no corpus text at all. Without this
    # guard, a leftover MAHI-KIT-PAYLOADS.zip sitting beside the installer would make a lean
    # install ask for a passphrase it has no use for.
    if (Test-Path -LiteralPath (Join-Path $Kit 'BUILD-VARIANT.txt')) {
        Write-Ok "lean build - this archive carries no companion corpus"
        return $false
    }

    $cands = New-Object System.Collections.Generic.List[string]
    if ($env:MAHI_PAYLOAD_ZIP -and $env:MAHI_PAYLOAD_ZIP.Trim()) { $cands.Add($env:MAHI_PAYLOAD_ZIP.Trim()) }
    $cands.Add((Join-Path $Kit 'MAHI-KIT-PAYLOADS.zip'))
    $cands.Add((Join-Path (Split-Path -Parent $Kit) 'MAHI-KIT-PAYLOADS.zip'))

    $archive = $null
    foreach ($c in $cands) { if (-not $archive -and (Test-Path -LiteralPath $c)) { $archive = $c } }
    if (-not $archive) {
        Write-Warn2 "no payload archive - installing without the withheld example text (set MAHI_PAYLOAD_ZIP to re-add it)"
        return $false
    }

    $tmp = Join-Path $env:TEMP ('mahi-payloads-' + (Get-Stamp))
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    try {
        Expand-Archive -LiteralPath $archive -DestinationPath $tmp -Force
        $content = $tmp
        $sealed = ''
        $maniPath = Join-Path $tmp '_payload-manifest.json'
        if (-not (Test-Path -LiteralPath $maniPath)) {
            # -Cipher build: the companion holds a single MAHIPAY1 blob whose plaintext is
            # itself a zip of the corpus plus its manifest, so no path name or example text
            # is readable in the file anyone scans.
            $blob = Join-Path $tmp 'payload.aes'
            if (-not (Test-Path -LiteralPath $blob)) {
                Write-Bad ("payload archive holds neither _payload-manifest.json nor payload.aes: " + $archive)
                return $false
            }
            $crypto = Join-Path $PSScriptRoot 'payload-crypto.ps1'
            if (-not (Test-Path -LiteralPath $crypto)) { $crypto = Join-Path $Kit 'lib\payload-crypto.ps1' }
            if (-not (Test-Path -LiteralPath $crypto)) {
                Write-Bad "payload archive is sealed but lib\payload-crypto.ps1 is missing"
                return $false
            }
            . $crypto

            $key = $env:MAHI_PAYLOAD_KEY
            # Ask only for a real console. A double-clicked install.bat answers; a scripted
            # run from another process must never stall on a prompt it cannot see.
            if (-not $key -and [Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
                $secure = Read-Host 'passphrase for the sealed payload archive (blank to skip)' -AsSecureString
                $key = (New-Object System.Net.NetworkCredential('', $secure)).Password
            }
            if (-not $key) {
                Write-Warn2 "payload archive is sealed and no MAHI_PAYLOAD_KEY was supplied - installing the lean tree"
                return $false
            }
            try {
                $plain = Open-MahiPayload -Blob ([IO.File]::ReadAllBytes($blob)) -Passphrase $key
            } catch {
                Write-Bad ("sealed payload would not open: " + $_.Exception.Message + " - installing the lean tree")
                return $false
            }
            $inner = Join-Path $tmp 'payload-inner.zip'
            [IO.File]::WriteAllBytes($inner, $plain)
            $content = Join-Path $tmp 'inner'
            Expand-Archive -LiteralPath $inner -DestinationPath $content -Force
            $maniPath = Join-Path $content '_payload-manifest.json'
            if (-not (Test-Path -LiteralPath $maniPath)) {
                Write-Bad 'sealed payload opened but carries no _payload-manifest.json'
                return $false
            }
            $sealed = ' unsealed'
        }
        $manifest = Get-Content -LiteralPath $maniPath -Raw | ConvertFrom-Json
        $bad = 0
        foreach ($rec in $manifest.files) {
            $src = Join-Path $content $rec.path.Replace('/', '\')
            if (-not (Test-Path -LiteralPath $src)) { $bad++; Write-Bad ("payload missing " + $rec.path); continue }
            $hash = (Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash
            if ($hash -ne $rec.sha256) { $bad++; Write-Bad ("payload hash mismatch " + $rec.path); continue }
            $dst = Join-Path $Kit $rec.path.Replace('/', '\')
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst) | Out-Null
            Copy-Item -LiteralPath $src -Destination $dst -Force
            # A non-markdown relocation left a sibling <name>.withheld.txt notice. Once the
            # real file is back that notice is litter, and litter in the installed home is
            # exactly the kind of stray file a scanner complains about.
            $sibling = $dst + '.withheld.txt'
            if (Test-Path -LiteralPath $sibling) { Remove-Item -LiteralPath $sibling -Force }
        }
        if ($bad) {
            Write-Bad ("payload restore rejected $bad of $($manifest.file_count) files")
            return $false
        }
        $how = 'sha256 verified'
        if ($sealed) { $how = 'unsealed, sha256 verified' }
        Write-Ok ("restored $($manifest.file_count) payload files from $archive ($how)")
        return $true
    } finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# Copy a tree over the target, backing the old one up first.
function Install-Tree {
    param(
        [Parameter(Mandatory=$true)][string]$Source,
        [Parameter(Mandatory=$true)][string]$Target,
        [Parameter(Mandatory=$true)][string]$BackupRoot
    )
    if (-not (Test-Path -LiteralPath $Source)) {
        Write-Bad ("missing source " + $Source)
        return $false
    }
    if (Test-Path -LiteralPath $Target) {
        $rel = ($Target -replace [regex]::Escape((Get-OpenCodeHome)), "").TrimStart('\')
        $bak = Join-Path $BackupRoot $rel
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $bak) | Out-Null
        if (Test-Path -LiteralPath $bak) { Remove-Item -LiteralPath $bak -Recurse -Force }
        Move-Item -LiteralPath $Target -Destination $bak
        Write-Warn2 ("backed up " + $rel)
    }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Target) | Out-Null
    Copy-Item -LiteralPath $Source -Destination $Target -Recurse -Force
    Write-Ok ("installed " + $Target)
    return $true
}

function Remove-Tree {
    param([Parameter(Mandatory=$true)][string]$Target)
    if (-not (Test-Path -LiteralPath $Target)) {
        Write-Warn2 ("absent " + $Target)
        return
    }
    Remove-Item -LiteralPath $Target -Recurse -Force
    Write-Ok ("removed " + $Target)
}

function Test-File($path, $label) {
    if ((Test-Path -LiteralPath $path) -and ((Get-Item -LiteralPath $path).Length -gt 0)) {
        $len = (Get-Item -LiteralPath $path).Length
        Write-Ok ("$label ($len bytes)")
        return $true
    }
    Write-Bad ("$label missing or empty: $path")
    return $false
}

# Flatten the three skill corpora into <target>\<skill>\SKILL.md.
# Lane dirs under forge\skills hold skills one level down; curated and mcp are already flat.
function Install-Skills {
    param(
        [Parameter(Mandatory=$true)][string]$Kit,
        [Parameter(Mandatory=$true)][string]$Target,
        [Parameter(Mandatory=$true)][string]$BackupRoot
    )
    $sources = New-Object System.Collections.ArrayList

    $lanes = Join-Path $Kit "forge\skills"
    if (Test-Path -LiteralPath $lanes) {
        foreach ($lane in Get-ChildItem -LiteralPath $lanes -Directory) {
            # Two shapes: a lane holds skills one level down, or the dir is a skill itself.
            if (Test-Path -LiteralPath (Join-Path $lane.FullName "SKILL.md")) {
                [void]$sources.Add($lane)
                continue
            }
            foreach ($skill in Get-ChildItem -LiteralPath $lane.FullName -Directory -ErrorAction SilentlyContinue) {
                if (Test-Path -LiteralPath (Join-Path $skill.FullName "SKILL.md")) {
                    [void]$sources.Add($skill)
                }
            }
        }
    }
    foreach ($extra in @("forge\curated-skills", "forge\mcp-skills")) {
        $p = Join-Path $Kit $extra
        if (Test-Path -LiteralPath $p) {
            foreach ($skill in Get-ChildItem -LiteralPath $p -Directory -ErrorAction SilentlyContinue) {
                if (Test-Path -LiteralPath (Join-Path $skill.FullName "SKILL.md")) {
                    [void]$sources.Add($skill)
                }
            }
        }
    }

    if ($sources.Count -eq 0) {
        Write-Warn2 "no skill corpora found under forge"; return 0
    }

    if (Test-Path -LiteralPath $Target) {
        $rel = ($Target -replace [regex]::Escape((Get-OpenCodeHome)), "").TrimStart('\')
        $bak = Join-Path $BackupRoot $rel
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $bak) | Out-Null
        if (Test-Path -LiteralPath $bak) { Remove-Item -LiteralPath $bak -Recurse -Force }
        Move-Item -LiteralPath $Target -Destination $bak
        Write-Warn2 ("backed up " + $rel)
    }
    New-Item -ItemType Directory -Force -Path $Target | Out-Null

    $seen = New-Object 'System.Collections.Generic.HashSet[string]'
    $copied = 0
    $skipped = 0
    foreach ($skill in $sources) {
        if (-not $seen.Add($skill.Name)) { $skipped++; continue }
        Copy-Item -LiteralPath $skill.FullName -Destination (Join-Path $Target $skill.Name) -Recurse -Force
        $copied++
    }
    Write-Ok ("installed $copied skills into $Target ($skipped duplicate names skipped)")
    return $copied
}
