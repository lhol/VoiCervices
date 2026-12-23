param()

$ErrorActionPreference = "Stop"
$root = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path

function Read-Value([string]$Prompt, [string]$Default = "") {
    $value = Read-Host "$Prompt [$Default]"
    if ([string]::IsNullOrWhiteSpace($value)) { return $Default }
    return $value
}

function Read-Secret([string]$Prompt) {
    $secure = Read-Host $Prompt -AsSecureString
    $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
}

function Ensure-Nssm([string]$SettingsDirectory) {
    $nssmDir = Join-Path $SettingsDirectory "tools\nssm"
    New-Item -ItemType Directory -Force -Path $nssmDir | Out-Null
    $nssmExe = Join-Path $nssmDir "nssm.exe"

    $existing = Get-Command nssm.exe -ErrorAction SilentlyContinue
    if ($existing) { return $existing.Source }
    if (Test-Path $nssmExe) { return $nssmExe }

    if (Get-Command winget -ErrorAction SilentlyContinue) {
        winget install --exact --id NSSM.NSSM --accept-package-agreements --accept-source-agreements
        $existing = Get-Command nssm.exe -ErrorAction SilentlyContinue
        if ($existing) { return $existing.Source }
    }

    $zip = Join-Path $env:TEMP "nssm-2.24.zip"
    $extract = Join-Path $env:TEMP "nssm-install"
    if (Test-Path $extract) { Remove-Item -Recurse -Force $extract }
    Invoke-WebRequest -Uri "https://nssm.cc/release/nssm-2.24.zip" -OutFile $zip
    Expand-Archive -Path $zip -DestinationPath $extract -Force
    $binary = Get-ChildItem -Path $extract -Recurse -File -Filter nssm.exe |
        Where-Object { $_.FullName -match "\\win64\\" } |
        Select-Object -First 1
    if (-not $binary) { throw "NSSM-Download enthält keine win64/nssm.exe." }
    Copy-Item $binary.FullName $nssmExe -Force
    return $nssmExe
}

function Test-DotNet8Runtime {
    $dotnet = Get-Command dotnet -ErrorAction SilentlyContinue
    if (-not $dotnet) { return $false }
    $runtimes = & $dotnet.Source --list-runtimes 2>$null
    return [bool]($runtimes | Where-Object { $_ -match '^Microsoft\.NETCore\.App 8\.' })
}

if (-not (Test-DotNet8Runtime)) {
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        winget install --id Microsoft.DotNet.Runtime.8 --exact --accept-package-agreements --accept-source-agreements
        $machinePath = [Environment]::GetEnvironmentVariable("Path", "Machine")
        $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
        $env:Path = ($machinePath, $userPath, "$env:ProgramFiles\dotnet") -join ";"
    } else {
        $dotnetInstall = Join-Path $env:TEMP "dotnet-install.ps1"
        Invoke-WebRequest -Uri "https://dot.net/v1/dotnet-install.ps1" -OutFile $dotnetInstall
        & $dotnetInstall -Channel 8.0 -Runtime dotnet -InstallDir (Join-Path $env:LOCALAPPDATA "Microsoft\dotnet")
        $env:DOTNET_ROOT = Join-Path $env:LOCALAPPDATA "Microsoft\dotnet"
        $env:Path = "$env:DOTNET_ROOT;$env:Path"
    }
}
if (-not (Test-DotNet8Runtime)) {
    throw "Die .NET 8 Runtime konnte nicht installiert oder erkannt werden."
}
foreach ($dependency in @(
    @{Name="git"; Id="Git.Git"},
    @{Name="cmake"; Id="Kitware.CMake"},
    @{Name="python"; Id="Python.Python.3.12"}
)) {
    if (-not (Get-Command $dependency.Name -ErrorAction SilentlyContinue) -and (Get-Command winget -ErrorAction SilentlyContinue)) {
        winget install --id $dependency.Id --exact --accept-package-agreements --accept-source-agreements
    }
}

$defaultSettings = Join-Path $env:LOCALAPPDATA "CohearMailTransfer"
$settingsDir = Read-Value "Installationspfad für ENV und RSA-Key" $defaultSettings
New-Item -ItemType Directory -Force -Path $settingsDir | Out-Null
$privateKey = Join-Path $settingsDir "private-key.pem"
$publicKey = Join-Path $settingsDir "private-key-public.pem"
$securityEnv = Join-Path $settingsDir "CohearMailTransfer.security.env"
$mainEnv = Join-Path $settingsDir "CohearMailTranscriber.env"

Write-Host "Installationsart:"
Write-Host "  1) Windows Scheduled Task"
Write-Host "  2) Windows Service"
Write-Host "  3) Autostart (.exe)"
$mode = Read-Value "Auswahl (1-3)" "1"

if ($mode -eq "2") {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
        Start-Process -FilePath "powershell.exe" -ArgumentList $arguments -Verb RunAs -Wait
        exit
    }

    $defaultUser = if ($env:USERDOMAIN) { "$env:USERDOMAIN\$env:USERNAME" } else { $env:USERNAME }
    $serviceAccountChoice = Read-Value "Service-Konto (current/local-system/custom)" "current"
    $serviceAccount = "LocalSystem"
    $servicePassword = ""
    if ($serviceAccountChoice -eq "current") {
        $serviceAccount = $defaultUser
        $servicePassword = Read-Secret "Passwort für $serviceAccount"
    } elseif ($serviceAccountChoice -eq "custom") {
        $serviceAccount = Read-Value "Windows-Benutzer (DOMAIN\User)" ""
        if ([string]::IsNullOrWhiteSpace($serviceAccount)) { throw "Für ein eigenes Service-Konto muss ein Benutzer angegeben werden." }
        $servicePassword = Read-Secret "Passwort für $serviceAccount"
    }
}

