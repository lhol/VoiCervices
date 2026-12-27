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

- image kind: `base|api` (default: `base`)
- model set: `mapped|nano|2b|both`
- compute mode: `cpu|cpu-gpu`
- semantic version: `major.minor.patch`
- repository: target image repository

### Example: Linux/macOS dry run

```bash
./scripts/image-build-linux.sh \
  --image-kind base \
  --model-set mapped \
  --compute-mode cpu \
  --image-version 0.1.0 \
  --dry-run
```

### Example: Windows dry run

```powershell
.\scripts\image-build-windows.ps1 `
  -ImageKind base `
  -ModelSet mapped `
  -ComputeMode cpu `
  -ImageVersion 0.1.0 `
  -DryRun
```

### API-on-Base build example

```bash
./scripts/image-build-linux.sh \
  --image-kind api \
  --model-set mapped \
  --compute-mode cpu \
  --image-version 0.1.0 \
  --image-repository ghcr.io/lhol/cohear-mail-transcriber-api \
  --cohear-base-image ghcr.io/lhol/cohear-mail-transcriber:mapped-cpu-v0.1.0 \
  --dry-run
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
- `image_kind`: `base|api`
- `compute_mode`: `cpu|cpu-gpu|all`
- `image_version`
- `image_repository`
- `cohear_base_image_repository` (used when `image_kind=api`)
- `push_images` (optional publish)
- `publish_mode`: `manual` or `tagged-release`
- model approval and digest/license inputs for `nano`, `2b`, `both`
- `generate_sbom`
- `generate_provenance` (requires `push_images=true`)
- `sign_images` (requires `push_images=true`)

### Publish modes

- `manual`: run from any selected ref for ad-hoc image builds or refreshes.
- `tagged-release`: requires running from a `v<semver>` tag and requires `image_version` to match the tag version.

## Immutable Tags and Rollback

- Release images must use immutable tags in this form:
  - `<repository>:<model-set>-<compute-mode>-v<semver>`
- `latest`-style aliases are pointers only and are not rollback targets.
- Rollback must reference a previous immutable semver tag and digest.
- For each release, keep these artifacts:
  - `build-metadata.json`
  - `buildx-metadata.json`
  - `image-digest.txt`
  - `sbom.spdx.json` (if enabled)
  - license manifests under `dist/.../licenses/`

Recommended rollback procedure:

1. Select the previously validated immutable tag + digest.
2. Verify its retained metadata/license artifacts.
3. Re-point deployment manifests to that immutable reference.
4. Record rollback reason and target digest in release notes.

### What the workflow does

1. builds a matrix from selected model-set and compute-mode values;
2. invokes `scripts/image-build-linux.sh` per matrix entry with `image_kind`;
3. applies Buildx cache settings by matrix scope; and
4. uploads generated `build-metadata.json` artifacts per variant.

## Release Note

Use the manual workflow for:

- image publication tied to a release; and
- independent image refreshes caused by upstream base-package or dependency updates.
