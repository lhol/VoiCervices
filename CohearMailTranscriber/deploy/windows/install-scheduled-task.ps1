param(
    [string]$TaskName = "CohearMailTranscriber",
    [string]$EnvFile = ".env",
    [string]$PublishDir = "publish\windows-x64",
    [int]$EveryMinutes = 20
)

$ErrorActionPreference = "Stop"
$root = Resolve-Path (Join-Path $PSScriptRoot "..\..")
$runner = Join-Path $root "scripts\run-transcriber.ps1"

if (!(Test-Path $runner)) { throw "Runner nicht gefunden: $runner" }
if ($EveryMinutes -lt 1) { throw "EveryMinutes muss >= 1 sein." }

$quotedRunner = '"' + $runner + '"'
$args = "-NoProfile -ExecutionPolicy Bypass -File $quotedRunner -EnvFile `"$EnvFile`" -PublishDir `"$PublishDir`" -RunOnce `$true"
$action = New-ScheduledTaskAction -Execute "powershell.exe" -Argument $args -WorkingDirectory $root
$trigger = New-ScheduledTaskTrigger `
    -Once `
    -At (Get-Date).AddMinutes(1) `
    -RepetitionInterval (New-TimeSpan -Minutes $EveryMinutes) `
    -RepetitionDuration (New-TimeSpan -Days 3650)
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Hours 1)

Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $settings -Description "Prüft Mails und transkribiert Audio alle $EveryMinutes Minuten." -Force
Write-Host "Scheduled Task '$TaskName' wurde registriert."
