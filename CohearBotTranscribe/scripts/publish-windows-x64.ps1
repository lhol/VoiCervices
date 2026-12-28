param(
    [string]$Configuration = "Release",
    [string]$OutputDir = "publish\windows-x64"
)

$ErrorActionPreference = "Stop"
$project = Join-Path $PSScriptRoot "..\src\CohearBotTranscribe\CohearBotTranscribe.csproj"
$output = Join-Path $PSScriptRoot "..\$OutputDir"

dotnet publish $project `
    -c $Configuration `
    -r win-x64 `
    --self-contained false `
    -o $output

Write-Host "Publish fertig: $output"

