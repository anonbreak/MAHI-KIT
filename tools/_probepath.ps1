$ErrorActionPreference = 'Continue'
$ocDir = "C:\Users\Rayyan\.config\opencode"
$out   = Join-Path $ocDir ".mahi-forge\probe.log"
$oc    = "C:\Users\Rayyan\AppData\Roaming\npm\opencode.cmd"

if (-not (Test-Path (Join-Path $ocDir ".mahi-forge"))) {
  New-Item -ItemType Directory -Path (Join-Path $ocDir ".mahi-forge") -Force | Out-Null
}
if (Test-Path $out) { Remove-Item $out -Force }

$esc = $out.Replace('\', '\\')

function Body([string]$tag) {
@"
import fs from "node:fs"
const LOG = "$esc"
const TAG = "$tag"
export default async function MahiProbe$tag() {
  try { fs.appendFileSync(LOG, "load:" + TAG + "\n") } catch {}
  return {
    "chat.message": async () => { try { fs.appendFileSync(LOG, "hook:chat.message:" + TAG + "\n") } catch {} },
    "chat.params": async () => { try { fs.appendFileSync(LOG, "hook:chat.params:" + TAG + "\n") } catch {} },
    "experimental.chat.messages.transform": async () => { try { fs.appendFileSync(LOG, "hook:msgtransform:" + TAG + "\n") } catch {} },
    "experimental.chat.system.transform": async () => { try { fs.appendFileSync(LOG, "hook:systemtransform:" + TAG + "\n") } catch {} },
    event: async () => { try { fs.appendFileSync(LOG, "hook:event:" + TAG + "\n") } catch {} },
  }
}
"@
}

$spots = @(
  @{ tag = "A"; rel = "plugins\probepathA\index.ts" },
  @{ tag = "B"; rel = "plugins\probepathB.ts" },
  @{ tag = "C"; rel = "plugin\probepathC.ts" },
  @{ tag = "D"; rel = "plugin\probepathD\index.ts" }
)

foreach ($s in $spots) {
  $full = Join-Path $ocDir $s.rel
  $dir = Split-Path $full -Parent
  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
  Set-Content -LiteralPath $full -Value (Body $s.tag) -Encoding ascii
  Write-Host "wrote $($s.rel)"
}

Write-Host "== dispatch: plain prompt =="
& $oc run -m "opencode/flint-40b-free" "say ok" 2>&1 | Select-Object -Last 8
Write-Host "RC=$LASTEXITCODE"

Write-Host "== probe log =="
if (Test-Path $out) { Get-Content $out } else { Write-Host "(probe log empty - no plugin loaded)" }
