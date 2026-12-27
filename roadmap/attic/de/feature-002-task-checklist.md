# Feature 002 Task-Checkliste

## Zusammenfassung

- **Ziel:** One-Drive-Docker-Install mit Matrix-Image-Erzeugung und Publish-Readiness.
- **Aufwand:** 10-15 Team-Tage.
- **Abhängigkeiten:** Feature 001.

## Geordnete Tasks

### F002-T01 - Image-Variantentaxonomie und Naming finalisieren
- [ ] Kanonische Tags für Modell-Set- und Compute-Mode-Kombinationen definieren.
- [ ] Kompatibilitätsmatrix und Host-Anforderungen festlegen.
- **Aufwand:** 1 Tag
- **Abhängigkeiten:** F001 abgeschlossen

### F002-T02 - Gemeinsame Build-Metadaten und Manifeste erstellen
- [ ] Model-Inclusion-Policy definieren (`none(mapped)`, `nano`, `2b`, `both`).
- [ ] Lizenzmetadaten und Injektionspunkte in Artefakten definieren.
- **Aufwand:** 1-2 Tage
- **Abhängigkeiten:** F002-T01

### F002-T03 - Lokale Build-Skripte umsetzen (Linux/macOS/Windows)
- [ ] Cross-Platform-Skripte mit identischen CLI-Parametern ergänzen.
- [ ] CPU- und CPU/GPU-Build-Modi unterstützen.
- **Aufwand:** 2-3 Tage
- **Abhängigkeiten:** F002-T02

### F002-T04 - GitHub-Actions-Matrix-Builds umsetzen
- [ ] Matrix für model-set x compute-mode ergänzen.
- [ ] Build-Cache, Artefaktnamen und Reproduzierbarkeitskontrollen ergänzen.
- **Aufwand:** 2-3 Tage
- **Abhängigkeiten:** F002-T03

### F002-T05 - Lizenzpaket in Images integrieren
- [ ] App-Lizenz und Third-Party-Attribution im Image-Dateisystem bereitstellen.
- [ ] Model-Lizenzhinweise und Nutzungsrestriktionen aufnehmen.
- **Aufwand:** 1 Tag
- **Abhängigkeiten:** F002-T02, F002-T04

### F002-T06 - Pfad für öffentliches Registry-Publishing ergänzen
- [ ] Publish-Workflow definieren (manuell + tagged release).
- [ ] Optionale Signierung/Provenance/SBOM ergänzen.
- [ ] Immutable-Tag- und Rollback-Policy ergänzen.
- **Aufwand:** 2-3 Tage
- **Abhängigkeiten:** F002-T04, F002-T05

### F002-T07 - End-to-End-Build- und Publish-Prozess validieren
- [ ] Alle Varianten lokal und in CI bauen.
- [ ] Publish-Dry-Run im Ziel-Open-Registry durchführen.
- [ ] Runtime-Start aus publizierten Image-Referenzen verifizieren.
- **Aufwand:** 1-2 Tage
- **Abhängigkeiten:** F002-T06

## Exit-Kriterien

- [ ] Alle geforderten Image-Varianten sind lokal und in CI reproduzierbar.
- [ ] Publish-Workflow existiert und besteht den Dry-Run.
- [ ] Lizenzinformationen sind in Images und Release-Artefakten vorhanden.
