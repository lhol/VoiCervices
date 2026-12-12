# Windows Autostart (Task Scheduler)

Der Windows-Autostart wird über die geplante Aufgabe `CohearMailTranscriber` umgesetzt.

## Prinzip

- Die Aufgabe startet alle 20 Minuten `powershell.exe`.
- Diese ruft `scripts/run-transcriber.ps1` auf.
- Das Runner-Skript lädt `.env` und verwendet `-Mode once`.
- Dadurch führt der Dienst pro Task-Ausführung genau einen Poll-Zyklus aus.

## Voraussetzungen

- Projekt ist vorhanden
- `.env` konfiguriert
- In `.env` sind `COHEAR_BINARY_WINDOWS`, `COHEAR_MODEL_PATH_WINDOWS` und `FFMPEG_BINARY_WINDOWS` gesetzt
- Publish-Artefakt vorhanden:
  - `publish/windows-x64/CohearMailTranscriber.dll`

## Aktivieren (Autostart an)

1. Publish:

```powershell
.\scripts\publish-windows-x64.ps1
```

2. Task registrieren:

```powershell
.\deploy\windows\install-scheduled-task.ps1 -EveryMinutes 20
```

3. Prüfen:

```powershell
Get-ScheduledTask -TaskName CohearMailTranscriber | Format-List *
```

## Deaktivieren (Autostart aus)

Task nur deaktivieren (bleibt vorhanden):

```powershell
Disable-ScheduledTask -TaskName CohearMailTranscriber
```

Wieder aktivieren:

```powershell
Enable-ScheduledTask -TaskName CohearMailTranscriber
```

Task komplett entfernen:

```powershell
.\deploy\windows\remove-scheduled-task.ps1
```

## Manuell triggern / testen

```powershell
Start-ScheduledTask -TaskName CohearMailTranscriber
```

Letzten Laufstatus anzeigen:

```powershell
Get-ScheduledTaskInfo -TaskName CohearMailTranscriber
```

## Intervall anpassen

Einfach neu registrieren, z. B. alle 10 Minuten:

```powershell
.\deploy\windows\install-scheduled-task.ps1 -EveryMinutes 10
```

(`-Force` im Install-Skript überschreibt die vorhandene Registrierung.)
