# VoiceServer-Roadmap (Feature-Dokumente)

Diese Roadmap ist eine Projekt-Review plus ein umsetzbarer Arbeitsplan.  
Die englischen Originaldokumente liegen eine Ebene höher in [roadmap/](../).

## Aktuelle Projektlage (Baseline)

- Hauptanwendung ist derzeit [CohearMailTranscriber](../../CohearMailTranscriber/README.md) (plattformübergreifender .NET-8-Dienst mit IMAP/SMTP, lokalem `cohear`, Docker/systemd/Task Scheduler).
- Container-Arbeit liegt in [VoiceContainer/cohere-transcribe-containers](../../VoiceContainer/cohere-transcribe-containers/README.md) inklusive CPU/GPU-Varianten und Benchmarking.
- CI veröffentlicht aktuell Linux- und Windows-Artefakte ([build-linux-x64.yml](../../CohearMailTranscriber/github/workflows/build-linux-x64.yml), [build-windows-x64.yml](../../CohearMailTranscriber/github/workflows/build-windows-x64.yml)).
- Sicherheitsrelevante ENV- und RSA-Secret-Verarbeitung ist bereits vorhanden ([Program.cs](../../CohearMailTranscriber/src/CohearMailTranscriber/Program.cs), [AdminServer.cs](../../CohearMailTranscriber/src/CohearMailTranscriber/AdminServer.cs)).

## Feature-Serie

1. [Feature 001 - Dokumentation, Regeln, Security & Lizenz-Basis](./feature-001-dokumentation-regeln-security-lizenz.md)
2. [Feature 002 - One-Drive-Docker-Install (Multi-Image + Registry-ready)](./feature-002-one-drive-docker-install.md)
3. [Feature 003 - One-Stop-Runtime-Skripte (ENV + Start + optionaler Model-Download)](./feature-003-one-stop-runtime-skripte.md)
4. [Feature 004 - Avalonia Cross-Platform Control Center](./feature-004-avalonia-ui-control-center.md)

## Next-Level Umsetzungs-Backlog

- [Ausführungsplan Übersicht](./execution-plan.md)
- [Feature 001 Task-Checkliste](./feature-001-task-checklist.md)
- [Feature 002 Task-Checkliste](./feature-002-task-checklist.md)
- [Feature 003 Task-Checkliste](./feature-003-task-checklist.md)
- [Feature 004 Task-Checkliste](./feature-004-task-checklist.md)

## Lieferprinzipien

- Jedes Feature enthält Spezifikation, Umsetzungsschritte, Abnahmekriterien und Betriebsaspekte.
- Englische Dokumente sind die führenden Quelldokumente; deutsche Dokumente sind inhaltsgleiche Übersetzungen.
- Security- und Lizenz-Compliance sind Blocker für releasefähige Ergebnisse.
