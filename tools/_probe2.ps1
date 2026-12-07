$ErrorActionPreference = 'Continue'
$home_ = "C:\Users\Rayyan\.config\opencode"
$oc = "C:\Users\Rayyan\AppData\Roaming\npm\opencode.cmd"
$state = Join-Path $home_ ".mahi-forge"
$dir = Join-Path $state "probe2.log"

if (-not (Test-Path $state)) { New-Item -ItemType Directory -Path $state -Force | Out-Null }
if (Test-Path $dir) { Remove-Item $dir -Force }

Write-Host "=== sweep old probes from live home ==="
$old = @(
  (Join-Path $home_ "plugins\probepathA"),
  (Join-Path $home_ "plugins\probepathB.ts"),
  (Join-Path $home_ "plugin\probepathC.ts"),
  (Join-Path $home_ "plugin\probepathD"),
  (Join-Path $state "probe.log")
)
foreach ($p in $old) { if (Test-Path $p) { Remove-Item $p -Recurse -Force; Write-Host "removed $p" } }
$plugDir = Join-Path $home_ "plugin"
if ((Test-Path $plugDir) -and -not (Get-ChildItem $plugDir -Force)) { Remove-Item $plugDir -Force; Write-Host "removed empty plugin/" }

Write-Host "=== install probe2 ==="
$dst = Join-Path $home_ "plugins\mahiprobe"
if (Test-Path $dst) { Remove-Item $dst -Recurse -Force }
New-Item -ItemType Directory -Path $dst -Force | Out-Null
Copy-Item "C:\Users\Rayyan\Desktop\OpenCode JB\MAHI-KIT\tools\_probe2.ts" (Join-Path $dst "index.ts") -Force
Set-Content -Path (Join-Path $dst "package.json") -Value '{"name":"mahi-probe2","type":"module"}' -Encoding ascii

Write-Host "=== live home tree ==="
Get-ChildItem $home_ -Force | Select-Object Mode, Length, Name | Format-Table -AutoSize | Out-String -Width 120

Write-Host "=== run ==="
& $oc run -m "opencode/flint-40b-free" "say ok" 2>&1 | Out-String
Write-Host "RC=$LASTEXITCODE"

Write-Host "=== probe2.log ==="
if (Test-Path $dir) { Get-Content $dir } else { Write-Host "(no probe2.log)" }

Write-Host "=== server log: plugin lines (tail) ==="
$svr = "C:\Users\Rayyan\.local\share\opencode\log\opencode.log"
Get-Content $svr -Tail 3000 | Select-String -Pattern "plugin|probe" | Select-Object -Last 40 | ForEach-Object { $_.Line }
