param([string]$TargetDir = "tools\\ffmpeg\\win-x64")

$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
$dest = if ([IO.Path]::IsPathRooted($TargetDir)) { $TargetDir } else { Join-Path $root $TargetDir }
$licenseDir = Join-Path $dest "licenses"
New-Item -ItemType Directory -Force -Path $dest | Out-Null
New-Item -ItemType Directory -Force -Path $licenseDir | Out-Null
if (Test-Path (Join-Path $dest "ffmpeg.exe")) {
    & (Join-Path $dest "ffmpeg.exe") -version | Select-Object -First 1
    Write-Host "ffmpeg bereits installiert: $(Join-Path $dest 'ffmpeg.exe')"
    return
}

$systemFfmpeg = Get-Command ffmpeg.exe -ErrorAction SilentlyContinue
if ($systemFfmpeg) {
    Copy-Item $systemFfmpeg.Source (Join-Path $dest "ffmpeg.exe") -Force
    & (Join-Path $dest "ffmpeg.exe") -version | Select-Object -First 1
    Write-Host "ffmpeg aus dem System übernommen: $(Join-Path $dest 'ffmpeg.exe')"
    return
}

$zip = Join-Path $env:TEMP "ffmpeg-latest-win64.zip"
$url = "https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-full.zip"
Invoke-WebRequest -Uri $url -OutFile $zip

$extractRoot = Join-Path $env:TEMP "ffmpeg-latest-extract"
if (Test-Path $extractRoot) { Remove-Item -Recurse -Force $extractRoot }
Expand-Archive -Path $zip -DestinationPath $extractRoot -Force

$exe = Get-ChildItem -Path $extractRoot -Recurse -File -Filter ffmpeg.exe | Select-Object -First 1
if ($null -eq $exe) { throw "ffmpeg.exe wurde im Archiv nicht gefunden." }

Copy-Item $exe.FullName (Join-Path $dest "ffmpeg.exe") -Force

$licenseCandidates = Get-ChildItem -Path $extractRoot -Recurse -File | Where-Object {
    $_.Name -match '^(LICENSE|COPYING|NOTICE)' -or $_.Name -like '*license*'
}

if ($licenseCandidates.Count -gt 0) {
    foreach ($lf in $licenseCandidates) {
        Copy-Item $lf.FullName (Join-Path $licenseDir $lf.Name) -Force
    }
}
else {
    $fallbackGpl = Join-Path $root "third_party_licenses\\texts\\FFmpeg-COPYING.GPLv3.txt"
    $fallbackLgpl = Join-Path $root "third_party_licenses\\texts\\FFmpeg-COPYING.LGPLv2.1.txt"
    if (Test-Path $fallbackGpl) { Copy-Item $fallbackGpl (Join-Path $licenseDir "FFmpeg-COPYING.GPLv3.txt") -Force }
    if (Test-Path $fallbackLgpl) { Copy-Item $fallbackLgpl (Join-Path $licenseDir "FFmpeg-COPYING.LGPLv2.1.txt") -Force }
}

Write-Host "ffmpeg installiert: $(Join-Path $dest 'ffmpeg.exe')"
