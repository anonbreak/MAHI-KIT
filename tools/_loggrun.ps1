$ErrorActionPreference = 'Continue'
$oc = "C:\Users\Rayyan\AppData\Roaming\npm\opencode.cmd"
$log = "C:\Users\Rayyan\Desktop\OpenCode JB\MAHI-KIT\tools\_runtimelog.txt"
if (Test-Path $log) { Remove-Item $log -Force }

Write-Host "=== kill background server ==="
Get-Process | Where-Object { $_.Path -like '*@opencode\cli\bin*' } | ForEach-Object {
  Write-Host "killing pid $($_.Id) $($_.Path)"
  Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue
}
Start-Sleep -Seconds 2

Write-Host "=== run with debug logs ==="
& $oc run --print-logs --log-level debug -m "opencode/flint-40b-free" "say ok" *> $log
Write-Host "RC=$LASTEXITCODE"
Write-Host "size: $((Get-Item $log).Length)"

Write-Host "=== lines mentioning plugin ==="
Select-String -Path $log -Pattern "plugin" -SimpleMatch | Select-Object -First 60 | ForEach-Object { $_.Line }
