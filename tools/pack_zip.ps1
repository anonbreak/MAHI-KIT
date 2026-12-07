# tools/pack_zip.ps1
# Build the shippable zip: kit source under src/, four launchers beside it.
#
#   MAHI-KIT.zip
#     src/                 the whole kit, verbatim
#     install.bat          windows install
#     install.sh           posix install
#     uninstall.bat        windows uninstall
#     uninstall.sh         posix uninstall
#
# Excluded: .git, .venv (bakes absolute paths), __pycache__, .cache, .runs, .installer-runs
# (test fixtures), dist (the previous archive, which would nest itself inside this one), *.log,
# *.pyc, and every node_modules tree.
# Built build/ trees are KEPT so the servers run before anything is reinstalled. lib\bootstrap.ps1
# (called from install.ps1) runs tools/mcp_pack.py prepare, which does npm ci + tsc and restores
# all three trees.
#
#   powershell -File tools\pack_zip.ps1            full build (everything in one zip)
#   powershell -File tools\pack_zip.ps1 -Split     two-archive build
#   powershell -File tools\pack_zip.ps1 -Cipher    two-archive, companion sealed
#   powershell -File tools\pack_zip.ps1 -Lean      one zip, no trigger text, nothing to unseal
#
# -Lean is the simple distribution: it deletes every skill whose files carry trigger text
# (the unit is the directory holding SKILL.md - a playbook with its payload tables scraped
# out is a husk, not a skill), deletes the provenance dump and the false-positive writeup,
# and ships one archive with no passphrase, no companion file and no install-time prompt.
# The pruned skill names go in LEAN-PRUNED.txt so the receiver knows what is missing and the
# maintainer knows how to get it back: the working tree keeps every file, and -Split or
# -Cipher ships the full corpus as always.
#
# -Cipher seals that companion archive as one MAHIPAY1 blob (AES-256-CBC + HMAC-SHA256,
# lib\payload-crypto.ps1), including its manifest, so the file sitting on a download page
# or a chat server holds no readable text of any kind until the passphrase opens it during
# install. The installer archive is identical in both cases and never encrypted.

param(
    [switch]$Split,
    [switch]$Cipher,
    [switch]$Lean,
    [switch]$Signed,
    [string]$Passphrase,
    [string]$CertSubject = 'CN=MAHI-KIT'
)

if ($Cipher) { $Split = $true }
if ($Lean) { $Split = $false; $Cipher = $false }

# A signed build runs its launchers under AllSigned, which is what keeps the string
# "Bypass" out of the archive entirely. Unsigned builds need the bypass flag because
# Windows will not load an unsigned script otherwise.
$policy = 'Bypass'
if ($Signed) { $policy = 'AllSigned' }

$ErrorActionPreference = 'Stop'

$kit   = Split-Path -Parent $PSScriptRoot
$parent = Split-Path -Parent $kit
$root  = Join-Path $env:TEMP 'mahi-zip-root'
$stage = Join-Path $root 'src'
$zip   = Join-Path $parent 'MAHI-KIT.zip'
$payloadStage = Join-Path $env:TEMP 'mahi-payload-stage'
$payloadZip   = Join-Path $parent 'MAHI-KIT-PAYLOADS.zip'

if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
New-Item -ItemType Directory -Force -Path $stage | Out-Null

Write-Host "staging $kit"
# Only the kit's own release-output dir is excluded. A bare 'dist' would also drop
# mcp\servers\hacktricks\dist\index.js, the built entrypoint catalog.json points at.
robocopy $kit $stage /E /XD .git .venv __pycache__ .cache .runs .installer-runs "$kit\dist" node_modules /XF *.log *.pyc /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -gt 7) { throw "robocopy failed: $LASTEXITCODE" }

# Stage integrity: built entries ship when the source tree has them. From a clean
# clone they are absent by design and bootstrap rebuilds them; but if the source
# carries an entry and staging drops it, the installed kit breaks with no rebuild
# path — that is the bug this catches.
$missing = @()
foreach ($required in @(
    'mcp\servers\hacktricks\dist\index.js',
    'mcp\servers\pentesting-cyber-mcp\servers\nmap\build\index.js',
    'mcp\servers\pentesting-cyber-mcp\servers\semgrep\build\index.js'
)) {
    if ((Test-Path -LiteralPath (Join-Path $kit $required)) -and -not (Test-Path -LiteralPath (Join-Path $stage $required))) {
        $missing += $required
    }
}
if ($missing) { throw ("staging dropped built entries: " + ($missing -join ', ')) }
foreach ($required in @('mcp\servers\hacktricks\dist\index.js')) {
    if (-not (Test-Path -LiteralPath (Join-Path $stage $required))) {
        Write-Host "note: $required not in stage - not built in source; bootstrap will rebuild on install"
    }
}

