param(
    [string]$EnvFile = ".env",
    [string]$PublishDir = "publish\windows-x64",
    [ValidateSet("daemon","once")][string]$Mode = "daemon"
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

$securityEnvPath = [Environment]::GetEnvironmentVariable("COHEAR_SECURITY_ENV_FILE", "Process")
if (-not [string]::IsNullOrWhiteSpace($securityEnvPath) -and (Test-Path $securityEnvPath)) {
    Get-Content $securityEnvPath | ForEach-Object {
        $line = $_.Trim()
        if ([string]::IsNullOrWhiteSpace($line) -or $line.StartsWith("#")) { continue }
        $idx = $line.IndexOf("=")
        if ($idx -lt 1) { continue }
        $name = $line.Substring(0, $idx).Trim()
        $value = $line.Substring($idx + 1).Trim()
        [Environment]::SetEnvironmentVariable($name, $value, "Process")
    }
}

dotnet $dllPath --mode $Mode
