# Feature 004 Task-Checkliste

## Zusammenfassung

- **Ziel:** Plattformübergreifendes Avalonia-Control-Center für Konfiguration, sichere Secret-Verarbeitung, Runtime-Steuerung und Logs.
- **Aufwand:** 15-25 Team-Tage.
- **Abhängigkeiten:** Feature 003 (indirekt auch 001/002).

## Geordnete Tasks

### F004-T01 - UI-Architektur und Modulgrenzen definieren
- [ ] MVVM-/Modul-Layout und Service-Interfaces festlegen.
- [ ] Integrationsgrenzen zur Skript-/Runtime-Schicht festlegen.
- **Aufwand:** 1-2 Tage
- **Abhängigkeiten:** F003 abgeschlossen

### F004-T02 - Avalonia-Solution und Cross-Platform-Packaging bootstrappen
- [ ] Solution/Projekte und Build-Pipeline erstellen.
- [ ] Packaging-Ansatz für Linux/macOS/Windows erstellen.
- **Aufwand:** 2-3 Tage
- **Abhängigkeiten:** F004-T01

### F004-T03 - Typisierten ENV-Editor umsetzen
- [ ] Feldabbildung mit Dropdowns/Booleans/validierten Pfaden.
- [ ] `.env` lesen/schreiben mit Kommentaren/Hilfsmetadaten soweit möglich.
- **Aufwand:** 3-4 Tage
- **Abhängigkeiten:** F004-T02

### F004-T04 - Sicheren Credential-Workflow umsetzen
- [ ] Passworteingabe und Verschlüsselungsaktion.
- [ ] Key-Pfad-Handling und Key-Rotation-Aktionen.
- [ ] Klartext-Secret-Leaks in Logs/UI-State verhindern.
- **Aufwand:** 2-3 Tage
- **Abhängigkeiten:** F004-T03

### F004-T05 - Runtime-Steuerung integrieren
- [ ] Start/Stop/Status/Logs-UI-Aktionen über Feature-003-Skripte anbinden.
- [ ] Runtime-Auswahl (Docker/Docker SBX/OpenShell/Podman).
- **Aufwand:** 2-3 Tage
- **Abhängigkeiten:** F004-T03, F004-T04

### F004-T06 - Log-Viewer und Troubleshooting-UX umsetzen
- [ ] Live-Tail sowie Suche/Filter.
- [ ] Fehlergruppierung und Copy/Export-Unterstützung.
- **Aufwand:** 2 Tage
- **Abhängigkeiten:** F004-T05

### F004-T07 - UX und Betrieb Ende-zu-Ende validieren
- [ ] Typische Operator-Flows auf allen Ziel-OS validieren.
- [ ] Fehlerflüsse validieren (fehlende Runtime, fehlerhafte ENV, fehlendes Modell).
- [ ] User/Admin-Guide mit Screenshots und Workflow-Doku erstellen.
- **Aufwand:** 2-3 Tage
- **Abhängigkeiten:** F004-T06

## Exit-Kriterien

- [ ] Operator kann Runtime ohne CLI-Editing konfigurieren und starten.
- [ ] Secret-Handling bleibt verschlüsselt und nachvollziehbar.
- [ ] Logs sind sichtbar und für First-Line-Troubleshooting nutzbar.
