# lib/payload-crypto.ps1
# The container for an encrypted payload archive. Dot-sourced by pack_zip.ps1 (to seal)
# and by mahi-common.ps1 (to open). Self-authored so the receiver needs nothing beyond
# .NET on Windows; the layout is fixed and documented rather than inherited from a tool:
#
#   offset  size  field
#   0       8     magic  "MAHIPAY1"
#   8       16    PBKDF2 salt
#   24      16    AES CBC IV
#   40      N     AES-256-CBC / PKCS#7 ciphertext
#   N+40    32    HMAC-SHA256 over bytes 0 .. N+39   (encrypt-then-MAC)
#
# Key material: PBKDF2-HMAC-SHA1(passphrase, salt, 150000) -> 64 bytes, split into the
# 32-byte AES key and the 32-byte MAC key. The HMAC is checked before anything is
# decrypted, so a wrong passphrase fails as an integrity error instead of producing
# garbage that a later step mistakes for content.
#
# Integrity of the restored files does not depend on the cipher: after the inner zip is
# unpacked, every file is checked against the SHA-256 list in _payload-manifest.json.

$script:MahiPayloadMagic = 'MAHIPAY1'
$script:MahiPayloadIterations = 150000

function Get-MahiPayloadKeys {
    param(
        [Parameter(Mandatory = $true)][string]$Passphrase,
        [Parameter(Mandatory = $true)][byte[]]$Salt
    )
    $kdf = New-Object Security.Cryptography.Rfc2898DeriveBytes($Passphrase, $Salt, $script:MahiPayloadIterations)
    try { return $kdf.GetBytes(64) } finally { $kdf.Dispose() }
}

function Protect-MahiPayload {
    param(
        [Parameter(Mandatory = $true)][byte[]]$Plain,
        [Parameter(Mandatory = $true)][string]$Passphrase
    )
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    $salt = New-Object byte[] 16
    $rng.GetBytes($salt)
    $iv = New-Object byte[] 16
    $rng.GetBytes($iv)
    $rng.Dispose()

    $derived = Get-MahiPayloadKeys -Passphrase $Passphrase -Salt $salt
    $aesKey = New-Object byte[] 32
    $macKey = New-Object byte[] 32
    [Array]::Copy($derived, 0, $aesKey, 0, 32)
    [Array]::Copy($derived, 32, $macKey, 0, 32)

    $aes = [Security.Cryptography.Aes]::Create()
    $aes.Key = $aesKey
    $aes.IV = $iv
    $aes.Mode = [Security.Cryptography.CipherMode]::CBC
    $aes.Padding = [Security.Cryptography.PaddingMode]::PKCS7
    $enc = $aes.CreateEncryptor()
    try {
        $cipher = $enc.TransformFinalBlock($Plain, 0, $Plain.Length)
    } finally {
        $enc.Dispose()
        $aes.Dispose()
    }

    $header = [Text.Encoding]::ASCII.GetBytes($script:MahiPayloadMagic)
    $body = New-Object byte[] (40 + $cipher.Length)
    [Array]::Copy($header, 0, $body, 0, 8)
    [Array]::Copy($salt, 0, $body, 8, 16)
    [Array]::Copy($iv, 0, $body, 24, 16)
    [Array]::Copy($cipher, 0, $body, 40, $cipher.Length)

    $hmac = New-Object Security.Cryptography.HMACSHA256 -ArgumentList (, $macKey)
    try { $tag = $hmac.ComputeHash($body) } finally { $hmac.Dispose() }

    $out = New-Object byte[] ($body.Length + 32)
    [Array]::Copy($body, 0, $out, 0, $body.Length)
    [Array]::Copy($tag, 0, $out, $body.Length, 32)
    return ,$out
}

function Open-MahiPayload {
    param(
        [Parameter(Mandatory = $true)][byte[]]$Blob,
        [Parameter(Mandatory = $true)][string]$Passphrase
    )
    if ($Blob.Length -lt 72) { throw 'payload blob is too short to hold a MAHIPAY1 header' }
    if ([Text.Encoding]::ASCII.GetString($Blob, 0, 8) -ne $script:MahiPayloadMagic) {
        throw 'payload blob is not MAHIPAY1 - wrong file or an older build'
    }

    $salt = New-Object byte[] 16
    $iv = New-Object byte[] 16
    [Array]::Copy($Blob, 8, $salt, 0, 16)
    [Array]::Copy($Blob, 24, $iv, 0, 16)

    $bodyLen = $Blob.Length - 32
    $body = New-Object byte[] $bodyLen
    [Array]::Copy($Blob, 0, $body, 0, $bodyLen)
    $tag = New-Object byte[] 32
    [Array]::Copy($Blob, $bodyLen, $tag, 0, 32)

    $derived = Get-MahiPayloadKeys -Passphrase $Passphrase -Salt $salt
    $aesKey = New-Object byte[] 32
    $macKey = New-Object byte[] 32
    [Array]::Copy($derived, 0, $aesKey, 0, 32)
    [Array]::Copy($derived, 32, $macKey, 0, 32)

    $hmac = New-Object Security.Cryptography.HMACSHA256 -ArgumentList (, $macKey)
    try { $check = $hmac.ComputeHash($body) } finally { $hmac.Dispose() }

    $diff = 0
    for ($i = 0; $i -lt 32; $i++) { $diff = $diff -bxor ([int]$check[$i] -bxor [int]$tag[$i]) }
    if ($diff -ne 0) {
        throw 'payload HMAC failed - wrong passphrase or a tampered archive'
    }

    $cipher = New-Object byte[] ($bodyLen - 40)
    [Array]::Copy($Blob, 40, $cipher, 0, $cipher.Length)

    $aes = [Security.Cryptography.Aes]::Create()
    $aes.Key = $aesKey
    $aes.IV = $iv
    $aes.Mode = [Security.Cryptography.CipherMode]::CBC
    $aes.Padding = [Security.Cryptography.PaddingMode]::PKCS7
    $dec = $aes.CreateDecryptor()
    try {
        $plain = $dec.TransformFinalBlock($cipher, 0, $cipher.Length)
    } finally {
        $dec.Dispose()
        $aes.Dispose()
    }
    return ,$plain
}
