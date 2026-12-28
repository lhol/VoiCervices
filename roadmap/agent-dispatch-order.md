# Agent Dispatch Order (Execution Strategy)

This file defines how tasks are delegated to agents, in what order, and with what quality gates.

## Agent Roles

- **TaskExecutor** (`VS Code Synced Data:task-executor`)
  - Primary worker for scoped implementation/doc tasks.
- **BuildValidator** (`VS Code Synced Data:build-validator`)
  - Runs targeted build/test validation for changed areas.
- **IntegrityReviewer** (`VS Code Synced Data:integrity-reviewer`)
  - Performs correctness and consistency review before task closure.
- **ErrorFixer** (`VS Code Synced Data:error-fixer`)
  - Escalation path for stubborn validation failures.
- **ReportGenerator** (`VS Code Synced Data:report-generator`)
  - Produces milestone/final summaries on demand.

## Dispatch Rules

1. Respect dependencies from [execution-board.md](./execution-board.md); do not dispatch blocked tasks.
2. Dispatch independent tasks in parallel only when they do not touch the same files.
3. Keep each dispatch bounded to one task ID (or a tightly-coupled pair explicitly listed in a checklist).
4. Close a task only after:
   - implementation result exists,
   - required validation passes,
   - execution board status is updated.
5. Escalate failed validation to **ErrorFixer** after two unsuccessful worker attempts.

## Ordered Waves

## Wave 1 - Feature 001 Foundation

- Completed:
  - F001-T01 -> TaskExecutor (done)
  - F001-T02 -> TaskExecutor (done)
  - F001-T03 -> TaskExecutor (done)
  - F001-T04 -> TaskExecutor (done)
  - F001-T05 -> TaskExecutor (done)
  - F001-T06 -> TaskExecutor (done)
  - F001-T07 -> TaskExecutor (done)
- Next in order:
  1. F001 validation -> BuildValidator (docs consistency + any runnable checks)
  2. F001 review -> IntegrityReviewer

## Wave 2 - Feature 002 Build/Publish Platform

1. F002-T01 -> TaskExecutor
2. F002-T02 -> TaskExecutor
3. F002-T03 -> TaskExecutor
4. F002-T04 -> TaskExecutor
5. F002-T05 -> TaskExecutor
6. F002-T06 -> TaskExecutor
7. F002-T07 -> TaskExecutor
8. F002 validation -> BuildValidator
9. F002 review -> IntegrityReviewer

## Wave 3 - Feature 003 Runtime Automation

1. F003-T01 -> TaskExecutor
2. F003-T02 -> TaskExecutor
3. F003-T03 -> TaskExecutor
4. F003-T04 -> TaskExecutor
5. F003-T05 -> TaskExecutor
6. F003-T06 -> TaskExecutor
7. F003-T07 -> TaskExecutor
8. F003 validation -> BuildValidator
9. F003 review -> IntegrityReviewer

## Wave 4 - Feature 005 CohearBotTranscribe

1. F005-T01 -> TaskExecutor
2. F005-T02 -> TaskExecutor
3. F005-T03 -> TaskExecutor
4. F005-T04 -> TaskExecutor
5. F005-T05 -> TaskExecutor
6. F005-T06 -> TaskExecutor
7. F005-T07 -> TaskExecutor
8. F005-T08 -> TaskExecutor
9. F005 validation -> BuildValidator
10. F005 review -> IntegrityReviewer

## Wave 5 - Feature 004 Avalonia UI

1. F004-T01 -> TaskExecutor
2. F004-T02 -> TaskExecutor
3. F004-T03 -> TaskExecutor
4. F004-T04 -> TaskExecutor
5. F004-T05 -> TaskExecutor
6. F004-T06 -> TaskExecutor
7. F004-T07 -> TaskExecutor
8. F004 validation -> BuildValidator
9. F004 review -> IntegrityReviewer

## Wave 6 - Release Candidate

1. RC-T01 -> BuildValidator
2. RC-T02 -> TaskExecutor (security/license re-check execution)
3. RC-T03 -> IntegrityReviewer + maintainer approval

## Live Dispatch Log

Update this section as execution continues.

