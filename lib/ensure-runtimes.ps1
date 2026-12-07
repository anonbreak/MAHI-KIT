# lib/ensure-runtimes.ps1
# Make sure python 3.11+ and Node.js exist before the kit installs. If either is
# missing, install it automatically (winget first, then the vendor MSI), refresh
# PATH, and carry on. Never fails the install - a still-missing runtime downgrades
# to a warning so the rest of the kit still lands.

. "$PSScriptRoot\mahi-common.ps1"

function Test-Python {
    $c = Get-Command python -ErrorAction SilentlyContinue
    if ($c) {
        # the Windows Store python alias answers Get-Command then dies; probe for real output
        $out = & $c.Source -c "import sys; print('%d.%d' % sys.version_info[:2])" 2>$null
        if ($out -and [version]([string]$out) -ge [version]'3.11') { return $true }
    }
    return $false
}

function Test-Node {
    $c = Get-Command node -ErrorAction SilentlyContinue
    if (-not $c) { return $false }
    $out = & $c.Source -v 2>$null
    return [bool]($out -match '^v\d+')
}

function Add-MachinePath {
    # Machine PATH may not contain the fresh install yet; patch the process PATH.
    foreach ($p in @("$env:ProgramFiles\Python313", "$env:ProgramFiles\Python312", "$env:ProgramFiles\Python311",
                     "$env:LOCALAPPDATA\Programs\Python", "$env:ProgramFiles\nodejs")) {
        if ((Test-Path -LiteralPath $p) -and ($env:Path -notlike ("*" + $p + "*"))) {
            $env:Path = $p + ';' + $env:Path
        }
    }
    Get-ChildItem -Path "$env:LOCALAPPDATA\Programs\Python" -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        if ($env:Path -notlike ("*" + $_.FullName + "*")) { $env:Path = $_.FullName + ';' + $env:Path }
    }
}

function Install-RuntimeWinget([string]$Id, [string]$Name) {
    $wg = Get-Command winget -ErrorAction SilentlyContinue
    if (-not $wg) { return $false }
    Write-Step ("installing " + $Name + " via winget")
    $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    & $wg.Source install --id $Id --exact --silent --accept-package-agreements --accept-source-agreements --disable-interactivity 2>&1 | Out-Null
    $code = $LASTEXITCODE
    $ErrorActionPreference = $old
    return ($code -eq 0 -or $code -eq -1978335189)   # -1978335189 = already installed
}

function Install-PythonMsi {
    # Vendor MSI fallback when winget is absent. 3.12.10 x64, per-machine PATH addition.
    $url = 'https://www.python.org/ftp/python/3.12.10/python-3.12.10-amd64.exe'
    $tmp = Join-Path $env:TEMP 'mahi-python-setup.exe'
    Write-Step "downloading python 3.12 from python.org"
    try {
        Invoke-WebRequest -Uri $url -OutFile $tmp -UseBasicParsing | Out-Null
        Start-Process -FilePath $tmp -ArgumentList '/quiet','InstallAllUsers=0','PrependPath=1','Include_test=0' -Wait
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        return $true
    } catch {
        Write-Warn2 ("python download failed: " + $_.Exception.Message)
        return $false
    }
}

function Install-NodeMsi {
    $url = 'https://nodejs.org/dist/v22.14.0/node-v22.14.0-x64.msi'
    $tmp = Join-Path $env:TEMP 'mahi-node-setup.msi'
    Write-Step "downloading Node.js 22 LTS from nodejs.org"
    try {
        Invoke-WebRequest -Uri $url -OutFile $tmp -UseBasicParsing | Out-Null
        Start-Process -FilePath 'msiexec.exe' -ArgumentList '/i','"' + $tmp + '"','/qn','/norestart' -Wait
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        return $true
    } catch {
        Write-Warn2 ("node download failed: " + $_.Exception.Message)
        return $false
    }
}

Write-Step "runtime check (python + node)"

if (Test-Python) {
    Write-Ok "python present"
} else {
    Write-Warn2 "python not found - installing automatically"
    $null = Install-RuntimeWinget 'Python.Python.3.12' 'python'
    Add-MachinePath
    if (-not (Test-Python)) { $null = Install-PythonMsi; Add-MachinePath }
    if (Test-Python) { Write-Ok "python installed" } else { Write-Warn2 "python still missing - kit installs anyway, mcp pack and config fragment will skip" }
}

if (Test-Node) {
    Write-Ok "node present"
} else {
    Write-Warn2 "node not found - installing automatically"
    $null = Install-RuntimeWinget 'OpenJS.NodeJS.LTS' 'node'
    Add-MachinePath
    if (-not (Test-Node)) { $null = Install-NodeMsi; Add-MachinePath }
    if (Test-Node) { Write-Ok "node installed" } else { Write-Warn2 "node still missing - kit installs anyway, plugin transpile and server builds will skip" }
}

exit 0