$imapHost = Read-Value "IMAP Host" "imap.example.org"
$imapPort = Read-Value "IMAP Port" "993"
$smtpHost = Read-Value "SMTP Host" $imapHost
$smtpPort = Read-Value "SMTP Port" "465"
$smtpSecurityDefault = if ($smtpPort -eq "587") { "StartTls" } else { "SslOnConnect" }
$smtpSecurity = Read-Value "SMTP TLS-Modus (SslOnConnect, StartTls, StartTlsWhenAvailable, Auto, None)" $smtpSecurityDefault
$validSmtpSecurity = @("SslOnConnect", "StartTls", "StartTlsWhenAvailable", "Auto", "None", "STARTTLS")
if ($smtpSecurity -notin $validSmtpSecurity) {
    throw "Ungültiger SMTP TLS-Modus: $smtpSecurity"
}
if ($smtpSecurity -eq "STARTTLS") { $smtpSecurity = "StartTls" }
$username = Read-Value "Mail Benutzername" ""
$password = Read-Secret "Mail Passwort"
$mailFrom = Read-Value "MAIL_FROM" $username
$allowedSenderList = Read-Value "Zulässige FROM-Absender (komma-/semikolon-getrennt, leer = alle)" ""
$keyword = Read-Value "Erforderliches Keyword am Betreffanfang (leer = keines)" ""
$returnTo = Read-Value "Rückantwort (From, ReplyTo, Address)" "ReplyTo"
if ($returnTo -notin @("From","ReplyTo","Address","Static")) { throw "Ungültiger RETURN_TO-Wert: $returnTo" }
$returnToAddress = ""
if ($returnTo -in @("Address","Static")) { $returnToAddress = Read-Value "Statische Rückantwortadresse" "" }
$modelName = Read-Value "Cohear Modell (nano oder 2b)" "nano"
if ($modelName -eq "nano") { $modelPath = Join-Path $settingsDir "run\models\cohere-transcribe-2.0-nano" }
elseif ($modelName -eq "2b") { $modelPath = Join-Path $settingsDir "run\models\cohere-transcribe-2.0" }
else { throw "Ungültiges Modell: $modelName" }
if ($modelName -eq "nano") {
    $modelFolder = "cohere-transcribe-2.0-nano"
} else {
    $modelFolder = "cohere-transcribe-2.0"
}

function Test-CohearModel([string]$Directory) {
    return (Test-Path (Join-Path $Directory "config.json")) -and
        ((Test-Path (Join-Path $Directory "model.safetensors")) -or (Test-Path (Join-Path $Directory "model.safetensors.index.json")))
}

function Find-ExistingCohearModel([string]$Name) {
    if ($Name -eq "nano") {
        $repoName = "cohere-transcribe-2.0-nano"
        $knownModelPath = "B:\dev\Cohere-models\nano"
    } else {
        $repoName = "cohere-transcribe-2.0"
        $knownModelPath = "B:\dev\Cohere-models\2b"
    }
    if ($env:HF_HUB_CACHE) {
        $cacheRoot = $env:HF_HUB_CACHE
    } else {
        $cacheRoot = Join-Path $env:USERPROFILE ".cache\huggingface\hub"
    }
    $candidates = @(
        (Join-Path $settingsDir "models\$repoName"),
        (Join-Path $cacheRoot "models--CohereLabs--$repoName"),
        (Join-Path $env:USERPROFILE ".cache\huggingface\hub\models--CohereLabs--$repoName"),
        (Join-Path $env:LOCALAPPDATA "Cohear\models\$repoName"),
        (Join-Path $env:ProgramData "Cohear\models\$repoName"),
        $knownModelPath
    )
    foreach ($candidate in $candidates) {
        if ([string]::IsNullOrWhiteSpace($candidate)) { continue }
        if (Test-CohearModel $candidate) { return [IO.Path]::GetFullPath($candidate) }
        $snapshots = Join-Path $candidate "snapshots"
        if (Test-Path $snapshots) {
            foreach ($snapshot in Get-ChildItem $snapshots -Directory -ErrorAction SilentlyContinue) {
                if (Test-CohearModel $snapshot.FullName) { return $snapshot.FullName }
            }
        }
    }
    return $null
}

$modelSource = Find-ExistingCohearModel $modelName
if ($modelSource) {
    Write-Host "Vorhandene Modelldaten gefunden: $modelSource"
    $modelAction = Read-Value "Vorhandene Daten verlinken oder kopieren? (link/copy)" "link"
    New-Item -ItemType Directory -Force -Path (Split-Path $modelPath -Parent) | Out-Null
    if ($modelAction -eq "copy") {
        New-Item -ItemType Directory -Force -Path $modelPath | Out-Null
        Copy-Item -Path (Join-Path $modelSource "*") -Destination $modelPath -Recurse -Force
    } else {
        New-Item -ItemType Junction -Path $modelPath -Target $modelSource -Force | Out-Null
    }
} else {
    $centralModels = Read-Value "Keine Modelldaten gefunden. Zentral speichern und verlinken? (yes/no)" "yes"
    if ($centralModels -in @("yes","y")) {
        $centralModelRoot = Read-Value "Zentraler Modellordner" (Join-Path $settingsDir "models")
        New-Item -ItemType Directory -Force -Path $centralModelRoot | Out-Null
        $centralModelPath = Join-Path $centralModelRoot $modelFolder
        New-Item -ItemType Directory -Force -Path $centralModelPath | Out-Null
        New-Item -ItemType Directory -Force -Path (Split-Path $modelPath -Parent) | Out-Null
        New-Item -ItemType Junction -Path $modelPath -Target $centralModelPath -Force | Out-Null
        $modelPath = $centralModelPath
    }
}
$cohearVariant = Read-Value "Cohear Variante (cpu oder cuda13)" "cpu"
if ($cohearVariant -notin @("cpu","cuda13")) { throw "Ungültige Cohear-Variante: $cohearVariant" }
$cohearBinary = Join-Path $settingsDir "run\cohear\x64-$cohearVariant\cohear.exe"
$ffmpegBinary = Join-Path $settingsDir "run\ffmpeg\ffmpeg.exe"
$workDir = Read-Value "Arbeitsverzeichnis" (Join-Path $settingsDir "work")
$stateFile = Read-Value "State-Datei" (Join-Path $settingsDir "state.json")
$pollMinutes = [int](Read-Value "Abfrageintervall in Minuten" "23")
$originalAction = Read-Value "Nach Versand Originalmail: read oder delete" "read"
$scheduleDays = Read-Value "Tage (Mon-Fri,Sat; Hilfe: MON-FRI=Werktage, SAT=Samstag)" "Mon-Fri,Sat"
$weekdayStart = Read-Value "Werktagsfenster von" "05:00"
$weekdayEnd = Read-Value "Werktagsfenster bis" "22:00"
$satStart = Read-Value "Samstagsfenster von" "05:00"
$satEnd = Read-Value "Samstagsfenster bis" "17:00"

