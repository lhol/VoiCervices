param(
    [string]$SecurityEnvPath = "",
    [string]$PrivateKeyPath = "",
    [string]$PublicKeyPath = "",
    [switch]$RotateKey
)

$ErrorActionPreference = "Stop"

function Read-Secret([string]$Prompt) {
    $secure = Read-Host $Prompt -AsSecureString
    $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
}

function Read-Value([string]$Prompt, [string]$Default = "") {
    $value = Read-Host "$Prompt [$Default]"
    if ([string]::IsNullOrWhiteSpace($value)) { return $Default }
    return $value
}

$defaultSettings = Join-Path $env:LOCALAPPDATA "CohearMailTransfer"
if ([string]::IsNullOrWhiteSpace($SecurityEnvPath)) { $SecurityEnvPath = Join-Path $defaultSettings "CohearMailTransfer.security.env" }
if ([string]::IsNullOrWhiteSpace($PrivateKeyPath)) { $PrivateKeyPath = Join-Path $defaultSettings "private-key.pem" }
if ([string]::IsNullOrWhiteSpace($PublicKeyPath)) { $PublicKeyPath = Join-Path $defaultSettings "private-key-public.pem" }

if (!(Test-Path $SecurityEnvPath)) { throw "Security ENV nicht gefunden: $SecurityEnvPath" }

$values = [ordered]@{}
foreach ($line in Get-Content $SecurityEnvPath) {
    $trimmed = $line.Trim()
    if ([string]::IsNullOrWhiteSpace($trimmed) -or $trimmed.StartsWith("#") -or -not $trimmed.Contains("=")) { continue }
    $index = $trimmed.IndexOf("=")
    $values[$trimmed.Substring(0, $index)] = $trimmed.Substring($index + 1)
}

$defaultUser = if ($values.Contains("MAIL_USERNAME")) { [string]$values["MAIL_USERNAME"] } else { "" }
$mailUsername = Read-Value "MAIL_USERNAME" $defaultUser
$mailPassword = Read-Secret "Neues MAIL_PASSWORD"

if ($RotateKey -or -not (Test-Path $PrivateKeyPath)) {
    New-Item -ItemType Directory -Force -Path (Split-Path $PrivateKeyPath -Parent) | Out-Null
    $newRsa = [System.Security.Cryptography.RSA]::Create(4096)
    [IO.File]::WriteAllText($PrivateKeyPath, $newRsa.ExportPkcs8PrivateKeyPem())
    [IO.File]::WriteAllText($PublicKeyPath, $newRsa.ExportSubjectPublicKeyInfoPem())
    $newRsa.Dispose()
} elseif (-not (Test-Path $PublicKeyPath)) {
    $fromPrivate = [System.Security.Cryptography.RSA]::Create()
    $fromPrivate.ImportFromPem([IO.File]::ReadAllText($PrivateKeyPath))
    [IO.File]::WriteAllText($PublicKeyPath, $fromPrivate.ExportSubjectPublicKeyInfoPem())
    $fromPrivate.Dispose()
}

$publicRsa = [System.Security.Cryptography.RSA]::Create()
$publicRsa.ImportFromPem([IO.File]::ReadAllText($PublicKeyPath))
$passwordBytes = [Text.Encoding]::UTF8.GetBytes($mailPassword)
$cipher = $publicRsa.Encrypt($passwordBytes, [System.Security.Cryptography.RSAEncryptionPadding]::OaepSHA256)
$publicRsa.Dispose()
$encryptedPassword = "RSA4096:" + [Convert]::ToBase64String($cipher)

$values["MAIL_USERNAME"] = $mailUsername
$values["MAIL_PASSWORD"] = $encryptedPassword

$lines = @()
foreach ($key in $values.Keys) { $lines += "$key=$($values[$key])" }
$lines | Set-Content -Encoding ascii -Path $SecurityEnvPath

Write-Host "Secrets wurden neu verschlüsselt: $SecurityEnvPath"
Write-Host "Public Key: $PublicKeyPath"
