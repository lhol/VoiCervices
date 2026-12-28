# Phase-Based Release Timeline (Execution Ready)

## Assumptions

- Team size: 2-3 engineers plus 1 reviewer/maintainer.
- Sprint length: 2 weeks.
- Timeline baseline: starts at **Sprint 1 / Week 1** after approval.
- Security/license blockers can extend later phases.

## Phase 0 - Kickoff and Governance Lock (Week 1)

### Objectives
- Lock execution scope, owners, and branch/release strategy.
- Confirm English-only working-doc/code policy.

### Tasks
- Approve [feature-001-task-checklist.md](./feature-001-task-checklist.md) through [feature-005-task-checklist.md](./feature-005-task-checklist.md).
- Assign owners for each feature stream.
- Create milestone tracking board with F001-F005 and task IDs.

### Exit Gate
- Scope and ownership approved.
- Execution board created with due dates and dependencies.

---

## Phase 1 - Foundation Docs, Security, License (Sprints 1-2)

### Scope
- Execute all Feature 001 tasks.

### Planned Window
- **Start:** Sprint 1 Week 1
- **End:** Sprint 2 Week 2

### Critical Outputs
- Full specification/documentation/rules package.
- Security baseline report with remediation backlog.
- MIT license decision and third-party attribution structure.

### Gate Criteria
- F001 exit criteria passed.
- All critical/high security findings triaged with target sprint.
- License obligations integrated into release checklist.

---

## Phase 2 - Container Build/Publish Platform (Sprints 3-4)

### Scope
- Execute all Feature 002 tasks.

### Planned Window
- **Start:** Sprint 3 Week 1
- **End:** Sprint 4 Week 2

### Critical Outputs
- Local build scripts for Linux/macOS/Windows.
- CI matrix for required model and compute variants.
- Public-registry publish workflow with license metadata in images.

### Gate Criteria
- F002 exit criteria passed.
- Dry-run publish successful for all required variants.
- Reproducibility checks documented.

---

## Phase 3 - One-Stop Runtime Automation (Sprints 5-6)

### Scope
- Execute all Feature 003 tasks.

### Planned Window
- **Start:** Sprint 5 Week 1
- **End:** Sprint 6 Week 2

### Critical Outputs
- Cross-platform one-stop runtime scripts.
- ENV generation with profile presets and validation.
- Model bootstrap/download flow for mapped-model scenarios.

### Gate Criteria
- F003 exit criteria passed.
- Fresh-machine onboarding validated on all target OS families.

---

## Phase 4 - CohearBotTranscribe Multi-Channel Delivery (Sprints 7-9)

### Scope
- Execute all Feature 005 tasks.

### Planned Window
- **Start:** Sprint 7 Week 1
- **End:** Sprint 9 Week 2

### Critical Outputs
- New `CohearBotTranscribe` project baseline cloned/streamlined from `CohearMailTranscriber`.
- Working inbound channel adapters for WhatsApp, Threema, and Discord.
- Media normalization path to mono WAV 16 kHz before transcription handoff to `cohear`.
- Streamlined operational documentation split into shared and channel-specific sections.

### Gate Criteria
- F005 exit criteria passed.
- End-to-end ingest -> normalize -> transcribe -> reply flows validated for supported channels.

---

## Phase 5 - Avalonia Control Center (Sprints 10-12)

### Scope
- Execute all Feature 004 tasks.

### Planned Window
- **Start:** Sprint 10 Week 1
- **End:** Sprint 12 Week 2

### Critical Outputs
- Cross-platform Avalonia app with ENV editor, secure secret workflow, runtime controls, and log viewer.
- Packaging and operator documentation.

### Gate Criteria
- F004 exit criteria passed.
- End-to-end operator flows validated on Linux/macOS/Windows.

---

## Phase 6 - Hardening and Release Candidate (Sprint 13)

### Scope
- Final integrated hardening across F001-F005 outputs.

### Tasks
- Run full regression/build pipeline.
- Execute security/license re-check before release tag.
- Validate rollback and operational runbooks.

### Gate Criteria
- No unresolved release-blocking defects.
- Security/license gates green.
- Release candidate approved.

## Execution Cadence

- Weekly status review against phase gates.
- Dependency and risk review at each sprint boundary.
- Change control: any scope addition must include timeline impact note.

## Immediate Next Actions (This Week)

1. Approve this timeline and lock owners.
2. Start Phase 0 tasks and tracking board setup.
3. Begin Feature 001 Task F001-T01 and F001-T02.