if (-not (Test-Path $privateKey)) {
    $rsa = [System.Security.Cryptography.RSA]::Create(4096)
    [IO.File]::WriteAllText($privateKey, $rsa.ExportPkcs8PrivateKeyPem())
    [IO.File]::WriteAllText($publicKey, $rsa.ExportSubjectPublicKeyInfoPem())
    $rsa.Dispose()
}

$rsa = [System.Security.Cryptography.RSA]::Create()
$rsa.ImportFromPem([IO.File]::ReadAllText($privateKey))
if (-not (Test-Path $publicKey)) {
    [IO.File]::WriteAllText($publicKey, $rsa.ExportSubjectPublicKeyInfoPem())
}
$passwordBytes = [Text.Encoding]::UTF8.GetBytes($password)
$cipher = $rsa.Encrypt($passwordBytes, [System.Security.Cryptography.RSAEncryptionPadding]::OaepSHA256)
$rsa.Dispose()
$encryptedPassword = "RSA4096:" + [Convert]::ToBase64String($cipher)

@(
    "MAIL_USERNAME=$username",
    "MAIL_PASSWORD=$encryptedPassword"
) | Set-Content -Encoding ascii -Path $securityEnv

@(
    "BASEDIR=$settingsDir",
    "REPO_BASEDIR=$root",
    "COHEAR_SECURITY_PRIVATE_KEY_PATH=$privateKey",
    "COHEAR_SECURITY_ENV_FILE=$securityEnv",
    "IMAP_HOST=$imapHost",
    "IMAP_PORT=$imapPort",
    "IMAP_SECURITY=SslOnConnect",
    "IMAP_FOLDER=INBOX",
    "SMTP_HOST=$smtpHost",
    "SMTP_PORT=$smtpPort",
    "SMTP_SECURITY=$smtpSecurity",
    "MAIL_FROM=$mailFrom",
    "MAIL_FROM_NAME=Audio-Transkription",
    "ALLOWED_SENDER_LIST=$allowedSenderList",
    "KEYWORD=$keyword",
    "RETURN_TO=$returnTo",
    "RETURN_TO_ADDRESS=$returnToAddress",
    "COHEAR_BINARY_WINDOWS=$cohearBinary",
    "COHEAR_MODEL_PATH_WINDOWS=$modelPath",
    "FFMPEG_BINARY_WINDOWS=$ffmpegBinary",
    "WORK_DIR_WINDOWS=$workDir",
    "STATE_FILE_WINDOWS=$stateFile",
    "POLL_MINUTES=$pollMinutes",
    "ORIGINAL_MAIL_ACTION=$originalAction",
    "SCHEDULE_DAYS=$scheduleDays",
    "SCHEDULE_WEEKDAY_START=$weekdayStart",
    "SCHEDULE_WEEKDAY_END=$weekdayEnd",
    "SCHEDULE_SATURDAY_START=$satStart",
    "SCHEDULE_SATURDAY_END=$satEnd",
    "ONLY_UNREAD=true"
) | Set-Content -Encoding ascii -Path $mainEnv

