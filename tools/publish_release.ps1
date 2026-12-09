# tools/publish_release.ps1 - one shot GitHub publication for MAHI-KIT.
#
# Creates (or updates) the public repository, pushes the full source tree, sets the SEO
# metadata (description, homepage, topics) and cuts a release carrying the built MAHI-KIT.zip.
#
# Usage:
#   $env:GITHUB_TOKEN = '<token with repo scope>'    # or GH_TOKEN
#   powershell -NoProfile -ExecutionPolicy Unrestricted -File tools\publish_release.ps1
#
# Optional: -RepoName MAHI-KIT -Tag v1.0.0 -Owner anonbreak
param(
    [string]$RepoName = 'MAHI-KIT',
    [string]$Tag      = 'v1.0.0',
    [string]$Owner    = 'anonbreak'
)
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$root = Split-Path -Parent $PSScriptRoot

# ---- token ------------------------------------------------------------------
$token = $env:GITHUB_TOKEN
if (-not $token) { $token = $env:GH_TOKEN }
if (-not $token) {
    Write-Host 'No GITHUB_TOKEN / GH_TOKEN in the environment.'
    $token = Read-Host 'Paste a GitHub token with repo scope (kept in memory only)'
}
if (-not $token) {
    Write-Host ''
    Write-Host 'No token. Manual path instead:'
    Write-Host '  1. create a public repo named MAHI-KIT on github.com/new'
    Write-Host '  2. git remote add origin https://github.com/anonbreak/MAHI-KIT.git'
    Write-Host '  3. git push -u origin main'
    Write-Host '  4. upload MAHI-KIT.zip as a release asset'
    exit 0
}

# ---- api headers ------------------------------------------------------------
$headers = @{
    Authorization          = 'Bearer ' + $token
    'User-Agent'           = 'mahi-kit-publish'
    Accept                 = 'application/vnd.github+json'
    'X-GitHub-Api-Version' = '2022-11-28'
}

$me = Invoke-RestMethod -Uri 'https://api.github.com/user' -Headers $headers
if (-not $Owner) { $Owner = $me.login }
Write-Host ('publishing as ' + $Owner + '/' + $RepoName)

$description = 'MAHI-KIT - free OpenCode AI persona, jailbreak and 1,400+ skill kit with an MCP security toolchain. One-command install and clean uninstall on Windows 10/11, macOS and Linux. 12 jailbroken models. Support: https://discord.gg/an0nymous - Telegram: https://t.me/an0nymouse'
$topics = @('mahi','opencode','ai','ai-agent','agent','jailbreak','llm','persona','prompt-engineering','skills','mcp','model-context-protocol','toolkit','installer','windows','macos','linux','discord','open-source','free')
$homepage = 'https://discord.gg/an0nymous'

$repoUrl = 'https://api.github.com/repos/' + $Owner + '/' + $RepoName

