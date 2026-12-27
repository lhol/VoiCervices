# Building CohearMailTranscriber Images (Manual Workflow)

This project now includes manual image build scripts and a manual-only GitHub Actions workflow.

## Minimal Base Image Principles

The current image split is optimized for small, updateable layers:

- shared Cohear base images hold Cohear runtime/model variant data;
- app images contain only the .NET runtime app + ffmpeg + copied Cohear binary/model payload;
- no build toolchain is present in runtime app images;
- package install steps use `--no-install-recommends`.

The app release image now copies only:

- `/usr/local/bin/cohear` from the shared base image;
- `/opt/cohear/models` from the shared base image.

No Cohear API runtime code is copied into the app image.

## Local Scripts

- `scripts/image-build-linux.sh`
- `scripts/image-build-macos.sh`
- `scripts/image-build-windows.ps1`

Shared options:

- model set: `mapped|nano|2b|both`
- compute mode: `cpu|cpu-gpu`
- semantic version: `major.minor.patch`
- image repository: target registry/repository

Example (Linux/macOS dry run):

```bash
./scripts/image-build-linux.sh \
  --model-set mapped \
  --compute-mode cpu \
  --image-version 0.1.0 \
  --dry-run
```

Example (Windows dry run):

```powershell
.\scripts\image-build-windows.ps1 `
  -ModelSet mapped `
  -ComputeMode cpu `
  -ImageVersion 0.1.0 `
  -DryRun
```

### Build Artifacts

Each run writes:

- `dist/<model-set>-<compute-mode>-v<version>/build-metadata.json`
- `dist/<model-set>-<compute-mode>-v<version>/buildx-metadata.json` (non-dry-run)
- `dist/<model-set>-<compute-mode>-v<version>/licenses/manifest.json`
- `dist/<model-set>-<compute-mode>-v<version>/licenses/models/manifest.json`

## GitHub Actions Workflow

Workflow file:

- `.github/workflows/manual-cohear-mail-image-build.yml`

Trigger:

- `workflow_dispatch` only (manual run from Actions UI)

No automatic triggers are configured:

- no `push`
- no `pull_request`
- no `schedule`

## Shared Cohear Base Image Strategy

The app image now builds on top of shared Cohear base images.

- Docker build argument: `COHEAR_BASE_IMAGE`
- Workflow input: `cohear_base_image_repository`

Default base image reference pattern:

`<cohear_base_image_repository>:<model-set>-<compute-mode>-v<version>`

Example:

`ghcr.io/lhol/cohear-mail-transcriber:both-cpu-gpu-v0.1.0`

This allows a single base-image matrix (CPU/CUDA × mapped/nano/2b/both) and keeps downstream app images aligned to the same variant taxonomy.

## Security-Driven Rebuild Signals

Two repository controls now help detect when images should be refreshed:

1. Renovate config: [renovate.json](../renovate.json)
   - watches Dockerfile bases and GitHub Action dependencies
   - opens update PRs for changed base tags/digests
2. Trivy workflow: [.github/workflows/container-security-rebuild-check.yml](../.github/workflows/container-security-rebuild-check.yml)
   - weekly and manual
   - scans base images for HIGH/CRITICAL vulnerabilities with available fixes
   - fails when rebuild-relevant fixes exist

This keeps image rebuild cadence security-driven while preserving manual release image publishing.

## Release Execution Order

For aligned variant tags, run releases in this order:

1. Build/push shared Cohear base images first via
   [manual-image-matrix-build.yml](../.github/workflows/manual-image-matrix-build.yml)
2. Build/push CohearMailTranscriber app images second via
   [manual-cohear-mail-image-build.yml](../.github/workflows/manual-cohear-mail-image-build.yml)
3. Use the same `image_version`, `model_set`, and `compute_mode` taxonomy in both runs.

This guarantees that `COHEAR_BASE_IMAGE` references an existing, matching base image variant.

## Release Runbook (Pre-Filled Inputs)

Use the same value set for both workflows.

### Fixed values for the next release batch

- `image_version`: `0.1.0`
- `publish_mode`: `manual`
- `push_images`: `true`
- `generate_sbom`: `true`
- `generate_provenance`: `true`
- `sign_images`: `false`

### Fixed model metadata values (for `nano`, `2b`, `both`)

Use these exact values in both runs of
[manual-image-matrix-build.yml](../.github/workflows/manual-image-matrix-build.yml):

