param(
    [ValidateSet("cpu", "cuda13")][string]$Variant = "cpu",
    [ValidateSet("x64", "arm64")][string]$Architecture = "x64",
    [string]$TargetDir = ""
)

$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
if ([string]::IsNullOrWhiteSpace($TargetDir)) {
    $TargetDir = Join-Path $root "..\..\CohearMailTranscriber\run\cohear\$Architecture-$Variant"
}
$TargetDir = [IO.Path]::GetFullPath($TargetDir)

foreach ($tool in @("git", "cmake")) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        throw "Erforderliches Werkzeug fehlt: $tool"
    }
}

& (Join-Path $PSScriptRoot "fetch-cohear.ps1")

$preset = "windows-$Architecture-$Variant"
if ($Variant -eq "cpu") { $preset = "windows-$Architecture-cpu" }

Push-Location $root
try {
    cmake --preset $preset
    if ($LASTEXITCODE -ne 0) { throw "Cohear-Konfiguration mit Preset '$preset' fehlgeschlagen." }
    cmake --build --preset $preset --parallel
    if ($LASTEXITCODE -ne 0) { throw "Cohear-Build mit Preset '$preset' fehlgeschlagen." }
}
finally {
    Pop-Location
}

$buildRoot = Join-Path $root "out\build\$preset"
$found = Get-ChildItem -Path $buildRoot -Recurse -File |
    Where-Object { $_.Name -in @("cohear.exe", "cohear_server.exe") }
if ($found.Count -eq 0) { throw "Nach dem Build wurden keine Cohear-Binaries gefunden." }

New-Item -ItemType Directory -Force -Path $TargetDir | Out-Null
foreach ($file in $found) { Copy-Item $file.FullName (Join-Path $TargetDir $file.Name) -Force }

@"
Variant=$Variant
Architecture=$Architecture
Built=$([DateTime]::UtcNow.ToString("O"))
"@ | Set-Content -Encoding ascii -Path (Join-Path $TargetDir "build-info.txt")

Write-Host "Cohear-Binaries installiert: $TargetDir"