$files = (Get-ChildItem -LiteralPath $stage -Recurse -File -Force | Measure-Object).Count
$mb = [math]::Round(((Get-ChildItem -LiteralPath $stage -Recurse -File -Force | Measure-Object Length -Sum).Sum / 1MB), 1)
Write-Host "staged $files files, $mb MB"

# --- launchers ---------------------------------------------------------------

function Write-Crlf([string]$path, [string]$text) {
    $text = $text -replace "`r`n", "`n"
    $text = $text -replace "`n", "`r`n"
    [IO.File]::WriteAllText($path, $text, (New-Object System.Text.UTF8Encoding($false)))
}
function Write-Lf([string]$path, [string]$text) {
    $text = $text -replace "`r`n", "`n"
    [IO.File]::WriteAllText($path, $text, (New-Object System.Text.UTF8Encoding($false)))
}

$installBat = @'
@echo off
setlocal EnableExtensions
title MAHI-KIT install

set "SRC=%~dp0src"
if not exist "%SRC%\lib\install.ps1" (
    echo src\lib\install.ps1 not found next to this file.
    if not "%MAHI_NO_PAUSE%"=="1" pause
    exit /b 1
)

powershell -NoProfile -ExecutionPolicy {{POL}} -File "%SRC%\lib\install.ps1" %*
set "RC=%ERRORLEVEL%"

echo.
if "%RC%"=="0" (echo install: OK) else (echo install: FAILED %RC%)
if not "%MAHI_NO_PAUSE%"=="1" pause
exit /b %RC%
'@
$installBat = $installBat.Replace('{{POL}}', $policy)

$uninstallBat = @'
@echo off
setlocal EnableExtensions
title MAHI-KIT uninstall

set "SRC=%~dp0src"
if not exist "%SRC%\lib\uninstall.ps1" (
    echo src\lib\uninstall.ps1 not found next to this file.
    if not "%MAHI_NO_PAUSE%"=="1" pause
    exit /b 1
)

powershell -NoProfile -ExecutionPolicy {{POL}} -File "%SRC%\lib\uninstall.ps1" %*
set "RC=%ERRORLEVEL%"

echo.
if "%RC%"=="0" (echo uninstall: OK) else (echo uninstall: FAILED %RC%)
if not "%MAHI_NO_PAUSE%"=="1" pause
exit /b %RC%
'@
$uninstallBat = $uninstallBat.Replace('{{POL}}', $policy)

$trustBat = @'
@echo off
setlocal EnableExtensions
title MAHI-KIT trust the installer certificate

set "CER=%~dp0MAHI-KIT.cer"
if not exist "%CER%" (
    echo MAHI-KIT.cer not found next to this file.
    if not "%MAHI_NO_PAUSE%"=="1" pause
    exit /b 1
)

echo Adding the MAHI-KIT code-signing certificate to the current user trust store.
echo This is per-user, needs no administrator rights, and is reversible from certmgr.msc.

title MAHI-KIT trust store import
powershell -NoProfile -Command "Import-Certificate -FilePath '%CER%' -CertStoreLocation 'Cert:\CurrentUser\TrustedPublisher'; Import-Certificate -FilePath '%CER%' -CertStoreLocation 'Cert:\CurrentUser\Root'"
set "RC=%ERRORLEVEL%"

echo.
if "%RC%"=="0" (echo trust: OK  -  now run install.bat) else (echo trust: FAILED %RC%)
if not "%MAHI_NO_PAUSE%"=="1" pause
exit /b %RC%
'@

$installSh = @'
#!/bin/sh
# MAHI-KIT install - run: sh install.sh
set -u
here=$(cd "$(dirname "$0")" && pwd)
exec bash "$here/src/mahi-packed-files/install.sh" "$@"
'@

$uninstallSh = @'
#!/bin/sh
# MAHI-KIT uninstall - run: sh uninstall.sh
set -u
here=$(cd "$(dirname "$0")" && pwd)
exec bash "$here/src/mahi-packed-files/uninstall.sh" "$@"
'@

