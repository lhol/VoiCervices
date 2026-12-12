param(
    [ValidateSet("all","cohear","ffmpeg","nvvm","nssm","dotnet","model")][string]$Component = "all",
    [ValidateSet("nano","2b")][string]$Model = "nano",
    [ValidateSet("cpu","cuda13")][string]$CohearVariant = "cpu",
    [ValidateSet("x64","arm64")][string]$Architecture = "x64",
    [string]$SettingsDir = ""
)

$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
$cohearProject = Join-Path $root "..\VoiceContainer\cohear-visual-studio"
if ([string]::IsNullOrWhiteSpace($SettingsDir)) {
    $SettingsDir = Join-Path $env:LOCALAPPDATA "CohearMailTransfer"
}
$targetCohear = Join-Path $SettingsDir "run\cohear\$Architecture-$CohearVariant"
$targetFfmpeg = Join-Path $SettingsDir "run\ffmpeg"
$targetModel = Join-Path $SettingsDir "run\models\cohere-transcribe-2.0-$Model"
if ($Model -eq "2b") { $targetModel = Join-Path $SettingsDir "run\models\cohere-transcribe-2.0" }

if ($Component -in @("all","ffmpeg")) {
    & (Join-Path $PSScriptRoot "setup-ffmpeg-windows.ps1") -TargetDir $targetFfmpeg
}

if ($Component -in @("all","cohear")) {
    & (Join-Path $cohearProject "scripts\build-and-stage.ps1") -Variant $CohearVariant -Architecture $Architecture -TargetDir $targetCohear
}

if ($Component -in @("all","model")) {
    & (Join-Path $cohearProject "scripts\download-model.ps1") -Model $Model -TargetDir $targetModel
}

if ($Component -in @("all","nvvm")) {
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        winget upgrade --id Nvidia.CUDA --exact --accept-package-agreements --accept-source-agreements
        if ($LASTEXITCODE -ne 0) {
            winget install --id Nvidia.CUDA --exact --accept-package-agreements --accept-source-agreements
        }

        if ($Component -in @("all","dotnet")) {
            if (Get-Command winget -ErrorAction SilentlyContinue) {
                winget upgrade --id Microsoft.DotNet.Runtime.8 --exact --accept-package-agreements --accept-source-agreements
                if ($LASTEXITCODE -ne 0) {
                    winget install --id Microsoft.DotNet.Runtime.8 --exact --accept-package-agreements --accept-source-agreements
                }
            } else {
                $dotnetInstall = Join-Path $env:TEMP "dotnet-install.ps1"
                Invoke-WebRequest -Uri "https://dot.net/v1/dotnet-install.ps1" -OutFile $dotnetInstall
                & $dotnetInstall -Channel 8.0 -Runtime dotnet -InstallDir (Join-Path $env:LOCALAPPDATA "Microsoft\dotnet")
            }
        }

        if ($Component -in @("all","nssm")) {
            $nssmDir = Join-Path $SettingsDir "tools\nssm"
            $nssmExe = Join-Path $nssmDir "nssm.exe"
            New-Item -ItemType Directory -Force -Path $nssmDir | Out-Null

            $tempZip = Join-Path $env:TEMP "nssm-2.24.zip"
            $tempDir = Join-Path $env:TEMP "nssm-update"
            if (Test-Path $tempDir) { Remove-Item -Recurse -Force $tempDir }
            Invoke-WebRequest -Uri "https://nssm.cc/release/nssm-2.24.zip" -OutFile $tempZip
            Expand-Archive -Path $tempZip -DestinationPath $tempDir -Force
            $nssmBinary = Get-ChildItem -Path $tempDir -Recurse -File -Filter nssm.exe |
                Where-Object { $_.FullName -match "\\win64\\" } |
                Select-Object -First 1
            if (-not $nssmBinary) { throw "NSSM wurde im Download nicht gefunden." }
            Copy-Item $nssmBinary.FullName $nssmExe -Force

            $nssmVersion = & $nssmExe version
            Write-Host "NSSM bereit: $nssmExe"
            Write-Host "NSSM-Version: $($nssmVersion -join ' ')"
        }
    } else {
        Write-Warning "winget fehlt; CUDA/NVVM muss manuell über den NVIDIA-CUDA-Installer aktualisiert werden."
    }
}
