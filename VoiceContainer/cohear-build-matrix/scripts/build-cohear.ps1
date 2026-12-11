param(
    [string]$SourceRoot = "..\cohear-visual-studio",
    [string]$OutputRoot = "out",
    [ValidateSet("Docker", "Local")] [string]$LinuxBuildMode = "Docker",
    [bool]$BuildWindowsCpu = $true,
    [bool]$BuildWindowsCuda = $true,
    [bool]$BuildLinuxCpu = $true,
    [bool]$BuildLinuxCuda = $true
)

$ErrorActionPreference = "Stop"

$projectRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$sourcePath = Resolve-Path (Join-Path $projectRoot $SourceRoot)
$outputPath = Join-Path $projectRoot $OutputRoot
New-Item -ItemType Directory -Force -Path $outputPath | Out-Null

function Copy-WindowsArtifacts {
    param([string]$Preset, [string]$TargetDir)
    $buildDir = Join-Path $sourcePath "out\build\$Preset"
    if (!(Test-Path $buildDir)) { throw "Build-Verzeichnis fehlt: $buildDir" }
    New-Item -ItemType Directory -Force -Path $TargetDir | Out-Null
    $bins = Get-ChildItem -Path $buildDir -Recurse -File | Where-Object { $_.Name -in @("cohear.exe", "cohear_server.exe") }
    if ($bins.Count -eq 0) { throw "Keine Windows-Binaries unter $buildDir gefunden." }
    foreach ($bin in $bins) { Copy-Item $bin.FullName (Join-Path $TargetDir $bin.Name) -Force }
}

function Invoke-LocalBuild {
    param([string]$Preset)
    cmake --preset $Preset
    if ($LASTEXITCODE -ne 0) { throw "cmake configure fehlgeschlagen: $Preset" }
    cmake --build --preset $Preset
    if ($LASTEXITCODE -ne 0) { throw "cmake build fehlgeschlagen: $Preset" }
}

function Invoke-DockerLinuxBuild {
    param(
        [string]$Preset,
        [string]$ImageTag,
        [string]$Dockerfile
    )
    $dockerfilePath = Join-Path $projectRoot $Dockerfile
    docker build -f $dockerfilePath -t $ImageTag $projectRoot
    if ($LASTEXITCODE -ne 0) { throw "docker build fehlgeschlagen: $ImageTag" }

    $sourceUnix = ($sourcePath.Path -replace "\\", "/")
    $outputUnix = ($outputPath -replace "\\", "/")
    $script = "set -euo pipefail; cmake --preset $Preset; cmake --build --preset $Preset; ./scripts/package-build.sh $Preset /artifacts/$Preset"
    docker run --rm `
        -v "${sourceUnix}:/src" `
        -v "${outputUnix}:/artifacts" `
        -w /src `
        $ImageTag `
        bash -lc $script
    if ($LASTEXITCODE -ne 0) { throw "docker run/build fehlgeschlagen: $Preset" }
}

function Invoke-LinuxBuild {
    param([string]$Preset, [string]$OutputPresetDir)
    if ($LinuxBuildMode -eq "Docker") {
        if (!(Get-Command docker -ErrorAction SilentlyContinue)) {
            throw "Docker wurde nicht gefunden. Nutze -LinuxBuildMode Local oder installiere Docker."
        }
        if ($Preset -eq "linux-x64-cuda13") {
            Invoke-DockerLinuxBuild -Preset $Preset -ImageTag "cohear-builder-linux-cuda13:local" -Dockerfile "docker\linux-cuda13.Dockerfile"
        }
        else {
            Invoke-DockerLinuxBuild -Preset $Preset -ImageTag "cohear-builder-linux-cpu:local" -Dockerfile "docker\linux-cpu.Dockerfile"
        }
        return
    }

    Push-Location $sourcePath
    try {
        Invoke-LocalBuild -Preset $Preset
        $packScript = Join-Path $sourcePath "scripts\package-build.sh"
        if (!(Get-Command bash -ErrorAction SilentlyContinue)) {
            throw "Für LinuxBuildMode=Local wird bash benötigt (z. B. WSL/Git Bash)."
        }
        & bash $packScript $Preset ($OutputPresetDir -replace "\\", "/")
        if ($LASTEXITCODE -ne 0) { throw "package-build.sh fehlgeschlagen: $Preset" }
    }
    finally { Pop-Location }
}

Push-Location $sourcePath
try {
    if ($BuildWindowsCpu) {
        Invoke-LocalBuild -Preset "windows-x64-cpu"
        Copy-WindowsArtifacts -Preset "windows-x64-cpu" -TargetDir (Join-Path $outputPath "windows-x64-cpu")
    }
    if ($BuildWindowsCuda) {
        Invoke-LocalBuild -Preset "windows-x64-cuda13"
        Copy-WindowsArtifacts -Preset "windows-x64-cuda13" -TargetDir (Join-Path $outputPath "windows-x64-cuda13")
    }
}
finally { Pop-Location }

if ($BuildLinuxCpu) {
    Invoke-LinuxBuild -Preset "linux-x64-cpu" -OutputPresetDir (Join-Path $outputPath "linux-x64-cpu")
}
if ($BuildLinuxCuda) {
    Invoke-LinuxBuild -Preset "linux-x64-cuda13" -OutputPresetDir (Join-Path $outputPath "linux-x64-cuda13")
}

Write-Host "Build-Matrix abgeschlossen. Artefakte unter: $outputPath"
