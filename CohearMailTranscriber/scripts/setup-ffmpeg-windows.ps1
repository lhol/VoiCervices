param([string]$TargetDir = "tools\\ffmpeg\\win-x64")

$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
$dest = Join-Path $root $TargetDir
New-Item -ItemType Directory -Force -Path $dest | Out-Null

$zip = Join-Path $env:TEMP "ffmpeg-latest-win64.zip"
$url = "https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-full.zip"
Invoke-WebRequest -Uri $url -OutFile $zip

$extractRoot = Join-Path $env:TEMP "ffmpeg-latest-extract"
if (Test-Path $extractRoot) { Remove-Item -Recurse -Force $extractRoot }
Expand-Archive -Path $zip -DestinationPath $extractRoot -Force

$exe = Get-ChildItem -Path $extractRoot -Recurse -File -Filter ffmpeg.exe | Select-Object -First 1
if ($null -eq $exe) { throw "ffmpeg.exe wurde im Archiv nicht gefunden." }

Copy-Item $exe.FullName (Join-Path $dest "ffmpeg.exe") -Force
Write-Host "ffmpeg installiert: $(Join-Path $dest 'ffmpeg.exe')"
