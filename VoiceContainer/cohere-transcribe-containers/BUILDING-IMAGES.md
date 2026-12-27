# Building and Rebuilding Images (Manual Release Flow)

This document describes how to use:

1. local cross-platform image build scripts; and
2. the manual GitHub Actions matrix workflow.

The workflow is intentionally **manual only**. Image builds are not tied to every source release and may also be run for base-image/package refreshes.

## 1) Local Script Usage

Scripts:

- `scripts/image-build-linux.sh`
- `scripts/image-build-macos.sh`
- `scripts/image-build-windows.ps1`

They share the same contract:

- model set: `mapped|nano|2b|both`
- compute mode: `cpu|cpu-gpu`
- semantic version: `major.minor.patch`
- repository: target image repository

### Example: Linux/macOS dry run

```bash
./scripts/image-build-linux.sh \
  --model-set mapped \
  --compute-mode cpu \
  --image-version 0.1.0 \
  --dry-run
```

### Example: Windows dry run

```powershell
.\scripts\image-build-windows.ps1 `
  -ModelSet mapped `
  -ComputeMode cpu `
  -ImageVersion 0.1.0 `
  -DryRun
```

### Output artifacts

Every run writes:

- `dist/<model-set>-<compute-mode>-v<version>/build-metadata.json`
- `dist/<model-set>-<compute-mode>-v<version>/licenses/manifest.json`
- `dist/<model-set>-<compute-mode>-v<version>/licenses/models/manifest.json`

Bundled-model variants also emit per-model `LICENSE.txt` and `NOTICE.txt` under:

- `dist/.../licenses/models/<safe-model-id>/`

## 2) Manual GitHub Workflow Usage

Workflow:

- `.github/workflows/manual-image-matrix-build.yml`

Trigger:

- **workflow_dispatch only** (manual start from GitHub Actions UI).

No automatic triggers are configured:

- no `push`
- no `pull_request`
- no scheduled trigger

### Manual run inputs

- `model_set`: `mapped|nano|2b|both|all`
- `compute_mode`: `cpu|cpu-gpu|all`
- `image_version`
- `image_repository`
- `push_images` (optional publish)
- model approval and digest/license inputs for `nano`, `2b`, `both`

### What the workflow does

1. builds a matrix from selected model-set and compute-mode values;
2. invokes `scripts/image-build-linux.sh` per matrix entry;
3. applies Buildx cache settings by matrix scope; and
4. uploads generated `build-metadata.json` artifacts per variant.

## Release Note

Use the manual workflow for:

- image publication tied to a release; and
- independent image refreshes caused by upstream base-package or dependency updates.