- 2026-12-27: Dispatched and completed F001-T01, F001-T02, F001-T03, F001-T04 via TaskExecutor.
- 2026-12-27: Dispatched and completed F001-T05 via TaskExecutor; updated `docs/user-docs.md` and execution board status to done.
- 2026-12-27: Dispatched security-review for F001-T06; findings summarized in `SECURITY-REVIEW.md` and `docs/security-review.md`; execution board updated to done.
- 2026-12-27: Dispatched F001-T07 to TaskExecutor; added root `LICENSE`, replaced `docs/license-compliance.md` template content, added `THIRD_PARTY_NOTICES.md` baseline, and updated the execution board to done. Final transitive package and model-license verification remains a release gate.
- 2026-12-27: IntegrityReviewer re-review for F001-T07 returned PASS with no unresolved findings.
- 2026-12-27: BuildValidator validation for Feature 001 returned GREEN; no blockers for starting Feature 002.
- 2026-12-27: Dispatched F002-T01 to TaskExecutor; defined canonical `mapped|nano|2b|both` model-set and `cpu|cpu-gpu` compute taxonomy, repository/tag grammar, OCI platform rules, labels, compatibility matrix, and host preflight requirements in `roadmap/feature-002-one-drive-docker-install.md`; execution board status set to done.
- 2026-12-27: Dispatched F002-T02 to TaskExecutor; added implementation-ready shared build metadata, model inclusion and verification gates, OCI/license labels, and image/release license injection policy to `roadmap/feature-002-one-drive-docker-install.md`; marked F002-T02 done in the checklist and execution board.
- 2026-12-27: Implemented F002-T03 locally; added cross-platform scripts `VoiceContainer/cohere-transcribe-containers/scripts/image-build-linux.sh`, `image-build-macos.sh`, and `image-build-windows.ps1` with aligned arguments, contract validation, metadata generation, and CPU/CPU-GPU build mode support; marked F002-T03 done.
- 2026-12-27: Implemented F002-T04 locally; added manual-only matrix workflow `.github/workflows/manual-image-matrix-build.yml` (workflow_dispatch only), dynamic model-set x compute-mode matrix generation, Buildx cache controls, deterministic build metadata artifacts, and optional registry push behavior; marked F002-T04 done.
- 2026-12-27: Implemented F002-T05 locally; release build path now packages `/licenses` + `/metadata/build-metadata.json` into images via `cohear/Dockerfile.release` and `cohear/Dockerfile.cuda.release`, and scripts generate variant-specific license/model manifests and notices in `dist/.../licenses`.
- 2026-12-27: Implemented F002-T06 locally; extended manual workflow with publish modes (`manual`/`tagged-release`), optional SBOM/provenance/signing toggles, digest artifact capture, and immutable tag + rollback policy documentation in `BUILDING-IMAGES.md`.
- 2026-12-27: Ran F002-T07 validation. Dry-run matrix checks passed (Linux/macOS/Windows), but real `mapped/cpu` image build failed in upstream `cohear` C++ compile (`<format>` header and `std::ranges::contains`), so F002-T07 is marked blocked with details in `roadmap/f002-t07-validation-report.md`.
- 2026-12-27: Resolved the F002-T07 local build blocker by updating `cohear` release build toolchain to Ubuntu 24.04; local real build + `/health` runtime startup now pass. F002-T07 remains in progress pending one manual GitHub workflow publish-path verification run.
- 2026-12-27: Extended F002 scope for the second repository project `CohearMailTranscriber`: added manual local image build scripts (Linux/macOS/Windows), manual-only matrix workflow `.github/workflows/manual-cohear-mail-image-build.yml`, release Dockerfile `CohearMailTranscriber/Dockerfile.release`, and usage documentation in `CohearMailTranscriber/BUILDING-IMAGES.md`.
- 2026-12-27: Implemented shared-base-image composition for `CohearMailTranscriber`: app image now builds from variant-aligned Cohear base images (`COHEAR_BASE_IMAGE`) and the manual workflow forwards `cohear_base_image_repository` using the same model-set/compute taxonomy.
- 2026-12-27: Added image refresh signal automation: scheduled/manual Trivy workflow checks rebuild-relevant HIGH/CRITICAL CVEs for runtime/base images and `renovate.json` enables Dockerfile/GitHub Actions update PRs.
- 2026-12-27: Converted cohere-transcribe API images to base-image composition by introducing explicit base/API Dockerfiles (CPU+CUDA), adding `image_kind=base|api` flow controls to scripts/workflow, and documenting a pre-filled release runbook with exact workflow inputs.
- 2026-12-27: Resolved and pinned release model metadata inputs for `model_set=all` runs (nano/2b ids, revisions, SHA-256 digests, and license values) in the release runbook.
- 2026-12-28: Feature 2 status reviewed: all F002 tasks are complete except the remaining manual GitHub workflow publish-path verification step in F002-T07 (`in_progress`), which is intentionally deferred.
- 2026-12-28: Implemented and completed Feature 3 tasks F003-T01 through F003-T07: cross-platform one-stop runtime scripts (`run-one-stop-linux.sh`, `run-one-stop-macos.sh`, `run-one-stop-windows.ps1`), profile-driven env generation (`dev/test/prod`), mapped-model bootstrap logic, backend preflight diagnostics, and one-stop docs updates.
- 2026-12-28: Extended Feature 3 runtime contract with `status` command and updated specification, user guide, and operations runbook accordingly.
- 2026-12-28: Reordered execution waves to prioritize Feature 005 before Feature 004 and started F005-T01 by creating the initial `CohearBotTranscribe/` baseline clone from `CohearMailTranscriber/`.
- 2026-12-28: Completed F005-T01 baseline validation: `dotnet build` succeeds for `src/CohearBotTranscribe/CohearBotTranscribe.csproj`, key runtime scripts parse, and one-stop `prepare` flow succeeds.
- 2026-12-28: Completed F005-T02 through F005-T07 by implementing shared channel-processing core, adapter contract (`IMessageChannelAdapter`), JSON inbox/outbox provider lifecycle, deterministic media normalization to mono WAV 16 kHz, and channel-isolated execution for WhatsApp/Threema/Discord.
- 2026-12-28: Completed F005-T08 docs+validation by replacing `CohearBotTranscribe/README.md` with operational contract docs and validating end-to-end ingest -> normalize -> transcribe -> reply flows for WhatsApp, Threema, and Discord using controlled adapter fixtures.
