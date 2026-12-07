$ErrorActionPreference = 'Continue'
$home_ = "C:\Users\Rayyan\.config\opencode"
$oc = "C:\Users\Rayyan\AppData\Roaming\npm\opencode.cmd"
$state = Join-Path $home_ ".mahi-forge"
$dir = Join-Path $state "probe3.log"

if (-not (Test-Path $state)) { New-Item -ItemType Directory -Path $state -Force | Out-Null }
if (Test-Path $dir) { Remove-Item $dir -Force }

Write-Host "=== install probe3 (replaces probe2) ==="
$dst = Join-Path $home_ "plugins\mahiprobe"
if (Test-Path $dst) { Remove-Item $dst -Recurse -Force }
New-Item -ItemType Directory -Path $dst -Force | Out-Null
Copy-Item "C:\Users\Rayyan\Desktop\OpenCode JB\MAHI-KIT\tools\_probe3.ts" (Join-Path $dst "index.ts") -Force
Set-Content -Path (Join-Path $dst "package.json") -Value '{"name":"mahi-probe3","type":"module"}' -Encoding ascii

Write-Host "=== run: say ok ==="
& $oc run -m "opencode/flint-40b-free" "say ok" 2>&1 | Out-String
Write-Host "RC=$LASTEXITCODE"

Write-Host "=== probe3.log ==="
if (Test-Path $dir) { Get-Content $dir } else { Write-Host "(no probe3.log)" }

Write-Host "=== server log: plugin/load lines (tail) ==="
$svr = "C:\Users\Rayyan\.local\share\opencode\log\opencode.log"
Get-Content $svr -Tail 4000 | Select-String -Pattern "mahi-probe3|LoadError|PluginModule" | Select-Object -Last 25 | ForEach-Object { $_.Line }
