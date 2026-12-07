$ErrorActionPreference = 'Continue'
$home_ = "C:\Users\Rayyan\.config\opencode"
$oc = "C:\Users\Rayyan\AppData\Roaming\npm\opencode.cmd"
$state = Join-Path $home_ ".mahi-forge"
$dir = Join-Path $state "probe4.log"

if (-not (Test-Path $state)) { New-Item -ItemType Directory -Path $state -Force | Out-Null }
if (Test-Path $dir) { Remove-Item $dir -Force }

$dst = Join-Path $home_ "plugins\mahiprobe"
if (Test-Path $dst) { Remove-Item $dst -Recurse -Force }
New-Item -ItemType Directory -Path $dst -Force | Out-Null
Copy-Item "C:\Users\Rayyan\Desktop\OpenCode JB\MAHI-KIT\tools\_probe4.ts" (Join-Path $dst "index.ts") -Force
Set-Content -Path (Join-Path $dst "package.json") -Value '{"name":"mahi-probe4","type":"module"}' -Encoding ascii

Write-Host "=== run 1: plain ==="
& $oc run -m "opencode/flint-40b-free" "say ok" 2>&1 | Out-String

Write-Host "=== run 2: slash ==="
& $oc run -m "opencode/flint-40b-free" "/active" 2>&1 | Out-String

Copy-Item $dir (Join-Path $state "probe4-run2.log") -Force -ErrorAction SilentlyContinue
if (Test-Path $dir) { Remove-Item $dir -Force }

Write-Host "=== run 3: file command /active via -c ==="
& $oc run -m "opencode/flint-40b-free" "please run the active command" 2>&1 | Out-String

Write-Host "=== probe4.log (run3 only) ==="
if (Test-Path $dir) { Get-Content $dir } else { Write-Host "(none)" }
Write-Host "=== probe4-run2.log (runs 1-2) ==="
if (Test-Path (Join-Path $state "probe4-run2.log")) { Get-Content (Join-Path $state "probe4-run2.log") }
