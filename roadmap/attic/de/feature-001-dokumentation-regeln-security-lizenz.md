# Feature 001 - Dokumentation, Regeln, Security & Lizenz-Basis

## Ziel

Erstellung des vollständigen Dokumentations- und Governance-Fundaments vor größeren Rollout- und Tooling-Features.

## Umfang

### A.1 Spezifikation
- Produktumfang, Nicht-Ziele, Architekturgrenzen, unterstützte Plattformen, Betriebsmodi und Kompatibilitätsmatrix definieren.
- Verhaltensverträge für Mail-Verarbeitung, Transkription, Retries, Fehlerbehandlung und Admin-Funktionen dokumentieren.

### A.2 Regeln für Entwicklung und Tests
- Beitragenden-Workflow definieren (Branching, Review-Mindestanforderungen, Merge-Policy).
- Verbindliche lokale/CI-Prüfungen definieren (Build, Tests, Lint/Security/License-Scans).
- Testpyramide und Mindest-Regression für Mail + Transkription + Runtime-Start festlegen.

### A.3 Technische Dokumentation
- Laufzeitarchitektur, Komponenten, Prozessgrenzen, Sequenzabläufe.
- Konfigurationsreferenz für alle ENV-Keys und OS-spezifische Varianten.
- Betriebs-Runbooks (Start/Stop/Update/Backup/Incident Handling).

### A.4 Benutzerdokumentation + Rollout-Tipps
- Installationsanleitungen pro OS und Container-Modus.
- First-Run-Checkliste, Troubleshooting-Matrix, Betriebsgrenzen.
- Rollout-Strategie: Pilot-Postfach, stufenweise Einführung, Rollback-Trigger.

### A.5 Security-Code-Review-Plan
- Fremdcode/Bibliotheken: Dependency-Inventar, CVE-Prüfung, Update-Policy, Supply-Chain-Prüfungen.
- Eigenentwicklungen: Secret-Handling, Transportsicherheit, Input-Validierung, Dateihandling, Process-Execution-Härtung.
- Service/Wartung: Patch-Zyklen, Incident Response, Key-Rotation und Secret-Lifecycle.

### A.6 Lizenzplan (MIT als Ziel)
- Prüfen, ob Repository-Code unter MIT veröffentlicht werden kann.
- Inventar aller Drittanbieter-Abhängigkeiten und transitiver Lizenzen erstellen.
- NOTICE/THIRD_PARTY-Attributionen ergänzen, wo erforderlich.
- Bei MIT-Konflikten Ausnahmen und Packaging-Regeln dokumentieren.

## Arbeitspakete

1. Doku-Informationsarchitektur erstellen (`docs/` + Templates + Ownership).
2. Kern-Spezifikation und Architekturdokumente erstellen.
3. Entwicklungs-/Test-Governance dokumentieren.
4. Benutzer-/Installations-/Runbook-Dokumente erstellen.
5. Initiales Security-, Dependency- und Lizenz-Audit durchführen und Findings veröffentlichen.
6. Lizenzartefakte ergänzen (MIT + Drittanbieter-Attribution).

## Lieferobjekte

- Produkt-Spezifikationssatz.
- Regelwerk für Entwicklung/Tests.
- Technische Architektur- und Betriebsdokumentation.
- Benutzerdokumentation + Rollout-Guidance.
- Security-Review-Bericht + Remediation-Backlog.
- Lizenz-Compliance-Paket (MIT + Third-Party-Attribution).

## Abhängigkeiten

- Zugriff auf vollständige Dependency-Manifeste und Build-Pipelines.
- Einigung auf Release-Kanäle und Support-Policy.

## Abnahmekriterien

- Alle sechs Dokumentationsklassen sind vorhanden und review-freigegeben.
- Security- und Lizenz-Findings sind mit Ownern und Fälligkeitsdaten nachverfolgt.
- Neue Mitwirkende können anhand der Doku allein installieren, starten und validieren.