& (Join-Path $root "scripts\setup-ffmpeg-windows.ps1") -TargetDir (Join-Path $settingsDir "run\ffmpeg")
$cohearProject = Join-Path $root "..\VoiceContainer\cohear-visual-studio"
& (Join-Path $cohearProject "scripts\build-and-stage.ps1") -Variant $cohearVariant -Architecture x64 -TargetDir (Join-Path $settingsDir "run\cohear\x64-$cohearVariant")
if (-not $modelSource) {
    & (Join-Path $cohearProject "scripts\download-model.ps1") -Model $modelName -TargetDir $modelPath
} else {
    Write-Host "Lokaler Modellordner verwendet vorhandene Daten: $modelPath"
}
Copy-Item (Join-Path $root "scripts\setup-ffmpeg-windows.ps1") (Join-Path $settingsDir "setup-ffmpeg-windows.ps1") -Force
@"
param(
    [ValidateSet("all","cohear","ffmpeg","nvvm","nssm","dotnet","model")][string]`$Component = "all"
)
function Import-CohearEnv([string]`$Path) {
    foreach (`$line in Get-Content `$Path) {
        `$line = `$line.Trim()
        if (`$line -and -not `$line.StartsWith("#") -and `$line.Contains("=")) {
            `$index = `$line.IndexOf("=")
            [Environment]::SetEnvironmentVariable(`$line.Substring(0, `$index), `$line.Substring(`$index + 1), "Process")
        }
    }
}
`$mainEnv = Join-Path `$PSScriptRoot "CohearMailTranscriber.env"
Import-CohearEnv `$mainEnv
`$settingsDir = `$PSScriptRoot
`$repoBase = [Environment]::GetEnvironmentVariable("REPO_BASEDIR", "Process")

if (`$Component -in @("all","ffmpeg")) {
    & (Join-Path `$settingsDir "setup-ffmpeg-windows.ps1") -TargetDir (Join-Path `$settingsDir "run\ffmpeg")
}
if (`$Component -in @("all","dotnet")) {
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        winget install --id Microsoft.DotNet.Runtime.8 --exact --accept-package-agreements --accept-source-agreements
    } else {
        Write-Warning "winget nicht verfügbar. Bitte .NET Runtime 8 manuell installieren."
    }
}
if (`$Component -in @("all","nssm")) {
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        winget install --id NSSM.NSSM --exact --accept-package-agreements --accept-source-agreements
    } else {
        Write-Warning "winget nicht verfügbar. Bitte NSSM manuell installieren."
    }
}
if (`$Component -in @("all","cohear","model","nvvm")) {
    if (-not [string]::IsNullOrWhiteSpace(`$repoBase) -and (Test-Path (Join-Path `$repoBase "scripts\update-dependencies.ps1"))) {
        & (Join-Path `$repoBase "scripts\update-dependencies.ps1") -Component `$Component -SettingsDir `$settingsDir
    } else {
        throw "Komponente '`$Component' benötigt die Build-Sourcen (REPO_BASEDIR). Portable-only unterstützt hierfür kein Update."
    }
}
"@ | Set-Content -Encoding utf8 -Path (Join-Path $settingsDir "update-dependencies.ps1")
Copy-Item (Join-Path $root "scripts\rotate-secrets.ps1") (Join-Path $settingsDir "rotate-secrets-core.ps1") -Force
@"
param([switch]`$RotateKey)
function Import-CohearEnv([string]`$Path) {
    foreach (`$line in Get-Content `$Path) {
        `$line = `$line.Trim()
        if (`$line -and -not `$line.StartsWith("#") -and `$line.Contains("=")) {
            `$index = `$line.IndexOf("=")
            [Environment]::SetEnvironmentVariable(`$line.Substring(0, `$index), `$line.Substring(`$index + 1), "Process")
        }
    }
}
function Resolve-CohearPath([string]`$Path, [string]`$BaseDir) {
    if ([string]::IsNullOrWhiteSpace(`$Path)) { return `$Path }
    if ([IO.Path]::IsPathRooted(`$Path)) { return `$Path }
    return [IO.Path]::GetFullPath((Join-Path `$BaseDir `$Path))
}
`$mainEnv = Join-Path `$PSScriptRoot "CohearMailTranscriber.env"
Import-CohearEnv `$mainEnv
`$baseDir = [Environment]::GetEnvironmentVariable("BASEDIR", "Process")
if ([string]::IsNullOrWhiteSpace(`$baseDir)) { `$baseDir = `$PSScriptRoot }
`$securityEnvPath = Resolve-CohearPath ([Environment]::GetEnvironmentVariable("COHEAR_SECURITY_ENV_FILE", "Process")) `$baseDir
if ([string]::IsNullOrWhiteSpace(`$securityEnvPath)) { `$securityEnvPath = Join-Path `$PSScriptRoot "CohearMailTransfer.security.env" }
`$privateKeyPath = Resolve-CohearPath ([Environment]::GetEnvironmentVariable("COHEAR_SECURITY_PRIVATE_KEY_PATH", "Process")) `$baseDir
if ([string]::IsNullOrWhiteSpace(`$privateKeyPath)) { `$privateKeyPath = Join-Path `$PSScriptRoot "private-key.pem" }
`$publicKeyPath = Join-Path `$PSScriptRoot "private-key-public.pem"
`$coreScript = Join-Path `$PSScriptRoot "rotate-secrets-core.ps1"
& `$coreScript -SecurityEnvPath `$securityEnvPath -PrivateKeyPath `$privateKeyPath -PublicKeyPath `$publicKeyPath -RotateKey:`$RotateKey
"@ | Set-Content -Encoding utf8 -Path (Join-Path $settingsDir "rotate-secrets.ps1")
@"
param([switch]`$InstallMissing)
`$ErrorActionPreference = "Stop"
`$installDir = `$PSScriptRoot
Write-Host "Portable-Ordner erkannt: `$installDir"

`$mainEnv = Join-Path `$installDir "CohearMailTranscriber.env"
`$securityEnvLocal = Join-Path `$installDir "CohearMailTransfer.security.env"
`$privateKeyLocal = Join-Path `$installDir "private-key.pem"
`$publicKeyLocal = Join-Path `$installDir "private-key-public.pem"
`$rotateCore = Join-Path `$installDir "rotate-secrets-core.ps1"

function Get-EnvValue([string]`$Path, [string]`$Name) {
    if (-not (Test-Path `$Path)) { return `$null }
    foreach (`$line in Get-Content `$Path) {
        `$trimmed = `$line.Trim()
        if ([string]::IsNullOrWhiteSpace(`$trimmed) -or `$trimmed.StartsWith('#') -or -not `$trimmed.Contains('=')) { continue }
        `$idx = `$trimmed.IndexOf('=')
        if (`$trimmed.Substring(0, `$idx) -eq `$Name) { return `$trimmed.Substring(`$idx + 1) }
    }
    return `$null
}

function Set-EnvValue([string]`$Path, [string]`$Name, [string]`$Value) {
    `$lines = @()
    if (Test-Path `$Path) { `$lines = Get-Content `$Path }
    `$updated = `$false
    for (`$i = 0; `$i -lt `$lines.Count; `$i++) {
        `$trimmed = `$lines[`$i].Trim()
        if ([string]::IsNullOrWhiteSpace(`$trimmed) -or `$trimmed.StartsWith('#') -or -not `$trimmed.Contains('=')) { continue }
        `$idx = `$trimmed.IndexOf('=')
        if (`$trimmed.Substring(0, `$idx) -eq `$Name) {
            `$lines[`$i] = "`$Name=`$Value"
            `$updated = `$true
        }
    }
    if (-not `$updated) { `$lines += "`$Name=`$Value" }
    `$lines | Set-Content -Encoding ascii -Path `$Path
}

if (-not (Test-Path `$mainEnv)) { throw "Fehlt: `$mainEnv" }
if (-not (Test-Path `$rotateCore)) { throw "Fehlt: `$rotateCore" }

`$cohearVariant = "cpu"
`$existingCohear = Get-EnvValue -Path `$mainEnv -Name "COHEAR_BINARY_WINDOWS"
if (`$existingCohear -match 'x64-(cpu|cuda13)\\cohear\.exe') { `$cohearVariant = `$matches[1] }
`$existingModel = Get-EnvValue -Path `$mainEnv -Name "COHEAR_MODEL_PATH_WINDOWS"
`$modelFolder = if (`$existingModel -and `$existingModel.ToLowerInvariant().Contains("cohere-transcribe-2.0-nano")) { "cohere-transcribe-2.0-nano" } else { "cohere-transcribe-2.0" }
`$cohearBinaryLocal = Join-Path `$installDir "run\cohear\x64-`$cohearVariant\cohear.exe"
`$ffmpegLocal = Join-Path `$installDir "run\ffmpeg\ffmpeg.exe"
`$workLocal = Join-Path `$installDir "work"
`$stateLocal = Join-Path `$installDir "state.json"

Set-EnvValue -Path `$mainEnv -Name "COHEAR_SECURITY_PRIVATE_KEY_PATH" -Value `$privateKeyLocal
Set-EnvValue -Path `$mainEnv -Name "COHEAR_SECURITY_ENV_FILE" -Value `$securityEnvLocal
Set-EnvValue -Path `$mainEnv -Name "BASEDIR" -Value `$installDir
Set-EnvValue -Path `$mainEnv -Name "COHEAR_BINARY_WINDOWS" -Value `$cohearBinaryLocal
Set-EnvValue -Path `$mainEnv -Name "COHEAR_MODEL_PATH_WINDOWS" -Value (Join-Path `$installDir "run\models\`$modelFolder")
Set-EnvValue -Path `$mainEnv -Name "FFMPEG_BINARY_WINDOWS" -Value `$ffmpegLocal
Set-EnvValue -Path `$mainEnv -Name "WORK_DIR_WINDOWS" -Value `$workLocal
Set-EnvValue -Path `$mainEnv -Name "STATE_FILE_WINDOWS" -Value `$stateLocal
New-Item -ItemType Directory -Force -Path `$workLocal | Out-Null

if (-not (Test-Path `$securityEnvLocal)) {
    "MAIL_USERNAME=`nMAIL_PASSWORD=" | Set-Content -Encoding ascii -Path `$securityEnvLocal
}
`$needsSecretSetup = [string]::IsNullOrWhiteSpace((Get-EnvValue -Path `$securityEnvLocal -Name "MAIL_PASSWORD"))
if (`$needsSecretSetup) {
    Write-Host "MAIL-Secrets fehlen oder sind leer. Starte Secret-Rotation..."
    & `$rotateCore -SecurityEnvPath `$securityEnvLocal -PrivateKeyPath `$privateKeyLocal -PublicKeyPath `$publicKeyLocal -RotateKey:(-not (Test-Path `$privateKeyLocal))
}

function Test-DotNet8Runtime {
    `$dotnet = Get-Command dotnet -ErrorAction SilentlyContinue
    if (-not `$dotnet) { return `$false }
    `$runtimes = & `$dotnet.Source --list-runtimes 2>`$null
    return [bool](`$runtimes | Where-Object { `$_ -match '^Microsoft\.NETCore\.App 8\.' })
}

`$ffmpegPresent = (Test-Path `$ffmpegLocal -PathType Leaf) -or [bool](Get-Command ffmpeg -ErrorAction SilentlyContinue)
`$deps = @(
    @{ Name = "dotnet8-runtime"; Present = (Test-DotNet8Runtime); WingetId = "Microsoft.DotNet.Runtime.8" },
    @{ Name = "docker"; Present = [bool](Get-Command docker -ErrorAction SilentlyContinue); WingetId = "Docker.DockerDesktop" },
    @{ Name = "ffmpeg"; Present = `$ffmpegPresent; WingetId = "Gyan.FFmpeg" }
)

`$winget = Get-Command winget -ErrorAction SilentlyContinue
foreach (`$dep in `$deps) {
    `$depStatus = if (`$dep.Present) { "OK" } else { "FEHLT" }
    Write-Host ("Abhängigkeit {0}: {1}" -f `$dep.Name, `$depStatus)
    if (-not `$dep.Present) {
        `$installNow = `$InstallMissing
        if (-not `$installNow) {
            `$answer = Read-Host "Fehlende Abhängigkeit `$(`$dep.Name`) installieren? (yes/no) [no]"
            `$installNow = `$answer -in @("yes","y","ja","j")
        }
        if (`$installNow) {
            if (-not `$winget) { Write-Warning "winget nicht verfügbar. Überspringe `$(`$dep.Name`)."; continue }
            winget install --id `$dep.WingetId --exact --accept-package-agreements --accept-source-agreements
        }
    }
}

Write-Host "Portable-Setup abgeschlossen."
Write-Host "Main ENV: `$mainEnv"
Write-Host "Security ENV: `$securityEnvLocal"
"@ | Set-Content -Encoding utf8 -Path (Join-Path $settingsDir "PreparePortable.ps1")

& (Join-Path $root "scripts\publish-windows-x64.ps1")
New-Item -ItemType Directory -Force -Path (Join-Path $settingsDir "run\app") | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $settingsDir "src") | Out-Null
Remove-Item -Recurse -Force -ErrorAction SilentlyContinue (Join-Path $settingsDir "run\app\windows-x64")
Remove-Item -Recurse -Force -ErrorAction SilentlyContinue (Join-Path $settingsDir "run\app\linux-x64")
Remove-Item -Recurse -Force -ErrorAction SilentlyContinue (Join-Path $settingsDir "src\CohearMailTranscriber")
Copy-Item (Join-Path $root "compose.yaml") (Join-Path $settingsDir "compose.yaml") -Force
Copy-Item (Join-Path $root "compose.gpu.yaml") (Join-Path $settingsDir "compose.gpu.yaml") -Force
Copy-Item (Join-Path $root "Dockerfile") (Join-Path $settingsDir "Dockerfile") -Force
Copy-Item (Join-Path $root "src\CohearMailTranscriber") (Join-Path $settingsDir "src\CohearMailTranscriber") -Recurse -Force
Copy-Item (Join-Path $root "publish\windows-x64") (Join-Path $settingsDir "run\app\windows-x64") -Recurse -Force
if (Test-Path (Join-Path $root "publish\linux-x64\CohearMailTranscriber.dll")) {
    Copy-Item (Join-Path $root "publish\linux-x64") (Join-Path $settingsDir "run\app\linux-x64") -Recurse -Force
} else {
    $linuxAppDir = Join-Path $settingsDir "run\app\linux-x64"
    New-Item -ItemType Directory -Force -Path $linuxAppDir | Out-Null
    $project = Join-Path $root "src\CohearMailTranscriber\CohearMailTranscriber.csproj"
    & dotnet publish $project -c Release -r linux-x64 --self-contained false -o $linuxAppDir
    if ($LASTEXITCODE -ne 0) { throw "Linux-x64 Publish für Portable-Install fehlgeschlagen." }
}

$runScript = Join-Path $settingsDir "Run.ps1"
$runOnceScript = Join-Path $settingsDir "RunOneTime.ps1"
$runAdminScript = Join-Path $settingsDir "RunAdmin.ps1"
$stopScript = Join-Path $settingsDir "Stop.ps1"

$loadEnvFunction = @'
function Import-CohearEnv([string]$Path) {
    foreach ($line in Get-Content $Path) {
        $line = $line.Trim()
        if ($line -and -not $line.StartsWith("#") -and $line.Contains("=")) {
            $index = $line.IndexOf("=")
            [Environment]::SetEnvironmentVariable($line.Substring(0, $index), $line.Substring($index + 1), "Process")
        }
    }
}
'@

$baseRun = @"
$loadEnvFunction
`$installDir = `$PSScriptRoot
`$mainEnv = Join-Path `$installDir "CohearMailTranscriber.env"
`$securityEnv = Join-Path `$installDir "CohearMailTransfer.security.env"
Import-CohearEnv `$mainEnv
Import-CohearEnv `$securityEnv
`$baseDir = [Environment]::GetEnvironmentVariable("BASEDIR", "Process")
if ([string]::IsNullOrWhiteSpace(`$baseDir)) { `$baseDir = `$installDir }
`$publishExe = Join-Path `$installDir "run\app\windows-x64\CohearMailTranscriber.exe"
"@

@"
$baseRun
& `$publishExe --mode daemon
"@ | Set-Content -Encoding utf8 -Path $runScript

@"
$baseRun
& `$publishExe --mode once
"@ | Set-Content -Encoding utf8 -Path $runOnceScript

@"
$baseRun
& `$publishExe --mode admin --admin-port 5080
"@ | Set-Content -Encoding utf8 -Path $runAdminScript

@"
`$installDir = `$PSScriptRoot
`$mainEnv = Join-Path `$installDir "CohearMailTranscriber.env"
$loadEnvFunction
Import-CohearEnv `$mainEnv
`$nssm = Join-Path `$installDir "tools\nssm\nssm.exe"
if (Test-Path `$nssm) { & `$nssm stop CohearMailTranscriber }
Stop-ScheduledTask -TaskName "CohearMailTranscriber-Daemon" -ErrorAction SilentlyContinue
Stop-ScheduledTask -TaskName "CohearMailTranscriber-Weekdays" -ErrorAction SilentlyContinue
Stop-ScheduledTask -TaskName "CohearMailTranscriber-Saturday" -ErrorAction SilentlyContinue
`$workDir = [Environment]::GetEnvironmentVariable("WORK_DIR_WINDOWS", "Process")
if ([string]::IsNullOrWhiteSpace(`$workDir)) { `$workDir = Join-Path `$installDir "work" }
`$dockerLogPid = Join-Path `$workDir "cohear-mail-docker-logger.pid"
if (Test-Path `$dockerLogPid) {
    `$loggerPid = Get-Content `$dockerLogPid -ErrorAction SilentlyContinue
    if (`$loggerPid -and (Get-Process -Id `$loggerPid -ErrorAction SilentlyContinue)) {
        Stop-Process -Id `$loggerPid -Force -ErrorAction SilentlyContinue
    }
    Remove-Item `$dockerLogPid -ErrorAction SilentlyContinue
}
Get-Process CohearMailTranscriber -ErrorAction SilentlyContinue | Stop-Process -Force
"@ | Set-Content -Encoding utf8 -Path $stopScript

$installServiceScript = Join-Path $settingsDir "InstallService.ps1"
$removeServiceScript = Join-Path $settingsDir "RemoveService.ps1"
$installTaskScript = Join-Path $settingsDir "InstallTask.ps1"
$removeTaskScript = Join-Path $settingsDir "RemoveTask.ps1"
$installTimedTaskScript = Join-Path $settingsDir "InstallTasksTimed.ps1"
$removeTimedTaskScript = Join-Path $settingsDir "RemoveTasksTimed.ps1"
$runDockerScript = Join-Path $settingsDir "RunDocker.ps1"
$removeDockerScript = Join-Path $settingsDir "RemoveDocker.ps1"

@"
#Requires -RunAsAdministrator
`$installDir = `$PSScriptRoot
`$mainEnv = Join-Path `$installDir "CohearMailTranscriber.env"
`$securityEnv = Join-Path `$installDir "CohearMailTransfer.security.env"
$loadEnvFunction
Import-CohearEnv `$mainEnv
`$baseDir = [Environment]::GetEnvironmentVariable("BASEDIR", "Process")
if ([string]::IsNullOrWhiteSpace(`$baseDir)) { `$baseDir = `$installDir }
`$publishExe = Join-Path `$installDir "run\app\windows-x64\CohearMailTranscriber.exe"
`$nssmPath = Join-Path `$installDir "tools\nssm\nssm.exe"
if (-not (Test-Path `$nssmPath)) { `$nssmPath = (Get-Command nssm.exe).Source }
& `$nssmPath install CohearMailTranscriber `$publishExe
& `$nssmPath set CohearMailTranscriber AppDirectory `$baseDir
& `$nssmPath set CohearMailTranscriber AppParameters "--mode daemon"
& `$nssmPath set CohearMailTranscriber Start SERVICE_AUTO_START
`$defaultUser = if (`$env:USERDOMAIN) { "`$env:USERDOMAIN\`$env:USERNAME" } else { `$env:USERNAME }
`$choice = Read-Host "Service-Konto (current/local-system/custom) [current]"
if ([string]::IsNullOrWhiteSpace(`$choice)) { `$choice = "current" }
if (`$choice -eq "local-system") {
    & `$nssmPath set CohearMailTranscriber ObjectName "LocalSystem"
} else {
    if (`$choice -eq "custom") {
        `$account = Read-Host "Windows-Benutzer (DOMAIN\User)"
        if ([string]::IsNullOrWhiteSpace(`$account)) { throw "Windows-Benutzer fehlt." }
    } else { `$account = `$defaultUser }
    `$passwordSecure = Read-Host "Passwort für `$account" -AsSecureString
    `$ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR(`$passwordSecure)
    try { `$password = [Runtime.InteropServices.Marshal]::PtrToStringBSTR(`$ptr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR(`$ptr) }
    & `$nssmPath set CohearMailTranscriber ObjectName `$account `$password
}
foreach (`$envPath in @("$mainEnv", "$securityEnv")) {
    foreach (`$line in Get-Content `$envPath) {
        `$line = `$line.Trim()
        if (`$line -and -not `$line.StartsWith("#") -and `$line.Contains("=")) {
            & `$nssmPath set CohearMailTranscriber AppEnvironmentExtra `$line
        }
    }
}
& `$nssmPath start CohearMailTranscriber
"@ | Set-Content -Encoding utf8 -Path $installServiceScript

@"
#Requires -RunAsAdministrator
`$nssm = Join-Path `$PSScriptRoot "tools\nssm\nssm.exe"
if (-not (Test-Path `$nssm)) { `$nssm = (Get-Command nssm.exe).Source }
& `$nssm stop CohearMailTranscriber
& `$nssm remove CohearMailTranscriber confirm
"@ | Set-Content -Encoding utf8 -Path $removeServiceScript

@"
`$installDir = `$PSScriptRoot
`$mainEnv = Join-Path `$installDir "CohearMailTranscriber.env"
$loadEnvFunction
Import-CohearEnv `$mainEnv
`$baseDir = [Environment]::GetEnvironmentVariable("BASEDIR", "Process")
if ([string]::IsNullOrWhiteSpace(`$baseDir)) { `$baseDir = `$installDir }
`$publishExe = Join-Path `$installDir "run\app\windows-x64\CohearMailTranscriber.exe"
`$action = New-ScheduledTaskAction -Execute `$publishExe -Argument "--mode daemon" -WorkingDirectory `$baseDir
`$trigger = New-ScheduledTaskTrigger -AtStartup
`$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable
Register-ScheduledTask -TaskName "CohearMailTranscriber-Daemon" -Action `$action -Trigger `$trigger -Settings `$settings -Force
"@ | Set-Content -Encoding utf8 -Path $installTaskScript

@"
Unregister-ScheduledTask -TaskName "CohearMailTranscriber-Daemon" -Confirm:`$false -ErrorAction SilentlyContinue
"@ | Set-Content -Encoding utf8 -Path $removeTaskScript

@"
`$installDir = `$PSScriptRoot
`$mainEnv = Join-Path `$installDir "CohearMailTranscriber.env"
$loadEnvFunction
Import-CohearEnv `$mainEnv
`$baseDir = [Environment]::GetEnvironmentVariable("BASEDIR", "Process")
if ([string]::IsNullOrWhiteSpace(`$baseDir)) { `$baseDir = `$installDir }
`$publishExe = Join-Path `$installDir "run\app\windows-x64\CohearMailTranscriber.exe"
`$weekdayAction = New-ScheduledTaskAction -Execute `$publishExe -Argument "--mode once" -WorkingDirectory `$baseDir
`$weekdayTrigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday,Tuesday,Wednesday,Thursday,Friday -At "$weekdayStart"
`$weekdayTrigger.Repetition.Interval = "PT${pollMinutes}M"
`$weekdayTrigger.Repetition.Duration = "PT17H"
`$saturdayTrigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek Saturday -At "$satStart"
`$saturdayTrigger.Repetition.Interval = "PT${pollMinutes}M"
`$saturdayTrigger.Repetition.Duration = "PT12H"
`$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable
Register-ScheduledTask -TaskName "CohearMailTranscriber-Weekdays" -Action `$weekdayAction -Trigger `$weekdayTrigger -Settings `$settings -Force
Register-ScheduledTask -TaskName "CohearMailTranscriber-Saturday" -Action `$weekdayAction -Trigger `$saturdayTrigger -Settings `$settings -Force
"@ | Set-Content -Encoding utf8 -Path $installTimedTaskScript

@"
Unregister-ScheduledTask -TaskName "CohearMailTranscriber-Weekdays" -Confirm:`$false -ErrorAction SilentlyContinue
Unregister-ScheduledTask -TaskName "CohearMailTranscriber-Saturday" -Confirm:`$false -ErrorAction SilentlyContinue
"@ | Set-Content -Encoding utf8 -Path $removeTimedTaskScript

@"
`$installDir = `$PSScriptRoot
`$mainEnv = Join-Path `$installDir "CohearMailTranscriber.env"
$loadEnvFunction
Import-CohearEnv `$mainEnv
`$baseDir = [Environment]::GetEnvironmentVariable("BASEDIR", "Process")
if ([string]::IsNullOrWhiteSpace(`$baseDir)) { `$baseDir = `$installDir }
`$securityEnv = Join-Path `$installDir "CohearMailTransfer.security.env"
`$dockerEnv = Join-Path `$installDir "CohearMailTranscriber.docker.env"
if (-not (Test-Path `$securityEnv)) { throw "Security-ENV fehlt: `$securityEnv" }
`$hostPrivateKey = [Environment]::GetEnvironmentVariable("COHEAR_SECURITY_PRIVATE_KEY_PATH", "Process")
if (-not (Test-Path `$hostPrivateKey)) { throw "Private-Key fehlt: `$hostPrivateKey" }
Get-Content `$mainEnv | ForEach-Object {
  if (`$_ -like 'COHEAR_SECURITY_PRIVATE_KEY_PATH=*') { 'COHEAR_SECURITY_PRIVATE_KEY_PATH=/run/secrets/cohear-mail-key.pem' }
  elseif (`$_ -like 'COHEAR_SECURITY_ENV_FILE=*') { 'COHEAR_SECURITY_ENV_FILE=/run/secrets/cohear-mail-security.env' }
  else { `$_ }
} | Set-Content -Path `$dockerEnv -Encoding ascii
@(
  "COHEAR_BINARY=/opt/cohear/cohear",
  "COHEAR_MODEL_PATH=/opt/cohear/models",
  "FFMPEG_BINARY=/usr/bin/ffmpeg",
  "WORK_DIR=/var/lib/cohear-mail/work",
  "STATE_FILE=/var/lib/cohear-mail/state.json"
) | Add-Content -Path `$dockerEnv -Encoding ascii
`$workDir = [Environment]::GetEnvironmentVariable("WORK_DIR_WINDOWS", "Process")
if ([string]::IsNullOrWhiteSpace(`$workDir)) { `$workDir = Join-Path `$installDir "work" }
`$dockerLogFile = Join-Path `$workDir "cohear-mail-docker.log"
`$dockerLogPid = Join-Path `$workDir "cohear-mail-docker-logger.pid"
function Get-DockerEnvValue([string]`$Path, [string]`$Name) {
    foreach (`$line in Get-Content `$Path) {
        `$trimmed = `$line.Trim()
        if ([string]::IsNullOrWhiteSpace(`$trimmed) -or `$trimmed.StartsWith('#') -or -not `$trimmed.Contains('=')) { continue }
        `$idx = `$trimmed.IndexOf('=')
        if (`$trimmed.Substring(0, `$idx) -eq `$Name) { return `$trimmed.Substring(`$idx + 1).Trim() }
    }
    return ""
}
`$gpuValue = (Get-DockerEnvValue -Path `$dockerEnv -Name "COHEAR_CUDA").ToLowerInvariant()
`$useGpu = `$gpuValue -in @("1","true","yes","y","on")
`$composeArgs = @("-f", "compose.yaml")
if (`$useGpu) { `$composeArgs += @("-f", "compose.gpu.yaml") }
`$env:COHEAR_HOST_MAIN_ENV = `$dockerEnv
`$env:COHEAR_HOST_SECURITY_ENV = `$securityEnv
`$env:COHEAR_HOST_SECURITY_KEY = `$hostPrivateKey
`$env:COHEAR_HOST_BINARY = [Environment]::GetEnvironmentVariable("COHEAR_BINARY_WINDOWS", "Process")
`$env:COHEAR_HOST_MODELS = [Environment]::GetEnvironmentVariable("COHEAR_MODEL_PATH_WINDOWS", "Process")
`$env:COHEAR_HOST_FFMPEG = [Environment]::GetEnvironmentVariable("FFMPEG_BINARY_WINDOWS", "Process")
New-Item -ItemType Directory -Force -Path `$workDir | Out-Null
if (Test-Path `$dockerLogPid) {
    `$existingPid = Get-Content `$dockerLogPid -ErrorAction SilentlyContinue
    if (`$existingPid -and (Get-Process -Id `$existingPid -ErrorAction SilentlyContinue)) {
        Stop-Process -Id `$existingPid -Force -ErrorAction SilentlyContinue
    }
    Remove-Item `$dockerLogPid -ErrorAction SilentlyContinue
}
Push-Location `$baseDir
try {
    docker compose @composeArgs up -d --build
    `$composeArgString = (`$composeArgs + @("logs", "-f", "cohear-mail")) -join " "
    `$logCmd = "Set-Location -LiteralPath '$baseDir'; docker compose `$composeArgString *>> '$dockerLogFile'"
    `$proc = Start-Process -FilePath "powershell.exe" -ArgumentList "-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", `$logCmd -WindowStyle Hidden -PassThru
    `$proc.Id | Set-Content -Encoding ascii -Path `$dockerLogPid
}
finally { Pop-Location }
"@ | Set-Content -Encoding utf8 -Path $runDockerScript

