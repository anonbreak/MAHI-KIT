$ErrorActionPreference = 'Continue'
$oc = "C:\Users\Rayyan\AppData\Roaming\npm\opencode.cmd"
$model = if ($args.Count -gt 0) { $args[0] } else { "opencode/flint-40b-free" }

Write-Host "== model: $model =="
Write-Host "== prompt: /active =="
$p = & $oc run -m $model "/active" 2>&1
$p | ForEach-Object { Write-Host $_ }
Write-Host "RC=$LASTEXITCODE"