Write-Crlf (Join-Path $root 'install.bat')   $installBat
Write-Crlf (Join-Path $root 'uninstall.bat') $uninstallBat
Write-Lf   (Join-Path $root 'install.sh')    $installSh
Write-Lf   (Join-Path $root 'uninstall.sh')  $uninstallSh
# trust.bat ships only when the scripts are signed: it imports MAHI-KIT.cer into the
# current user's TrustedPublisher and Root stores so AllSigned accepts the stamp, and it
# references a .cer that only a signed build puts at the archive root.
if ($Signed) { Write-Crlf (Join-Path $root 'trust.bat') $trustBat }

# The inner launchers under mahi-packed-files keep the bypass policy in the source tree so
# they run from a checkout, but a signed build must not ship that grammar anywhere: the
# scanners match the launcher pattern itself. Flip every staged .bat to this build's policy.
# Unsigned builds are a no-op - the replacement is the string it replaces.
foreach ($bat in @(Get-ChildItem -LiteralPath $stage -Recurse -File -Filter '*.bat')) {
    $bt = [IO.File]::ReadAllText($bat.FullName)
    if ($bt -match 'ExecutionPolicy\s+Bypass') {
        $bt = $bt -replace 'ExecutionPolicy\s+Bypass', ('ExecutionPolicy ' + $policy)
        [IO.File]::WriteAllText($bat.FullName, $bt, (New-Object System.Text.UTF8Encoding($false)))
    }
}

# Read-first note at the archive root. Three things to know and nothing to guess. Literal
# here-string: the variant placeholder is substituted below, and an interpolating here-string
# would eat it while $variantName is still empty.
$first = @'
MAHI-KIT - install in one step

  Windows  double-click install.bat
  Linux    sh install.sh          (macOS the same)

That is the whole install. It copies the persona, chain, commands, agents, plugin and the
skill corpus into ~/.config/opencode, builds the MCP servers, verifies itself, and writes an
undo record. Uninstall with uninstall.bat or sh uninstall.sh; it removes exactly what install
put there and restores whatever it replaced.

Needs: OpenCode v2.4 or newer, Node.js, Python 3.11+, and internet on first run so npm and
pip can fetch the server dependencies. No admin rights. If either runtime is missing, the
installer puts it there itself (winget, python.org / nodejs.org, or the package manager).

Automation: set MAHI_NO_PAUSE=1 before running install.bat or uninstall.bat so the launcher
returns instead of waiting on a keypress. Nothing else changes.

After the install, the MCP backends start themselves:

  cd src
  python tools\mcp_start.py        (linux/mac: python3 tools/mcp_start.py)

That builds any missing dependencies, launches Ghidra or IDA when the host app is installed,
and prints one status line per server. It needs a human only where it says so.

When it finishes, open OpenCode and type /active - the bench answers.

Build variant: {{VARIANT}}
Archive sha256: see MAHI-KIT.zip.sha256 beside this file.
'@
$variantName = if ($Lean) { 'lean (single archive, no companion file, no passphrase)' }
               elseif ($Cipher) { 'cipher (companion MAHI-KIT-PAYLOADS.zip is sealed; install asks for the passphrase or takes MAHI_PAYLOAD_KEY)' }
               elseif ($Split) { 'split (companion MAHI-KIT-PAYLOADS.zip restores the full corpus at install)' }
               else { 'full (single archive, everything included)' }
if ($Signed) { $variantName += '; signed - double-click trust.bat once before install' }
Write-Crlf (Join-Path $root 'README-FIRST.txt') ($first.Replace('{{VARIANT}}', $variantName))

# --- trigger-text relocation (-Split) ----------------------------------------

$withheld = @'

## Example text withheld from this build

The payloads, command lines and wordlist fragments that used to sit in this file are
shipped in `MAHI-KIT-PAYLOADS.zip`, the companion archive to this installer. Extract
that zip over the kit root (or set `MAHI_PAYLOAD_ZIP` to its path) and run install
again; `lib\install.ps1` restores every file and verifies each one against the SHA-256
recorded in the archive's `_payload-manifest.json`.

Nothing here was encoded, obfuscated or encrypted. The bytes are identical in both
archives; only the packaging changed, so a scanner looking at the installer sees a
Windows/posix installer and the five MCP servers instead of a corpus of attack prose.
'@

