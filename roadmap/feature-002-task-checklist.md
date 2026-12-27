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
- [ ] Include app license and third-party attribution files in image filesystem.
- [ ] Include model license references and usage constraints.
- **Effort:** 1 day
- **Dependencies:** F002-T02, F002-T04

### F002-T06 - Add public registry publication path
- [ ] Define publish workflow (manual + tagged release modes).
- [ ] Add optional signing/provenance/SBOM generation.
- [ ] Add immutable tag and rollback policy.
- **Effort:** 2-3 days
- **Dependencies:** F002-T04, F002-T05

### F002-T07 - Validate end-to-end build and publish process
- [ ] Build all variants locally and in CI.
- [ ] Dry-run publish to target open registry.
- [ ] Verify runtime startup from published image references.
- **Effort:** 1-2 days
- **Dependencies:** F002-T06

## Exit Criteria

- [ ] All required image variants are reproducible locally and in CI.
- [ ] Publish workflow exists and passes dry-run.
- [ ] License information is present in image and release artifacts.
