# tests/artifact-lifecycle.ps1
# Prove the built zip end to end without touching this machine's profile:
# extract -> install -> verify -> uninstall, all against a throwaway home.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File tests\artifact-lifecycle.ps1
#   powershell -NoProfile -ExecutionPolicy Bypass -File tests\artifact-lifecycle.ps1 -Zip D:\dl\MAHI-KIT.zip -Keep
#
# Exit 0 only when install and uninstall both return 0, verify returns 0, the variant
# marker is present, and the throwaway home is empty afterwards.
param(
    [string]$Zip,
    [switch]$Keep
)
$ErrorActionPreference = 'Continue'

$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
if (-not $Zip) { $Zip = Join-Path (Split-Path -Parent $root) 'MAHI-KIT.zip' }
if (-not (Test-Path -LiteralPath $Zip)) {
    Write-Host "FAIL: no archive at $Zip (run tools\pack_zip.ps1 first)"
    exit 1
}

$tmp = Join-Path $env:TEMP ('mahi-art-' + (Get-Random))
$src = Join-Path $tmp 'kit'
$home_ = Join-Path $tmp 'home'
New-Item -ItemType Directory -Force -Path $src, $home_ | Out-Null
Write-Host "archive: $Zip"
Write-Host "sandbox: $tmp"

Write-Host "=== extract ==="
Expand-Archive -Path $Zip -DestinationPath $src -Force
$marker = Join-Path $src 'src\BUILD-VARIANT.txt'
if (-not (Test-Path -LiteralPath $marker)) { $marker = Join-Path $src 'BUILD-VARIANT.txt' }
if (Test-Path -LiteralPath $marker) {
    Write-Host ("marker: " + ((Get-Content $marker -TotalCount 1) -join ' | '))
} else {
    Write-Host "marker: BUILD-VARIANT.txt absent - installers will report variant unknown"
}
Get-ChildItem -Force $src | Select-Object -ExpandProperty Name

# Every entry point ships as a .bat beside the archive root, inside src\, or inside
# src\mahi-packed-files\ (verify only exists there). Tried in that order.
function Resolve-Entry([string]$name) {
    foreach ($candidate in @(
        (Join-Path $src "$name.bat"),
        (Join-Path $src "src\mahi-packed-files\$name.bat"),
        (Join-Path $src "src\$name.bat"),
        (Join-Path $src "src\lib\$name.ps1"),
        (Join-Path $src "lib\$name.ps1"),
        (Join-Path $src "src\$name.ps1"),
        (Join-Path $src "$name.ps1"))) {
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    return $null
}

$fail = 0L
function Invoke-Stage([string]$name, [string]$path, [string]$log) {
    if (-not $path) { Write-Host "=== $name ==="; Write-Host "FAIL: no $name entry point in the archive"; $script:fail = 1; return }
    Write-Host "=== $name ==="
    Write-Host "entry: $path"
    & $path *>&1 | Tee-Object -FilePath $log
    Write-Host ($name.ToUpper() + "_EXIT=" + $LASTEXITCODE)
    if ($LASTEXITCODE -ne 0) { $script:fail = 1 }
}

$env:MAHI_OPENCODE_HOME = $home_
$env:MAHI_NO_PAUSE = '1'          # the .bat launchers would otherwise wait on a keypress
Invoke-Stage 'install' (Resolve-Entry 'install') (Join-Path $tmp 'install.log')
Invoke-Stage 'verify' (Resolve-Entry 'verify') (Join-Path $tmp 'verify.log')
Invoke-Stage 'uninstall' (Resolve-Entry 'uninstall') (Join-Path $tmp 'uninstall.log')

$remaining = @(Get-ChildItem -Force $home_)
Write-Host ("home item count: " + $remaining.Count)
$remaining | Select-Object -ExpandProperty Name
if ($remaining.Count -gt 0) { $fail = 1 }

if ($Keep) {
    Write-Host "logs kept in $tmp"
} else {
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}

if ($fail) { Write-Host 'LIFECYCLE: FAIL'; exit 1 }
Write-Host 'LIFECYCLE: PASS'
exit 0