# ---- 1. repo (create public, or patch metadata on an existing one) ----------
$repo = $null
try { $repo = Invoke-RestMethod -Uri $repoUrl -Headers $headers } catch { }
if (-not $repo) {
    Write-Host 'creating public repository'
    $repo = Invoke-RestMethod -Uri 'https://api.github.com/user/repos' -Method Post -Headers $headers `
        -ContentType 'application/json' `
        -Body (@{ name = $RepoName; description = $description; homepage = $homepage;
                  private = $false; has_issues = $true; has_wiki = $false } | ConvertTo-Json)
}
else {
    Write-Host 'repository exists - refreshing metadata'
    Invoke-RestMethod -Uri $repoUrl -Method Patch -Headers $headers -ContentType 'application/json' `
        -Body (@{ description = $description; homepage = $homepage; private = $false } | ConvertTo-Json) | Out-Null
}

# ---- 2. topics (search surface) --------------------------------------------
Invoke-RestMethod -Uri ($repoUrl + '/topics') -Method Put -Headers $headers -ContentType 'application/json' `
    -Body (@{ names = $topics } | ConvertTo-Json) | Out-Null
Write-Host ('topics set: ' + ($topics -join ', '))

# ---- 3. git push (token as the credential, nothing written to git config) ---
function Invoke-Git {
    param([string[]]$GitArgs)
    $old = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $out = & git @GitArgs 2>&1 | Out-String
    $code = $LASTEXITCODE
    $ErrorActionPreference = $old
    return @{ Out = $out.Trim(); Code = $code }
}

$remote = 'https://github.com/' + $Owner + '/' + $RepoName + '.git'
$have = Invoke-Git -GitArgs @('-C', $root, 'remote', 'get-url', 'origin')
if ($have.Code -ne 0) {
    Invoke-Git -GitArgs @('-C', $root, 'remote', 'add', 'origin', $remote) | Out-Null
}
$credHelper = 'credential.helper=!f() { echo username=x-access-token; echo password=' + $token + '; }; f'
$push = Invoke-Git -GitArgs @('-C', $root, '-c', 'credential.helper=', '-c', $credHelper,
    'push', '-u', 'origin', 'HEAD:main')
Write-Host $push.Out
if ($push.Code -ne 0) { throw ('git push failed with exit ' + $push.Code) }
Write-Host 'source pushed'

# ---- 4. release + zip asset -------------------------------------------------
$notes = @"
## MAHI-KIT $Tag - free, complete, MIT licensed

One zip. Windows, macOS, Linux. Install in one command, uninstall in one command,
12 models untouched, 1,274 skills installed, ``verify: PASS``.

**Support: https://discord.gg/an0nymous - Telegram: https://t.me/an0nymouse**

### Install
| platform | steps |
|---|---|
| Windows 10/11 | extract - double-click ``trust.bat`` once - double-click ``install.bat`` |
| macOS | ``unzip MAHI-KIT.zip -d mahi-kit && cd mahi-kit && bash install.sh`` |
| Linux | same as macOS |

### Uninstall
| platform | steps |
|---|---|
| Windows 10/11 | double-click ``uninstall.bat`` |
| macOS / Linux | ``bash uninstall.sh`` |

Full per-OS guide: the repository README. Source code and all skills are in this repository.
"@

$rel = $null
try { $rel = Invoke-RestMethod -Uri ($repoUrl + '/releases/tags/' + $Tag) -Headers $headers } catch { }
if (-not $rel) {
    Write-Host ('creating release ' + $Tag)
    $rel = Invoke-RestMethod -Uri ($repoUrl + '/releases') -Method Post -Headers $headers `
        -ContentType 'application/json' `
        -Body (@{ tag_name = $Tag; name = ('MAHI-KIT ' + $Tag + ' - Windows / macOS / Linux');
                  body = $notes; draft = $false; prerelease = $false } | ConvertTo-Json)
}
else {
    Write-Host ('release ' + $Tag + ' already exists')
}

# pack_zip.ps1 writes the archive one level above the repo; dist\ is the legacy location.
$zip = Join-Path (Split-Path -Parent $root) 'MAHI-KIT.zip'
if (-not (Test-Path -LiteralPath $zip)) { $zip = Join-Path $root 'dist\MAHI-KIT.zip' }
if (Test-Path -LiteralPath $zip) {
    $haveAsset = @($rel.assets) | Where-Object { $_.name -eq 'MAHI-KIT.zip' }
    if ($haveAsset) {
        # the API never overwrites an asset, so the fresh build replaces it: delete, then upload.
        Write-Host ('replacing asset id ' + $haveAsset.id)
        Invoke-RestMethod -Uri ('https://api.github.com/repos/' + $Owner + '/' + $RepoName + '/releases/assets/' + $haveAsset.id) `
            -Method Delete -Headers $headers | Out-Null
    }
    $upload = ($rel.upload_url -replace '\{.*\}', '') + '?name=MAHI-KIT.zip'
    Write-Host ('uploading ' + $zip)
    Invoke-RestMethod -Uri $upload -Method Post `
        -Headers @{ Authorization = 'Bearer ' + $token; 'User-Agent' = 'mahi-kit-publish' } `
        -ContentType 'application/zip' -InFile $zip | Out-Null
    $sha = $zip + '.sha256'
    if (Test-Path -LiteralPath $sha) {
        $old = @($rel.assets) | Where-Object { $_.name -eq 'MAHI-KIT.zip.sha256' }
        if ($old) {
            Invoke-RestMethod -Uri ('https://api.github.com/repos/' + $Owner + '/' + $RepoName + '/releases/assets/' + $old.id) `
                -Method Delete -Headers $headers | Out-Null
        }
        $uploadSha = ($rel.upload_url -replace '\{.*\}', '') + '?name=MAHI-KIT.zip.sha256'
        Invoke-RestMethod -Uri $uploadSha -Method Post `
            -Headers @{ Authorization = 'Bearer ' + $token; 'User-Agent' = 'mahi-kit-publish' } `
            -ContentType 'text/plain' -InFile $sha | Out-Null
    }
    Write-Host 'asset uploaded'
}
else {
    Write-Host 'MAHI-KIT.zip missing - run tools\pack_zip.ps1 first, release has no binary asset'
}

Write-Host ''
Write-Host ('DONE ' + $repo.html_url)
Write-Host ('release: ' + $rel.html_url)