- `model_nano_id`: `CohereLabs/cohere-transcribe-2.0-nano`
- `model_nano_revision`: `d99838e261282b5198596c33d7a106ca66230ff0`
- `model_nano_sha256`: `4b59b6cec716eb988ac7e2e519293d42c5ddd6c615f58914849508f6d2bedc14`
- `model_nano_license`: `Apache-2.0`
- `model_nano_approved`: `true`
- `model_2b_id`: `CohereLabs/cohere-transcribe-2.0`
- `model_2b_revision`: `e7a14c47621a0b2f905fe22e42f601ac0e218201`
- `model_2b_sha256`: `fa297096a0ca09110b7d21c89a8987ed5e8bfbd377809221dd45f0da11319e30`
- `model_2b_license`: `Apache-2.0`
- `model_2b_approved`: `true`

### Step 1: Build/push shared Cohear base images

Workflow: [manual-image-matrix-build.yml](../.github/workflows/manual-image-matrix-build.yml)

Inputs:

- `image_kind`: `base`
- `model_set`: `all`
- `compute_mode`: `all`
- `image_version`: `0.1.0`
- `image_repository`: `ghcr.io/lhol/cohear-mail-transcriber`
- `cohear_base_image_repository`: `ghcr.io/lhol/cohear-mail-transcriber`
- `push_images`: `true`
- `publish_mode`: `manual`
- `generate_sbom`: `true`
- `generate_provenance`: `true`
- `sign_images`: `false`
- model metadata/approval inputs:
  - `model_nano_id`: `CohereLabs/cohere-transcribe-2.0-nano`
  - `model_nano_revision`: `d99838e261282b5198596c33d7a106ca66230ff0`
  - `model_nano_sha256`: `4b59b6cec716eb988ac7e2e519293d42c5ddd6c615f58914849508f6d2bedc14`
  - `model_nano_license`: `Apache-2.0`
  - `model_nano_approved`: `true`
  - `model_2b_id`: `CohereLabs/cohere-transcribe-2.0`
  - `model_2b_revision`: `e7a14c47621a0b2f905fe22e42f601ac0e218201`
  - `model_2b_sha256`: `fa297096a0ca09110b7d21c89a8987ed5e8bfbd377809221dd45f0da11319e30`
  - `model_2b_license`: `Apache-2.0`
  - `model_2b_approved`: `true`

### Step 2: Build/push Cohear API images on top of shared base images

Workflow: [manual-image-matrix-build.yml](../.github/workflows/manual-image-matrix-build.yml)

Inputs:

- `image_kind`: `api`
- `model_set`: `all`
- `compute_mode`: `all`
- `image_version`: `0.1.0`
- `image_repository`: `ghcr.io/lhol/cohear-mail-transcriber-api`
- `cohear_base_image_repository`: `ghcr.io/lhol/cohear-mail-transcriber`
- `push_images`: `true`
- `publish_mode`: `manual`
- `generate_sbom`: `true`
- `generate_provenance`: `true`
- `sign_images`: `false`
- model metadata/approval inputs:
  - `model_nano_id`: `CohereLabs/cohere-transcribe-2.0-nano`
  - `model_nano_revision`: `d99838e261282b5198596c33d7a106ca66230ff0`
  - `model_nano_sha256`: `4b59b6cec716eb988ac7e2e519293d42c5ddd6c615f58914849508f6d2bedc14`
  - `model_nano_license`: `Apache-2.0`
  - `model_nano_approved`: `true`
  - `model_2b_id`: `CohereLabs/cohere-transcribe-2.0`
  - `model_2b_revision`: `e7a14c47621a0b2f905fe22e42f601ac0e218201`
  - `model_2b_sha256`: `fa297096a0ca09110b7d21c89a8987ed5e8bfbd377809221dd45f0da11319e30`
  - `model_2b_license`: `Apache-2.0`
  - `model_2b_approved`: `true`

### Step 3: Build/push CohearMailTranscriber app images on top of shared base images

Workflow: [manual-cohear-mail-image-build.yml](../.github/workflows/manual-cohear-mail-image-build.yml)

Inputs:

- `model_set`: `all`
- `compute_mode`: `all`
- `image_version`: `0.1.0`
- `image_repository`: `ghcr.io/lhol/cohear-mail-transcriber-app`
- `cohear_base_image_repository`: `ghcr.io/lhol/cohear-mail-transcriber`
- `push_images`: `true`
- `publish_mode`: `manual`
- `generate_sbom`: `true`
- `generate_provenance`: `true`
- `sign_images`: `false`

### Step 4: Security rebuild check

Workflow: [container-security-rebuild-check.yml](../.github/workflows/container-security-rebuild-check.yml)

- Trigger manually after publication.
- If it fails, rebuild affected variants with the same taxonomy and a new patch image version.
