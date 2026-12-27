# Feature 003 Task-Checkliste

## Zusammenfassung

- **Ziel:** One-Stop-Skripte für ENV-Generierung und Runtime-Start über Docker/Docker SBX/OpenShell/Podman.
- **Aufwand:** 8-12 Team-Tage.
- **Abhängigkeiten:** Feature 001 und Feature 002.

## Geordnete Tasks

### F003-T01 - Einheitliche Runtime-Abstraktion definieren
- [ ] Gemeinsamen Kommandovertrag definieren: `check`, `prepare`, `run`, `logs`, `stop`.
- [ ] Backend-spezifische Fähigkeiten/Limitierungen abbilden.
- **Aufwand:** 1 Tag
- **Abhängigkeiten:** F001 abgeschlossen

### F003-T02 - ENV-Generierungs-Engine umsetzen
- [ ] Schema-gesteuerte ENV-Generierung aus Profil-Eingaben aufbauen.
- [ ] Profil-Presets (`dev`, `test`, `prod`) ergänzen.
- [ ] Validierung und Konflikterkennung ergänzen.
- **Aufwand:** 2 Tage
- **Abhängigkeiten:** F003-T01

### F003-T03 - Cross-Platform-Launcher-Skripte umsetzen
- [ ] Linux-Shell-Skript.
- [ ] macOS-Shell-Skript.
- [ ] Windows-PowerShell-Skript.
- [ ] Konsistente CLI-Optionen und Ausgabeformate.
- **Aufwand:** 2-3 Tage
- **Abhängigkeiten:** F003-T02, F002 abgeschlossen

### F003-T04 - Model-Bootstrap für gemappte Model-Szenarien umsetzen
- [ ] Fehlende Model-Artefakte pro Profil erkennen.
- [ ] Benötigte Model-Artefakte/Checksummen herunterladen und verifizieren.
- [ ] Downloads sicher cachen und wiederverwenden.
- **Aufwand:** 1-2 Tage
- **Abhängigkeiten:** F003-T03

### F003-T05 - Diagnostik und handlungsorientierte Fehlerbehandlung umsetzen
- [ ] Preflight-Prüfungen (Runtime-Verfügbarkeit, GPU-Support, Dateirechte, Ports).
- [ ] Strukturierte Fehlerausgaben mit Abhilfehinweisen.
- **Aufwand:** 1 Tag
- **Abhängigkeiten:** F003-T03, F003-T04

### F003-T06 - Dokumentation und Beispiele ergänzen
- [ ] Quickstart pro OS und Runtime-Backend.
- [ ] ENV-Profilbeispiele und Command-Cookbook.
- **Aufwand:** 1 Tag
- **Abhängigkeiten:** F003-T05

### F003-T07 - One-Command-Onboarding validieren
- [ ] Fresh-Machine-Flow für jede OS-Familie validieren.
- [ ] Gemappte-Model- und Bundled-Model-Szenarien validieren.
- **Aufwand:** 1-2 Tage
- **Abhängigkeiten:** F003-T06

## Exit-Kriterien

- [ ] Ein Kommando erzeugt ENV und startet die gewählte Runtime je OS-Familie.
- [ ] Skript-Suite liefert konsistent Logs/Stop/Status.
- [ ] Fehlende Modelle werden bei erlaubten Szenarien automatisch nachgeladen.