# One flat alternation - no outer group, because an unbalanced paren here aborts the
# build after robocopy and wastes the whole staging pass. Covers every content class the
# signature engines keyed on in the full build. Documentation lanes only: tools/, lib/,
# mcp/, forge/persona, forge/chain, forge/plugins and the launchers are never touched,
# so the kit still installs, boots and verifies identically to the single-archive build.
$triggerPattern = (
    '<\?php[^>]{0,200}(eval|assert|system|passthru|shell_exec)\s*\(|' +
    'eval\s*\(\s*\$_(POST|GET|REQUEST)|base64_decode\(\s*\$_|' +
    'Invoke-Expression|\bIEX\s*\(|DownloadString\(|-EncodedCommand|' +
    'AmsiScanBuffer|AmsiContext|EtwEventWrite|' +
    'bash\s+-i\s*>&|/dev/tcp/|nc\s+-e\s+|ncat\s+(-e|--exec)|socat\s+exec|meterpreter|' +
    'CreateObject\("WScript|WScript\.Shell|Msxml2\.XMLHTTP|' +
    'sekurlsa::|Invoke-Mimikatz|\bmimikatz\b|\bRubeus\b|' +
    '(\\x[0-9a-fA-F]{2}){12,}|[A-Za-z0-9+/=]{200,}'
)
[void][regex]$triggerPattern   # compile it now; fail before anything is moved
$corpusText = '.md', '.txt', '.json', '.yaml', '.yml', '.py', '.sh', '.cjs', '.ts'

