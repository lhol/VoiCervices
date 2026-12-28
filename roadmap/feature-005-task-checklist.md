# Feature 005 Task Checklist

## Summary

- **Goal:** Deliver `CohearBotTranscribe` as a streamlined multi-channel successor to `CohearMailTranscriber` with media normalization to mono WAV 16 kHz.
- **Effort:** 18-30 team-days.
- **Depends on:** Feature 003 for runtime automation.

## Ordered Tasks

### F005-T01 - Create CohearBotTranscribe baseline from MailTranscriber
- [x] Create `CohearBotTranscribe` project structure from `CohearMailTranscriber`.
- [x] Keep baseline build/run parity before adding channel features.
- **Effort:** 2-3 days
- **Dependencies:** F003 complete

### F005-T02 - Extract shared transcription core and adapter boundaries
- [x] Move reusable transcription/media services behind stable interfaces.
- [x] Isolate mail-specific and channel-specific integrations as adapters.
- **Effort:** 3-4 days
- **Dependencies:** F005-T01

### F005-T03 - Define and implement channel connector contract
- [x] Define canonical inbound message model and attachment contract.
- [x] Implement provider lifecycle/auth abstraction and retry semantics.
- **Effort:** 2-3 days
- **Dependencies:** F005-T02

### F005-T04 - Implement deterministic media normalization pipeline
- [x] Add conversion pipeline for supported audio/video containers/codecs.
- [x] Enforce mono WAV 16 kHz output validation before `cohear` handoff.
- **Effort:** 3-4 days
- **Dependencies:** F005-T03

### F005-T05 - Implement WhatsApp and Threema adapters
- [x] Integrate inbound attachment retrieval and event mapping.
- [x] Integrate outbound transcription reply flow.
- **Effort:** 3-4 days
- **Dependencies:** F005-T04

### F005-T06 - Implement Discord adapter
- [x] Integrate inbound media message handling and metadata mapping.
- [x] Integrate outbound transcription reply flow.
- **Effort:** 2-3 days
- **Dependencies:** F005-T04

### F005-T07 - Add resilience, diagnostics, and channel isolation
- [x] Ensure provider failures are isolated and do not cascade.
- [x] Add per-message correlation IDs and actionable operational logs.
- **Effort:** 2-3 days
- **Dependencies:** F005-T05, F005-T06

### F005-T08 - Streamline documentation and validate end-to-end flows
- [x] Consolidate shared setup/operation docs and reduce duplication.
- [x] Validate WhatsApp/Threema/Discord ingest -> normalize -> transcribe -> reply path.
- **Effort:** 1-2 days
- **Dependencies:** F005-T07

## Exit Criteria

- [x] New `CohearBotTranscribe` project exists and can be run with documented setup.
- [x] WhatsApp, Threema, and Discord media flows are functional end-to-end.
- [x] All supported media is normalized to mono WAV 16 kHz before transcription.
- [x] Documentation is streamlined and clearly split between shared and channel-specific guidance.
