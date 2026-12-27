# Feature 002 Task Checklist

## Summary

- **Goal:** One-Drive-Docker-Install with matrix image creation and publish-readiness.
- **Effort:** 10-15 team-days.
- **Depends on:** Feature 001.

## Ordered Tasks

### F002-T01 - Finalize image variant taxonomy and naming
- [x] Define canonical tags for model-set and compute mode combinations.
- [x] Define compatibility matrix and host requirements.
- **Effort:** 1 day
- **Dependencies:** F001 complete

### F002-T02 - Create shared build metadata and manifests
- [x] Define model inclusion policy (`none(mapped)`, `nano`, `2b`, `both`).
- [x] Define license metadata labels and artifact injection points.
- **Effort:** 1-2 days
- **Dependencies:** F002-T01

### F002-T03 - Implement local build scripts (Linux/macOS/Windows)
- [x] Add cross-platform scripts with same CLI arguments.
- [x] Support CPU and CPU/GPU build modes.
- **Effort:** 2-3 days
- **Dependencies:** F002-T02

### F002-T04 - Implement GitHub Actions matrix builds
- [x] Add matrix for model-set x compute-mode.
- [x] Add build cache, artifact naming, and reproducibility controls.
- **Effort:** 2-3 days
- **Dependencies:** F002-T03

### F002-T05 - Add license packaging into images
- [x] Include app license and third-party attribution files in image filesystem.
- [x] Include model license references and usage constraints.
- **Effort:** 1 day
- **Dependencies:** F002-T02, F002-T04

### F002-T06 - Add public registry publication path
- [x] Define publish workflow (manual + tagged release modes).
- [x] Add optional signing/provenance/SBOM generation.
- [x] Add immutable tag and rollback policy.
- **Effort:** 2-3 days
- **Dependencies:** F002-T04, F002-T05

### F002-T07 - Validate end-to-end build and publish process
- [ ] Build all variants locally and in CI.
- [ ] Dry-run publish to target open registry.
- [ ] Verify runtime startup from published image references.
- **Effort:** 1-2 days
- **Dependencies:** F002-T06

### F002-T08 - Extend image build flow to CohearMailTranscriber
- [x] Add manual local build scripts for Linux/macOS/Windows.
- [x] Add manual-only GitHub Actions matrix workflow for CohearMailTranscriber image variants.
- [x] Document build/publish usage and shared Cohear image reference strategy.
- **Effort:** 1-2 days
- **Dependencies:** F002-T06

### F002-T09 - Move CohearMailTranscriber to shared Cohear base images
- [x] Build app images from variant-matched shared Cohear base images (CPU/CUDA × model-set).
- [x] Pass base-image references through local scripts and manual workflow inputs.
- [x] Document base-image composition and tagging contract for release execution.
- **Effort:** 1 day
- **Dependencies:** F002-T08

### F002-T10 - Add automated image refresh signals
- [x] Add scheduled/manual Trivy workflow for rebuild-relevant HIGH/CRITICAL CVEs.
- [x] Add Renovate config for Dockerfile base image and GitHub Actions updates.
- [x] Document the security-driven rebuild signal flow.
- **Effort:** 0.5-1 day
- **Dependencies:** F002-T09

### F002-T11 - Convert cohere API images to base-image composition
- [x] Add dedicated base and API release Dockerfiles for CPU and CUDA variants.
- [x] Extend image build scripts/workflow with `image_kind=base|api` and base-image reference wiring.
- [x] Publish execution runbook with filled workflow inputs and release order.
- **Effort:** 1 day
- **Dependencies:** F002-T10

### F002-T12 - Pin release model metadata values
- [x] Resolve exact model ids, revisions, license values, and SHA-256 digests for nano and 2b.
- [x] Fill workflow runbook inputs with validated values for `model_set=all`.
- **Effort:** 0.5 day
- **Dependencies:** F002-T11

### F002-T13 - Pre-release execution check
- [x] Verify workflow trigger policy (manual build workflows, scheduled security check workflow).
- [x] Validate script syntax and dry-run argument sets for base, api, and app image paths.
- [x] Confirm runbook contains pinned `model_*` workflow input values.
- **Effort:** 0.25 day
- **Dependencies:** F002-T12

## Exit Criteria

- [ ] All required image variants are reproducible locally and in CI.
- [ ] Publish workflow exists and passes dry-run.
- [ ] License information is present in image and release artifacts.
