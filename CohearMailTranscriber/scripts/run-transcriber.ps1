param(
    [string]$EnvFile = ".env",
    [string]$PublishDir = "publish\windows-x64",
    [bool]$RunOnce = $true
)

$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
$envPath = Join-Path $root $EnvFile
$publishPath = Join-Path $root $PublishDir
$dllPath = Join-Path $publishPath "CohearMailTranscriber.dll"

if (!(Test-Path $envPath)) { throw "Env-Datei nicht gefunden: $envPath" }
if (!(Test-Path $dllPath)) { throw "Publish-Artefakt nicht gefunden: $dllPath" }

Get-Content $envPath | ForEach-Object {
    $line = $_.Trim()
    if ([string]::IsNullOrWhiteSpace($line) -or $line.StartsWith("#")) { continue }
    $idx = $line.IndexOf("=")
    if ($idx -lt 1) { continue }
    $name = $line.Substring(0, $idx).Trim()
    $value = $line.Substring($idx + 1).Trim()
    [Environment]::SetEnvironmentVariable($name, $value, "Process")
}

[Environment]::SetEnvironmentVariable("RUN_ONCE", $RunOnce.ToString().ToLowerInvariant(), "Process")
dotnet $dllPath