@"
`$installDir = `$PSScriptRoot
`$mainEnv = Join-Path `$installDir "CohearMailTranscriber.env"
$loadEnvFunction
Import-CohearEnv `$mainEnv
`$baseDir = [Environment]::GetEnvironmentVariable("BASEDIR", "Process")
if ([string]::IsNullOrWhiteSpace(`$baseDir)) { `$baseDir = `$installDir }
`$workDir = [Environment]::GetEnvironmentVariable("WORK_DIR_WINDOWS", "Process")
if ([string]::IsNullOrWhiteSpace(`$workDir)) { `$workDir = Join-Path `$installDir "work" }
`$dockerLogPid = Join-Path `$workDir "cohear-mail-docker-logger.pid"
if (Test-Path `$dockerLogPid) {
    `$loggerPid = Get-Content `$dockerLogPid -ErrorAction SilentlyContinue
    if (`$loggerPid -and (Get-Process -Id `$loggerPid -ErrorAction SilentlyContinue)) {
        Stop-Process -Id `$loggerPid -Force -ErrorAction SilentlyContinue
    }
    Remove-Item `$dockerLogPid -ErrorAction SilentlyContinue
}
Push-Location `$baseDir
try {
    docker compose -f compose.yaml -f compose.gpu.yaml down
    docker compose -f compose.yaml down
}
finally { Pop-Location }
"@ | Set-Content -Encoding utf8 -Path $removeDockerScript

switch ($mode) {
    "1" { & $installTimedTaskScript }
    "2" { & $installServiceScript }
    "3" {
        $runValue = "powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$runScript`""
        New-Item -ItemType Registry -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run" -Force | Out-Null
        Set-ItemProperty -Path "HKCU:\Software\Microsoft\Windows\CurrentVersion\Run" -Name "CohearMailTranscriber" -Value $runValue
    }
}

Write-Host "Installation abgeschlossen."
Write-Host "Einstellungen: $mainEnv"
Write-Host "Sicherheits-ENV: $securityEnv"
Write-Host "Public Key: $publicKey"
Write-Host "Run: $runScript"
Write-Host "RunOneTime: $runOnceScript"
Write-Host "Stop: $stopScript"
Write-Host "InstallService: $installServiceScript"
Write-Host "RemoveService: $removeServiceScript"
Write-Host "InstallTask: $installTaskScript"
Write-Host "RemoveTask: $removeTaskScript"
Write-Host "InstallTasksTimed: $installTimedTaskScript"
Write-Host "RemoveTasksTimed: $removeTimedTaskScript"
Write-Host "RunDocker: $runDockerScript"
Write-Host "RemoveDocker: $removeDockerScript"
Write-Host "PreparePortable: $(Join-Path $settingsDir 'PreparePortable.ps1')"
Write-Host "Rotate-Secrets: $(Join-Path $settingsDir 'rotate-secrets.ps1')"
