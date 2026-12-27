# Feature 004 - Avalonia Cross-Platform Control Center

## Ziel

Eine Avalonia-UI für Linux/macOS/Windows erstellen, die den Transkriptions-Stack konfigurieren, starten und überwachen kann und optional Feature-003-Workflows ausführt.

## Umfang

- Plattformübergreifende Desktop-UI (Avalonia, .NET).
- ENV-Editor mit geführten Eingaben (Dropdowns, Validierung).
- Sichere Passwortverarbeitung (Encrypt/Decrypt passend zum bestehenden RSA-Flow).
- Runtime-Start-Integration (Docker/SBX/OpenShell/Podman über Feature 003).
- Log-Viewer (Live-Tail + Filteransicht).

## Funktionsplan

1. Avalonia-App mit modularer Architektur aufsetzen:
   - Core-Domain/Service-Layer
   - Runtime-Adapter
   - Konfigurations- und Crypto-Service
2. ENV-Editor-UX umsetzen:
   - typisierte Felder
   - Dropdowns für enum-artige Optionen
   - Validierung und Erklärtexte
3. Sichere Credentials-UX umsetzen:
   - Passworteingabe + Verschlüsselungsaktion
   - Key-Pfad-Verwaltung und Key-Rotation-Hooks
4. One-Stop-Skripte integrieren:
   - Profilauswahl
   - Start/Stop/Status/Logs-Aktionen
5. Log-Panel umsetzen:
   - Quellenwahl (Service/Runtime)
   - durchsuchbare + exportierbare Logs

## Nicht-funktionale Anforderungen

- Läuft auf Linux/macOS/Windows mit einem gemeinsamen Projekt.
- Keine Klartext-Secret-Exposition in Logs/UI-State.
- Robuste Behandlung fehlender Runtimes/Modelle.
- Klare Diagnosen und handlungsorientierte Fehlertexte.

## Lieferobjekte

- Avalonia-Solution/Projekt und Packaging-Skripte.
- UI-Dokumentation und Operator-Guide.
- Integration mit One-Stop-Skripten (Feature 003).

## Abnahmekriterien

- Benutzer können `.env` sicher über die UI erstellen/bearbeiten/speichern.
- Benutzer können die gewählte Runtime aus der UI starten und Live-Logs sehen.
- Passwortverschlüsselung und Key-Handling funktionieren Ende-zu-Ende.
