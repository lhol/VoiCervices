param([string]$TaskName = "CohearMailTranscriber")

$ErrorActionPreference = "Stop"

if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
    Write-Host "Scheduled Task '$TaskName' entfernt."
}
else {
    Write-Host "Scheduled Task '$TaskName' nicht vorhanden."
}
