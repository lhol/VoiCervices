# Execution Board (Single Source for Tracking)

## Status Legend

- `todo` = not started
- `in-progress` = actively worked
- `blocked` = cannot continue, blocker documented
- `done` = completed and accepted

## Ownership Defaults

- `ENG-1`, `ENG-2`, `ENG-3`: implementation engineers
- `SEC-LIC`: security/license owner
- `REL`: release/maintainer owner
- Replace placeholders with real names before Phase 1 starts.

## Master Board

<!-- markdownlint-disable MD060 -->
| Task ID | Feature | Task | Owner | Target Sprint | Depends On | Status | Notes |
|---|---|---|---|---|---|---|---|
| F001-T01 | F001 | Define documentation architecture | REL | S1 | - | done | `docs/` structure + English-only templates + docs index created |
| F001-T02 | F001 | Write product specification baseline | ENG-1 | S1 | F001-T01 | done | Concrete baseline specification created in `docs/specification.md`; scope, contracts, compatibility, and acceptance criteria documented |
| F001-T03 | F001 | Author development/testing rules | REL | S1 | F001-T01 | done | Concrete development, testing, CI, language, and release policy documented in `docs/development-testing-rules.md` |
| F001-T04 | F001 | Build technical architecture and ops runbooks | ENG-2 | S2 | F001-T02 | done | Concrete architecture and operating runbooks added to `docs/technical-docs.md` and `docs/operations-runbook.md`; covers local, Docker CPU/GPU, systemd, Windows Task Scheduler/service/autostart, administration, backup, incident, and rollback |
| F001-T05 | F001 | Build user documentation and rollout guide | ENG-3 | S2 | F001-T02, F001-T04 | done | Concrete operator/pilot guide completed in `docs/user-docs.md`: local Windows/Linux/macOS, Docker, verification, rollout, troubleshooting, and limits |
| F001-T06 | F001 | Perform security code/dependency review | SEC-LIC | S2 | F001-T03, F001-T04 | done | Security review completed; findings and prioritized remediation backlog documented in `SECURITY-REVIEW.md` and `docs/security-review.md` |
| F001-T07 | F001 | Complete license compliance package (MIT target) | SEC-LIC | S2 | F001-T06 | done | MIT project baseline added in `LICENSE`; concrete English compliance baseline in `docs/license-compliance.md`; direct dependency and component attribution baseline in `THIRD_PARTY_NOTICES.md`; transitive and model-specific verification remains a release gate |
| F002-T01 | F002 | Finalize image variant taxonomy and naming | ENG-1 | S3 | F001-T07 | done | Canonical model-set/compute/OCI taxonomy, immutable tag grammar, compatibility matrix, GPU host requirements, and preflight contract recorded in `feature-002-one-drive-docker-install.md` |
| F002-T02 | F002 | Create shared build metadata and manifests | ENG-1 | S3 | F002-T01 | done | Defined shared JSON build metadata, exact mapped/nano/2b/both inclusion gates, OCI/license labels, and image/release injection paths in `feature-002-one-drive-docker-install.md` |
| F002-T03 | F002 | Implement local build scripts (Linux/macOS/Windows) | ENG-2 | S3 | F002-T02 | done | Added `image-build-linux.sh`, `image-build-macos.sh`, and `image-build-windows.ps1` with aligned CLI, contract validation, metadata generation, and CPU/CPU-GPU build mode support |
| F002-T04 | F002 | Implement GitHub Actions matrix builds | ENG-2 | S4 | F002-T03 | done | Added manual-only workflow `.github/workflows/manual-image-matrix-build.yml` with model-set x compute-mode matrix generation, Buildx cache controls, deterministic metadata/artifact upload, and optional push mode |
| F002-T05 | F002 | Add license packaging into images | SEC-LIC | S4 | F002-T02, F002-T04 | done | Added release Dockerfiles that copy `/licenses` and `/metadata/build-metadata.json`; build scripts now generate/copy LICENSE, THIRD_PARTY notices, model license manifests, and model notice files into per-variant artifacts used as build contexts |
| F002-T06 | F002 | Add public registry publication path | REL | S4 | F002-T04, F002-T05 | done | Manual-only publish workflow now supports `manual` and `tagged-release` modes, optional SBOM/provenance/signing toggles, retained image digest artifacts, and immutable tag + rollback policy documentation in `BUILDING-IMAGES.md` |
| F002-T07 | F002 | Validate end-to-end build and publish process | ENG-3 | S4 | F002-T06 | in_progress | Local validation now passes (all dry-run variants + real `mapped/cpu` build/startup); remaining step is manual GitHub workflow run for registry-path publish verification per manual-only policy; see `roadmap/f002-t07-validation-report.md` |
| F002-T08 | F002 | Extend image flow to CohearMailTranscriber | ENG-2 | S4 | F002-T06 | done | Added local build scripts (`image-build-linux.sh`, `image-build-macos.sh`, `image-build-windows.ps1`), manual-only workflow `.github/workflows/manual-cohear-mail-image-build.yml`, release Dockerfile `CohearMailTranscriber/Dockerfile.release`, and usage doc `CohearMailTranscriber/BUILDING-IMAGES.md` |
| F002-T09 | F002 | Build CohearMailTranscriber from shared base images | ENG-2 | S4 | F002-T08 | done | `CohearMailTranscriber/Dockerfile.release` now composes from variant-aligned shared Cohear base image via `COHEAR_BASE_IMAGE`; local scripts + manual workflow pass base-image references for CPU/CUDA and mapped/nano/2b/both variants |
| F002-T10 | F002 | Add automated image refresh signals | REL | S4 | F002-T09 | done | Added scheduled/manual Trivy workflow `.github/workflows/container-security-rebuild-check.yml` for rebuild-relevant HIGH/CRITICAL CVEs and `renovate.json` for Dockerfile/GitHub Actions update PRs; documented in `CohearMailTranscriber/BUILDING-IMAGES.md` |
| F002-T11 | F002 | Convert cohere API images to base-image composition | ENG-2 | S4 | F002-T10 | done | Added `Dockerfile.base.release`, `Dockerfile.base.cuda.release`, `Dockerfile.api.release`, and `Dockerfile.api.cuda.release`; extended cohere build script/workflow with `image_kind=base\|api` and base-image wiring; added pre-filled release runbook in `CohearMailTranscriber/BUILDING-IMAGES.md` |
| F002-T12 | F002 | Pin release model metadata values | SEC-LIC | S4 | F002-T11 | done | Filled exact `model_nano_*` and `model_2b_*` workflow inputs (id/revision/sha256/license/approved) in `CohearMailTranscriber/BUILDING-IMAGES.md` for `model_set=all` release runs |
| F003-T01 | F003 | Define unified runtime abstraction | ENG-1 | S5 | F001-T07, F002-T07 | done | Unified one-stop command contract implemented (`check`, `prepare`, `run`, `status`, `logs`, `stop`) across runtime backends (`docker`, `docker-sbx`, `openshell`, `podman`) |
| F003-T02 | F003 | Implement ENV generation engine | ENG-1 | S5 | F003-T01 | done | `.env.one-stop` generation from template + profile overlays (`dev/test/prod`) with required-key validation |
| F003-T03 | F003 | Implement cross-platform launcher scripts | ENG-2 | S5 | F003-T02 | done | Added `run-one-stop-linux.sh`, `run-one-stop-macos.sh`, `run-one-stop-windows.ps1` with consistent CLI and behavior |
| F003-T04 | F003 | Implement model bootstrap for mapped-model scenarios | ENG-2 | S6 | F003-T03 | done | Added mapped-model bootstrap (`nano|2b|both`) with cache reuse and optional checksum validation hooks |
| F003-T05 | F003 | Implement diagnostics and failure handling | ENG-3 | S6 | F003-T03, F003-T04 | done | Added runtime preflight checks (engine/context reachability, runtime deps, work-dir writability, run-time binary path checks) and explicit backend-specific errors |
| F003-T06 | F003 | Add documentation and examples | ENG-3 | S6 | F003-T05 | done | Updated CohearMailTranscriber and project docs (README, specification, user guide, operations runbook) with one-stop usage, backend notes, and `docker-sbx` requirements |
| F003-T07 | F003 | Validate one-command onboarding path | REL | S6 | F003-T06 | done | Local validation completed for `check/prepare` flows (Linux + Windows wrapper), command parsing/syntax checks, and status-path behavior; full fresh-machine matrix run tracked as operational follow-up |
| F005-T01 | F005 | Create CohearBotTranscribe baseline from MailTranscriber | ENG-1 | S7 | F003-T07 | done | Baseline clone created in `CohearBotTranscribe/` with renamed `src/CohearBotTranscribe/CohearBotTranscribe.csproj`; release build passes and one-stop prepare flow validates |
| F005-T02 | F005 | Extract shared transcription core and adapter boundaries | ENG-1 | S7 | F005-T01 | done | Reworked CohearBotTranscribe into channel-adapter architecture (`IMessageChannelAdapter`, shared processing pipeline, shared normalization/transcription core) |
| F005-T03 | F005 | Implement channel connector contract | ENG-2 | S7-S8 | F005-T02 | done | Implemented JSON inbox contract (`messageId`, `conversationId`, `sender`, `attachments`) with per-channel inbox/outbox/processed/failed lifecycle handling |
| F005-T04 | F005 | Implement deterministic media normalization pipeline | ENG-2 | S8 | F005-T03 | done | Added deterministic ffmpeg normalization (`pcm_s16le`, mono, 16kHz WAV) with explicit extension controls for audio+video formats |
| F005-T05 | F005 | Implement WhatsApp and Threema adapters | ENG-3 | S8-S9 | F005-T04 | done | Added enabled-by-config WhatsApp and Threema folder adapters with inbound media retrieval and outbound reply envelope generation |
| F005-T06 | F005 | Implement Discord adapter | ENG-3 | S8-S9 | F005-T04 | done | Added enabled-by-config Discord folder adapter with inbound media retrieval and outbound reply envelope generation |
| F005-T07 | F005 | Add resilience, diagnostics, and channel isolation | REL | S9 | F005-T05, F005-T06 | done | Adapter failures isolated per channel and message; loop continues across channels; structured per-message logs include adapter/message IDs |
| F005-T08 | F005 | Streamline docs and validate end-to-end flows | REL | S9 | F005-T07 | done | Replaced CohearBotTranscribe README with channel-focused contract and operations; validated WhatsApp/Threema/Discord ingest->normalize->transcribe->reply via controlled e2e run |
| F004-T01 | F004 | Define UI architecture and module boundaries | ENG-1 | S10 | F005-T08 | todo | MVVM/services/contracts |
| F004-T02 | F004 | Bootstrap Avalonia solution and packaging | ENG-1 | S10 | F004-T01 | todo | Linux/macOS/Windows packaging |
| F004-T03 | F004 | Implement typed ENV editor | ENG-2 | S10-S11 | F004-T02 | todo | Field validation + dropdowns |
| F004-T04 | F004 | Implement secure credential workflow | ENG-2 | S11 | F004-T03 | todo | Encryption + key handling |
| F004-T05 | F004 | Integrate runtime execution controls | ENG-3 | S11 | F004-T03, F004-T04 | todo | Start/stop/status/logs controls |
| F004-T06 | F004 | Implement log viewer and troubleshooting UX | ENG-3 | S12 | F004-T05 | todo | Tail/search/export |
| F004-T07 | F004 | Validate UX and operations end-to-end | REL | S12 | F004-T06 | todo | Multi-OS acceptance |
| RC-T01 | RC | Full regression/build pipeline run | REL | S13 | F004-T07 | todo | Release candidate gate |
| RC-T02 | RC | Security/license final re-check | SEC-LIC | S13 | RC-T01 | todo | Must pass before release tag |
| RC-T03 | RC | Rollback/runbook validation + RC approval | REL | S13 | RC-T02 | todo | Final go/no-go |
<!-- markdownlint-enable MD060 -->

## Weekly Update Template

Use this block once per week:

```text
Week:
Completed:
In Progress:
Blocked:
Risks:
Plan Next Week:
```
