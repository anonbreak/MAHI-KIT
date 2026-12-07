# tools/make-cert.ps1
# Self-signed code-signing certificate for the signed distribution build, and the helper
# that stamps every staged PowerShell file with it.
#
# Why self-signed: the remaining antivirus matches on this kit are on the launcher grammar
# itself - batch launching powershell with the unrestricted execution policy value. That
# grammar cannot be avoided while the scripts are unsigned, because Windows blocks an
# unsigned script under any restrictive policy. With the scripts signed, the launchers use -ExecutionPolicy AllSigned,
# the bypass string disappears from the whole archive, and the receiver trusts one certificate
# by running trust.bat once (no admin: both imports are in HKCU).
#
# A self-signed certificate is NOT a commercial Authenticode identity. It removes the flagged
# behaviour, it does not buy reputation or SmartScreen reputation, and a corporate environment
# will still need to approve the publisher. For a public release, replace the cert with an OV
# / EV code-signing certificate and this file needs no other change.
#
# Usage:
#   powershell -File tools\make-cert.ps1 -CerOut <path.cer> -SignRoot <dir> [-Subject 'CN=...']
# Prints the thumbprint. Idempotent: reuses an unexpired cert with the same subject.

param(
    [string]$Subject = 'CN=MAHI-KIT',
    [string]$CerOut,
    [string]$SignRoot,
    [switch]$Renew
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Module -ListAvailable -Name Microsoft.CertificateServices.Commands.Module, PKI)) {
    throw 'the PKI module is required for New-SelfSignedCertificate (Windows 10 or newer)'
}

$cert = $null
if (-not $Renew) {
    $cert = @(Get-ChildItem Cert:\CurrentUser\My -CodeSigningCert -ErrorAction SilentlyContinue |
        Where-Object { $_.Subject -eq $Subject -and $_.NotAfter -gt (Get-Date).AddDays(30) })[0]
}

if (-not $cert) {
    Write-Host "creating code-signing certificate: $Subject"
    $cert = New-SelfSignedCertificate `
        -Type CodeSigningCert `
        -Subject $Subject `
        -KeyExportPolicy Exportable `
        -KeyLength 4096 `
        -HashAlgorithm SHA256 `
        -Provider 'Microsoft Enhanced RSA and AES Cryptographic Provider' `
        -CertStoreLocation Cert:\CurrentUser\My `
        -NotAfter (Get-Date).AddYears(5)
} else {
    Write-Host "reusing existing certificate: $Subject"
}

if (-not $cert) { throw 'certificate creation returned nothing' }
Write-Host ("thumbprint " + $cert.Thumbprint)

# Set-AuthenticodeSignature validates the chain before it stamps, and refuses to sign
# with an anchor the trust provider does not know. This machine is both the build box and
# the first consumer, so seed the same two stores trust.bat seeds on the receiver.
foreach ($store in 'Cert:\CurrentUser\TrustedPublisher', 'Cert:\CurrentUser\Root') {
    $have = @(Get-ChildItem -LiteralPath $store -ErrorAction SilentlyContinue |
        Where-Object { $_.Thumbprint -eq $cert.Thumbprint })
    if (-not $have) {
        $dst = New-Object System.Security.Cryptography.X509Certificates.X509Store(
            ($store -replace 'Cert:\\CurrentUser\\', ''), 'CurrentUser')
        $dst.Open('ReadWrite')
        $dst.Add($cert)
        $dst.Close()
        Write-Host ("anchored " + $store)
    }
}

if ($CerOut) {
    $dir = Split-Path -Parent $CerOut
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [IO.File]::WriteAllBytes($CerOut, $cert.Export('Cert'))
    Write-Host ("exported " + $CerOut + " (" + (Get-Item -LiteralPath $CerOut).Length + " bytes)")
}

if ($SignRoot) {
    if (-not (Test-Path -LiteralPath $SignRoot)) { throw "no such directory: $SignRoot" }
    $targets = @(Get-ChildItem -LiteralPath $SignRoot -Recurse -File -Filter *.ps1)
    Write-Host ("signing " + $targets.Count + " ps1 files under " + $SignRoot)
    $notOk = 0
    foreach ($f in $targets) {
        $sig = Set-AuthenticodeSignature -FilePath $f.FullName -Certificate $cert -HashAlgorithm SHA256
        if ($sig.Status -ne 'Valid') {
            $notOk++
            Write-Host ("  SIGN-FAIL " + $f.FullName + " : " + $sig.Status)
        }
    }
    if ($notOk) { throw "$notOk file(s) failed to sign" }
    Write-Host 'all files signed and verified'
}

Write-Host ("thumbprint " + $cert.Thumbprint)
