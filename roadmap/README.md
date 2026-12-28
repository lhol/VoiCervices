# VoiceServer Roadmap (Feature Document Series)

This roadmap is a project review plus an execution plan.  
Active working documents in this roadmap are English-only.  
Archived German working translations were moved to [attic/de/](./attic/de/).

## Current Project Review (Baseline)

- Main production app is currently [CohearMailTranscriber](../CohearMailTranscriber/README.md) (cross-platform .NET 8 service with IMAP/SMTP, local `cohear`, Docker/systemd/Task Scheduler support).
- Existing container work is in [VoiceContainer/cohere-transcribe-containers](../VoiceContainer/cohere-transcribe-containers/README.md), including CPU/GPU variants and benchmarking.
- CI currently publishes Linux and Windows artifacts ([build-linux-x64.yml](../CohearMailTranscriber/github/workflows/build-linux-x64.yml), [build-windows-x64.yml](../CohearMailTranscriber/github/workflows/build-windows-x64.yml)).
- Security-sensitive ENV handling and RSA-based secret flow already exist in runtime/admin code ([Program.cs](../CohearMailTranscriber/src/CohearMailTranscriber/Program.cs), [AdminServer.cs](../CohearMailTranscriber/src/CohearMailTranscriber/AdminServer.cs)).

## Feature Series

1. [Feature 001 - Documentation, Rules, Security & License Baseline](./feature-001-documentation-rules-security-license.md)
2. [Feature 002 - One-Drive-Docker-Install (multi-image + registry-ready)](./feature-002-one-drive-docker-install.md)
3. [Feature 003 - One-Stop Runtime Scripts (ENV + start + optional model fetch)](./feature-003-one-stop-runtime-scripts.md)
4. [Feature 004 - Avalonia Cross-Platform Control Center](./feature-004-avalonia-ui-control-center.md)
5. [Feature 005 - CohearBotTranscribe (Multi-Channel Media Transcription)](./feature-005-cohear-bot-transcribe-multichannel.md)

## Next-Level Execution Backlog

- [Execution Plan Overview](./execution-plan.md)
- [Phase-Based Release Timeline](./release-timeline.md)
- [Execution Board](./execution-board.md)
- [Agent Dispatch Order](./agent-dispatch-order.md)
- [Feature 001 Task Checklist](./feature-001-task-checklist.md)
- [Feature 002 Task Checklist](./feature-002-task-checklist.md)
- [Feature 003 Task Checklist](./feature-003-task-checklist.md)
- [Feature 004 Task Checklist](./feature-004-task-checklist.md)
- [Feature 005 Task Checklist](./feature-005-task-checklist.md)

## Delivery Principles

- Each feature delivers specification, implementation tasks, acceptance criteria, and operational notes.
- Working docs (features, tasks, plans) must be English-only.
- Code and code comments must be English-only for new/changed work.
- German should be used only for final audience-facing documentation (for example user docs and selected final READMEs).
- Security and license compliance are blocking quality gates for release-ready work.