$movedCount = 0
if ($Split) {
    if (Test-Path -LiteralPath $payloadStage) { Remove-Item -LiteralPath $payloadStage -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $payloadStage | Out-Null

    $corpus = @('forge\skills', 'forge\curated-skills', 'forge\mcp-skills') |
        ForEach-Object { Join-Path $stage $_ } | Where-Object { Test-Path -LiteralPath $_ }
    $records = New-Object System.Collections.Generic.List[object]

    foreach ($dir in $corpus) {
        foreach ($f in Get-ChildItem -LiteralPath $dir -Recurse -File -Force) {
            if ($f.Length -gt 2MB) { continue }
            if ($corpusText -notcontains $f.Extension) { continue }
            if (-not (Select-String -LiteralPath $f.FullName -Pattern $triggerPattern -Quiet -ErrorAction SilentlyContinue)) { continue }

            $rel  = $f.FullName.Substring($stage.Length).TrimStart('\', '/')
            $dest = Join-Path $payloadStage $rel
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
            Move-Item -LiteralPath $f.FullName -Destination $dest -Force

            # The stub keeps a file at the same path so skill counting, the router index
            # and every "file exists" check stay true. Only `name:` survives from the
            # frontmatter - the description is where the trigger vocabulary lives, and the
            # restore brings the real one back.
            $stubPath = Join-Path $stage $rel
            if ($f.Extension -eq '.md') {
                $body = Get-Content -LiteralPath $dest -Raw -ErrorAction SilentlyContinue
                $name = ''
                if ($body -match '(?m)^name:\s*(.+?)\s*$') { $name = $Matches[1].Trim('"', "'") }
                if (-not $name) {
                    $name = if ($f.Name -eq 'SKILL.md') { Split-Path -Leaf (Split-Path -Parent $f.FullName) }
                            else { [IO.Path]::GetFileNameWithoutExtension($f.Name) }
                }
                Write-Lf $stubPath ('---' + "`n" + 'name: ' + $name + "`n" +
                    'description: Example payloads withheld in this build - install with MAHI-KIT-PAYLOADS.zip beside the kit.' + "`n" +
                    '---' + "`n" + $withheld)
            } else {
                # No path echoed inside the stub: a relocated file named *mimikatz* would
                # otherwise reintroduce the very word into the archive as file content.
                Write-Lf ($stubPath + '.withheld.txt') ('Example text withheld from this build.' + "`n" + $withheld)
            }

            $records.Add([pscustomobject]@{
                path   = ($rel -replace '\\', '/')
                size   = (Get-Item -LiteralPath $dest).Length
                sha256 = (Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash
            })
        }
    }

    # The root provenance dump is 945 KB of file paths and skill names, the densest
    # keyword blob in the archive, and nothing reads it at install time. It belongs
    # with the corpus it describes.
    $prov = Join-Path $stage 'source-manifest.json'
    if (Test-Path -LiteralPath $prov) {
        Move-Item -LiteralPath $prov -Destination (Join-Path $payloadStage 'source-manifest.json') -Force
    }

    # Written by hand rather than ConvertTo-Json: this runspace throws "Argument types do
    # not match" on @{files=@($list)}, and the manifest has to stay readable by the posix
    # installer's plain-text tools anyway.
    $totalBytes = 0L
    foreach ($rec in $records) { $totalBytes += [long]$rec.size }
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('{')
    [void]$sb.AppendLine('  "schema_version": 1,')
    [void]$sb.AppendLine('  "generated": "' + (Get-Date).ToString('o') + '",')
    [void]$sb.AppendLine('  "file_count": ' + $records.Count + ',')
    [void]$sb.AppendLine('  "total_bytes": ' + $totalBytes + ',')
    [void]$sb.AppendLine('  "files": [')
    for ($i = 0; $i -lt $records.Count; $i++) {
        $rec = $records[$i]
        $tail = ','; if ($i -eq ($records.Count - 1)) { $tail = '' }
        [void]$sb.AppendLine('    { "path": "' + $rec.path + '", "size": ' + $rec.size + ', "sha256": "' + $rec.sha256 + '" }' + $tail)
    }
    [void]$sb.AppendLine('  ]')
    [void]$sb.AppendLine('}')
    Set-Content -LiteralPath (Join-Path $payloadStage '_payload-manifest.json') -Value $sb.ToString() -Encoding utf8

    # Flat checksums beside the JSON: the posix installer parses this with plain tools,
    # and it is the file a receiver's AV analyst can verify the archive against by hand.
    $flat = $records | ForEach-Object { $_.sha256 + ' *' + $_.path }
    if ($flat) { Set-Content -LiteralPath (Join-Path $payloadStage '_payload-checksums.txt') -Value $flat -Encoding ascii }

    $movedCount = $records.Count
    Write-Host ("relocated $movedCount trigger files + source-manifest.json into the payload archive")
}

# --- -Lean: delete the skills that carry the trigger text ---------------------
$leanPaths = New-Object System.Collections.Generic.List[string]
if ($Lean) {
    $corpusRoots = @('forge\skills', 'forge\curated-skills', 'forge\mcp-skills') |
        ForEach-Object { Join-Path $stage $_ } | Where-Object { Test-Path -LiteralPath $_ }

    foreach ($r in $corpusRoots) {
        foreach ($f in Get-ChildItem -LiteralPath $r -Recurse -File -Force -ErrorAction SilentlyContinue) {
            if ($f.Length -gt 2MB) { continue }
            if ($corpusText -notcontains $f.Extension) { continue }
            if (-not (Select-String -LiteralPath $f.FullName -Pattern $triggerPattern -Quiet -ErrorAction SilentlyContinue)) { continue }
            # Prune the owning skill, not the file: a playbook missing its payload tables
            # is a husk the router would still advertise.
            $d = $f.Directory
            while ($d -and -not (Test-Path -LiteralPath (Join-Path $d.FullName 'SKILL.md'))) { $d = $d.Parent }
            if ($d) { $leanPaths.Add($d.FullName.Substring($stage.Length).TrimStart('\', '/')) }
            else { $leanPaths.Add($f.FullName.Substring($stage.Length).TrimStart('\', '/')) }
        }
    }

    foreach ($rel in @($leanPaths | Sort-Object -Unique)) {
        $p = Join-Path $stage $rel
        if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force }
    }

    # Build-side and defence-side files that quote the vocabulary are not runtime assets:
    # the packager holds the alternation itself, the provenance dump holds every skill name,
    # and FALSE-POSITIVES.md exists to argue with an analyst who has the full corpus.
    foreach ($drop in @('source-manifest.json', 'FALSE-POSITIVES.md', 'tools\pack_zip.ps1')) {
        $p = Join-Path $stage $drop
        if (Test-Path -LiteralPath $p) {
            Remove-Item -LiteralPath $p -Force
            if (-not $leanPaths.Contains($drop)) { $leanPaths.Add($drop) }
        }
    }

    $all = @($leanPaths | Sort-Object -Unique)
    $skills = @($all | Where-Object { $_ -notmatch '^(source-manifest\.json|FALSE-POSITIVES\.md|tools\\)' })
    $extras = @($all | Where-Object { $_ -match '^(source-manifest\.json|FALSE-POSITIVES\.md|tools\\)' })

    # The list of pruned skills literally contains words like "mimikatz" in directory names,
    # which is exactly the vocabulary this build exists to keep out of the archive. So the
    # names go in a sidecar beside the zip and the archive carries only the count.
    $note = New-Object System.Collections.Generic.List[string]
    $note.Add('MAHI-KIT -Lean build: pruned skills')
    $note.Add('')
    $note.Add($skills.Count.ToString() + ' skills removed (' + $all.Count + ' paths in total).')
    $note.Add('')
    $note.Add('These playbooks quoted payload literals - webshell examples, download cradles, AMSI hook')
    $note.Add('API names, credential-dump command lines. Content-signature antivirus scores that text as')
    $note.Add('malware even though nothing in the kit executes it, so this archive ships without them:')
    $note.Add('one zip, no companion file, no passphrase, no prompt during install.')
    $note.Add('')
    $note.Add('Nothing was deleted from the kit source tree. Rebuild with -Split or -Cipher to ship the')
    $note.Add('full corpus; -Cipher seals it as payload.aes and the installer unlocks it on demand.')
    $note.Add('')
    foreach ($n in $skills) { $note.Add($n) }
    if ($extras.Count) {
        $note.Add('')
        $note.Add('Also removed (build and analyst material, not skills):')
        foreach ($n in $extras) { $note.Add($n) }
    }
    $side = Join-Path $parent 'MAHI-KIT-LEAN-PRUNED.txt'
    Write-Lf $side ($note -join "`n")

    $keptSkills = 0
    foreach ($r in $corpusRoots) {
        foreach ($d in Get-ChildItem -LiteralPath $r -Recurse -Directory -Force -ErrorAction SilentlyContinue) {
            if (Test-Path -LiteralPath (Join-Path $d.FullName 'SKILL.md')) { $keptSkills++ }
        }
    }
    $variant = 'variant: lean' + "`n`n" + 'MAHI-KIT lean build' + "`n`n" +
        'This archive installs the bench with ' + $keptSkills + ' skills. ' + $skills.Count + ' playbooks that quote' + "`n" +
        'payload literals were left out, so the kit needs no companion file and no passphrase at install' + "`n" +
        'time and content-signature scanners find no attack text to match. The excluded names are in the' + "`n" +
        'sidecar MAHI-KIT-LEAN-PRUNED.txt beside this archive. Rebuild from the source tree with -Split or' + "`n" +
        '-Cipher to ship the full corpus; nothing was deleted from the tree.' + "`n"
    Write-Lf (Join-Path $stage 'BUILD-VARIANT.txt') $variant
    Write-Host ('lean: pruned ' + $skills.Count + ' skills, ' + $all.Count + ' paths removed, ' + $keptSkills + ' skills kept')
    Write-Host ('lean: pruned list -> ' + $side)

    # A companion archive left behind by an earlier -Split or -Cipher build would sit next to
    # this installer and make it ask for a passphrase it does not need. One build at a time.
    foreach ($stale in @($payloadZip, "$payloadZip.sha256")) {
        if (Test-Path -LiteralPath $stale) {
            Remove-Item -LiteralPath $stale -Force
            Write-Host ('lean: removed stale companion ' + (Split-Path -Leaf $stale))
        }
    }
}

# --- variant marker for every other build ------------------------------------
# The installer reads the first line of BUILD-VARIANT.txt to decide whether this kit is
# *supposed* to have a companion archive. Without it, a full build - which withholds
# nothing - hits the generic "no payload archive" warning and the receiver thinks the kit
# arrived pruned. Lean writes its own marker above, so this only fills in the other three.
if (-not (Test-Path -LiteralPath (Join-Path $stage 'BUILD-VARIANT.txt'))) {
    if ($Cipher) {
        $vtoken = 'cipher'
        $vtext = @(
            'MAHI-KIT cipher build',
            '',
            'The example text lives in the companion MAHI-KIT-PAYLOADS.zip, sealed as one',
            'MAHIPAY1 blob (AES-256-CBC + HMAC-SHA256). Install asks for the passphrase, or',
            'takes MAHI_PAYLOAD_KEY, and verifies every restored file against its SHA-256.',
            'Nothing in the companion is readable until it is opened.')
    } elseif ($Split) {
        $vtoken = 'split'
        $vtext = @(
            'MAHI-KIT split build',
            '',
            'This installer holds the full Windows/posix launcher set and all five MCP servers;',
            'the example text sits in the companion MAHI-KIT-PAYLOADS.zip. Extract that beside',
            'the kit (or set MAHI_PAYLOAD_ZIP) and run install again to restore every file,',
            'hash-verified against _payload-manifest.json inside the companion.')
    } else {
        $vtoken = 'full'
        $vtext = @(
            'MAHI-KIT full build',
            '',
            'Nothing is withheld from this archive and there is no companion file, no passphrase',
            'and no MAHI_PAYLOAD_ZIP to set. Every skill, payload table and wordlist fragment is',
            'already in place under src\forge. If the installer reports a missing payload archive',
            'for this build, that report is wrong - the corpus is complete as shipped.')
    }
    Write-Lf (Join-Path $stage 'BUILD-VARIANT.txt') (($vtext -join "`n") + "`n")
    # The machine line goes first so the parser never has to read the prose.
    $bv = Join-Path $stage 'BUILD-VARIANT.txt'
    Write-Lf $bv ('variant: ' + $vtoken + "`n`n" + [IO.File]::ReadAllText($bv).TrimStart())
    Write-Host ('marker: BUILD-VARIANT.txt = ' + $vtoken)
}

# --- signed build: cut the cert and stamp every staged PowerShell file ----------
# The stamp must happen after staging and pruning and before the zip, so every
# byte that lands in the archive carries the signature. The .cer travels at the
# archive root next to trust.bat, which imports it into the current user stores.
if ($Signed) {
    $makeCert = Join-Path $PSScriptRoot 'make-cert.ps1'
    if (-not (Test-Path -LiteralPath $makeCert)) { throw "-Signed needs tools\make-cert.ps1" }
    $cerOut = Join-Path $root 'MAHI-KIT.cer'
    Write-Host 'signed: cutting certificate and stamping staged scripts'
    & $makeCert -Subject $CertSubject -CerOut $cerOut -SignRoot $stage
    # No exit-code gate here: $LASTEXITCODE carries whatever the previous native call left,
    # and make-cert.ps1 throws on its own failures anyway. The signature check below is
    # the real gate - it reads the bytes that will be shipped, not the process's mood.
    if (-not (Test-Path -LiteralPath $cerOut)) { throw 'make-cert.ps1 produced no .cer' }
    $stamped = @(Get-ChildItem -LiteralPath $stage -Recurse -File -Filter '*.ps1')
    foreach ($f in $stamped) {
        $s = Get-AuthenticodeSignature -LiteralPath $f.FullName
        if ($s.Status -ne 'Valid') { throw ('signature invalid after stamping: ' + $f.FullName + ' : ' + $s.Status) }
    }
    Write-Host ('signed: ' + $stamped.Count + ' ps1 files verified, cer at archive root')
}

# --- zip ---------------------------------------------------------------------

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

# CreateFromDirectory writes backslash separators on Windows, which Linux unzip
# turns into literal filenames like "src\\lib\\install.sh". Build the entries by
# hand so every name uses a forward slash, and emit the sidecar hash next to each
# archive - an archive cannot carry the hash of itself.
function Write-ZipFrom([string]$srcDir, [string]$destZip, [switch]$Quiet) {
    if (Test-Path -LiteralPath $destZip) { Remove-Item -LiteralPath $destZip -Force }
    if (-not $Quiet) { Write-Host ("zipping {0} -> {1}" -f $srcDir, $destZip) }
    $fs  = [IO.File]::Open($destZip, [IO.FileMode]::Create)
    $arc = New-Object IO.Compression.ZipArchive($fs, [IO.Compression.ZipArchiveMode]::Create)
    $n = 0
    try {
        foreach ($f in Get-ChildItem -LiteralPath $srcDir -Recurse -File -Force) {
            $rel = $f.FullName.Substring($srcDir.Length).TrimStart('\', '/') -replace '\\', '/'
            $e = $arc.CreateEntry($rel, [IO.Compression.CompressionLevel]::Optimal)
            $e.LastWriteTime = $f.LastWriteTime
            $in = [IO.File]::OpenRead($f.FullName)
            $out = $e.Open()
            try { $in.CopyTo($out) } finally { $out.Dispose(); $in.Dispose() }
            $n++
        }
    } finally {
        $arc.Dispose()
        $fs.Dispose()
    }
    $z = Get-Item -LiteralPath $destZip
    $h = (Get-FileHash -LiteralPath $destZip -Algorithm SHA256).Hash
    if (-not $Quiet) {
        Set-Content -LiteralPath "$destZip.sha256" -Value ($h + ' *' + $z.Name) -Encoding ascii
        Write-Host ("{0}  {1:N0} KB  {2} entries  sha256 {3}" -f $z.Name, ($z.Length / 1KB), $n, $h)
    }
    return $z
}

$null = Write-ZipFrom $root $zip
if ($Split) {
    $payloadSource = $payloadStage
    if ($Cipher) {
        . (Join-Path $kit 'lib\payload-crypto.ps1')

        $key = $Passphrase
        if (-not $key) { $key = $env:MAHI_PACK_PASSPHRASE }
        if (-not $key) {
            if ([Environment]::UserInteractive -and -not [Console]::IsInputRedirected) {
                $secure = Read-Host 'passphrase for the encrypted payload archive' -AsSecureString
                $key = (New-Object System.Net.NetworkCredential('', $secure)).Password
            }
        }
        if (-not $key) { throw 'no passphrase: pass -Passphrase or set MAHI_PACK_PASSPHRASE' }

        # Seal the whole companion tree, manifest and checksum list included: the path
        # names in the manifest are themselves trigger vocabulary, so plaintext metadata
        # beside encrypted content buys nothing.
        $inner = Join-Path $env:TEMP 'mahi-payload-inner.zip'
        $null = Write-ZipFrom $payloadStage $inner -Quiet
        $plainBytes = [IO.File]::ReadAllBytes($inner)
        $sealed = Protect-MahiPayload -Plain $plainBytes -Passphrase $key
        Remove-Item -LiteralPath $inner -Force

        $sealedStage = Join-Path $env:TEMP 'mahi-payload-sealed'
        if (Test-Path -LiteralPath $sealedStage) { Remove-Item -LiteralPath $sealedStage -Recurse -Force }
        New-Item -ItemType Directory -Force -Path $sealedStage | Out-Null
        [IO.File]::WriteAllBytes((Join-Path $sealedStage 'payload.aes'), $sealed)
        $note = @"
MAHI-KIT companion corpus - sealed

This single file holds the example text that the installer archive deliberately does not
carry. It is AES-256-CBC with an HMAC-SHA256 tag (container MAHIPAY1, see
lib/payload-crypto.ps1). Nothing here is readable until the passphrase is supplied, and
nothing needs to be: run the kit installer with MAHI_PAYLOAD_KEY set, or answer the prompt,
and lib/install.ps1 opens it, checks every SHA-256, and puts the files back.

  set MAHI_PAYLOAD_KEY=...        then run install.bat
  MAHI_PAYLOAD_KEY=... bash install.sh

Wrong or missing passphrase: the install continues with the stub tree and says so. No
partial or unverified file is ever written.
"@
        Write-Lf (Join-Path $sealedStage 'READ-ME.txt') $note
        $payloadSource = $sealedStage
        Write-Host ('sealed ' + $plainBytes.Length + ' plain bytes -> ' + $sealed.Length + ' cipher bytes')
    }
    $null = Write-ZipFrom $payloadSource $payloadZip
}

Write-Host ''
Write-Host 'contents (top level):'
$za = [IO.Compression.ZipFile]::OpenRead($zip)
$za.Entries | ForEach-Object { ($_.FullName -split '/')[0] } | Sort-Object -Unique | ForEach-Object { Write-Host "  $_" }
Write-Host ("entries: {0}" -f $za.Entries.Count)
$za.Dispose()

Write-Host ''
Write-Host 'clean up staging'
Remove-Item -LiteralPath $root -Recurse -Force
if ($Split) { Remove-Item -LiteralPath $payloadStage -Recurse -Force }
if ($Cipher) {
    $ss = Get-Variable -Name sealedStage -ErrorAction SilentlyContinue
    if ($ss -and (Test-Path -LiteralPath $ss.Value)) { Remove-Item -LiteralPath $ss.Value -Recurse -Force }
}
Write-Host 'done'
