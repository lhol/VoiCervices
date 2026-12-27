# Feature 002 - One-Drive-Docker-Install (multi-image + registry-ready)

## Goal

Provide a unified build/release pipeline plus local scripts that generate container images for all required model/compute combinations and can be published to an open registry.

## Required Outputs

- GitHub Actions job(s) for matrix builds.
- Local scripts for Linux/Windows/macOS with same options.
- Image variants:
  - model set: `none(mapped)`, `nano`, `2b`, `both`
  - compute set: `cpu`, `cpu-gpu`
- One authoritative ENV reference file with examples.
- Embedded license information in images and publish artifacts.

## Implementation Plan

1. Define canonical image naming/tagging convention.
2. Create build matrix schema (`model_set x compute_mode x platform`).
3. Implement local parity scripts:
   - `scripts/image-build-linux.sh`
   - `scripts/image-build-macos.sh`
   - `scripts/image-build-windows.ps1`
4. Implement GitHub workflow matrix with caching + provenance/SBOM metadata.
5. Add image-level license packaging:
   - app license (MIT target)
   - third-party NOTICE bundle
   - model license references
6. Add registry publish plan:
   - public registry target(s)
   - authentication + signing strategy
   - immutable tags + release tagging

## Design Notes

- `none(mapped)` images must run without bundled model weights and require explicit model volume mapping.
- `both` images must include both model families only if redistribution terms permit it; otherwise produce pull-on-first-run behavior.
- `cpu-gpu` variants must clearly declare host requirements (NVIDIA runtime/toolkit).

## Canonical Image Variant Taxonomy and Tags

### Taxonomy

The build matrix is authoritative and uses two required dimensions:

| Dimension | Canonical value | Meaning |
|---|---|---|
| Model set | `mapped` | No model weights are bundled. A host model directory must be mounted. This is the implementation spelling for `none(mapped)` in the task checklist. |
| Model set | `nano` | The nano model family is bundled or preloaded in the image only after the model license and redistribution path are approved. |
| Model set | `2b` | The 2B model family is bundled or preloaded in the image only after the model license and redistribution path are approved. |
| Model set | `both` | Both nano and 2B model families are present or available through the approved image-loading policy. |
| Compute mode | `cpu` | CPU-only runtime. No NVIDIA device or CUDA-capable image payload is required. |
| Compute mode | `cpu-gpu` | GPU-capable runtime. The image contains or can resolve the required CUDA/Cohear components and expects an NVIDIA host. |

F002-T02 is responsible for the exact model inclusion and license policy. F002-T01 defines only the identifiers that every later build, script, workflow, and release artifact must consume. `none(mapped)` is a human description, not a tag token.

### Repository and tag format

- Canonical repository: `ghcr.io/lhol/cohear-mail-transcriber`
- Registry, namespace, and repository may be supplied by build variables, but the repository name and tag grammar below are fixed:

  ```text
  <registry>/<namespace>/cohear-mail-transcriber:<model_set>-<compute_mode>-v<major>.<minor>.<patch>
  ```

- Build variables:
  - `MODEL_SET=mapped|nano|2b|both`
  - `COMPUTE_MODE=cpu|cpu-gpu`
  - `IMAGE_VERSION=<major>.<minor>.<patch>`
- `IMAGE_VERSION` uses stable SemVer form only: `<major>.<minor>.<patch>`, where each component is a non-negative decimal integer with no leading zeroes except `0` itself. Prerelease and build metadata suffixes are not permitted in a published image tag.
- SHA aliases use exactly 12 lowercase hexadecimal characters; uppercase or longer/shorter SHA tokens are invalid.
- SHA aliases are pointers and are not immutable rollback targets. The 12-character SHA must be collision-checked against the repository at release automation time; a collision that resolves to multiple commits must fail the build rather than publish an ambiguous tag.
- Exact immutable examples:
  - `ghcr.io/lhol/cohear-mail-transcriber:mapped-cpu-v1.0.0`
  - `ghcr.io/lhol/cohear-mail-transcriber:nano-cpu-gpu-v1.0.0`
- Rolling development aliases, only in development/CI:
  - `<model_set>-<compute_mode>-dev`
  - `<model_set>-<compute_mode>-sha-<12-character commit SHA>`
- Release aliases:
  - `<model_set>-<compute_mode>-latest` is a pointer only and must never be the immutability or rollback target.
- A Git SHA tag and a semver tag must always reference the same manifest digest for a successful CI build.

The build scripts must reject any `MODEL_SET` or `COMPUTE_MODE` value outside this taxonomy. They must not generate a tag by substituting ad hoc words such as `gpu-only`, `nvidia`, or `full`.

### OCI platform rules

- Canonical OCI platforms are `linux/amd64` and `linux/arm64`.
- `linux/amd64` and `linux/arm64` CPU variants should be published as a single multi-platform manifest when both platform builds succeed.
- `cpu-gpu` variants are Linux/amd64 baseline images for F002. They must not advertise `linux/arm64` support in a manifest or README.
- Buildx platform-specific artifacts must use tags with the same model/compute suffix, plus an internal build suffix only when debugging. A published release tag must point to the multi-platform manifest or the supported single-platform manifest, never a temporary builder cache artifact.

Required OCI labels:

```text
org.opencontainers.image.title=cohear-mail-transcriber
org.opencontainers.image.source=https://github.com/lhol/VoiCervices
org.opencontainers.image.version=<IMAGE_VERSION>
org.opencontainers.image.revision=<commit SHA>
org.opencontainers.image.licenses=<approved SPDX expression>
io.cohear.model-set=mapped|nano|2b|both
io.cohear.compute-mode=cpu|cpu-gpu
io.cohear.platform=<linux/amd64|linux/arm64>
```

F002-T05 owns the license metadata content. F002-T01 requires only that the labels exist and use these exact keys and values.

## Compatibility and Host Requirements Matrix

| Model set | Compute mode | OCI platform | Build support | Runtime host support | Required host features |
|---|---|---|---:|---|---|
| `mapped` | `cpu` | `linux/amd64` | Required | Docker/Podman-compatible amd64 host | 64-bit Linux, Windows with WSL2, or macOS; at least 4 CPU cores; at least 8 GiB RAM; Docker Engine/Compose or an approved Podman setup; model directory mounted by the operator |
| `mapped` | `cpu` | `linux/arm64` | Required | Docker/Podman-compatible arm64 host | 64-bit Linux or macOS on arm64; at least 4 CPU cores; at least 8 GiB RAM; Docker Engine/Compose or an approved Podman setup; model directory mounted by the operator |
| `nano` | `cpu` | `linux/amd64` | Required | Docker/Podman-compatible amd64 host | Same CPU host baseline plus enough disk for the approved nano image payload and model license |
| `nano` | `cpu` | `linux/arm64` | Required | Docker/Podman-compatible arm64 host | Same CPU host baseline plus enough disk for the approved nano image payload and model license |
| `2b` | `cpu` | `linux/amd64` | Required | Docker/Podman-compatible amd64 host | At least 8 CPU cores or 4 cores with a documented workload limit; at least 16 GiB RAM; enough disk for the approved 2B payload |
| `2b` | `cpu` | `linux/arm64` | Required | Docker/Podman-compatible arm64 host | At least 8 CPU cores or 4 cores with a documented workload limit; at least 16 GiB RAM; enough disk for the approved 2B payload |
| `both` | `cpu` | `linux/amd64` | Required | Docker/Podman-compatible amd64 host | 8 CPU cores; at least 24 GiB RAM; enough disk for both approved model payloads |
| `both` | `cpu` | `linux/arm64` | Required | Docker/Podman-compatible arm64 host | 8 CPU cores; at least 24 GiB RAM; enough disk for both approved model payloads |
| `mapped` | `cpu-gpu` | `linux/amd64` | Required | Linux amd64 or Windows x64 through WSL2 with NVIDIA Docker support | NVIDIA driver compatible with `nvidia/cuda:13.0.2-runtime-ubuntu24.04`; an NVIDIA GPU with compute capability 7.5 or newer; NVIDIA Container Toolkit or Docker Desktop WSL2 GPU integration; `gpus: all` or equivalent runtime reservation; at least 8 GiB host RAM; mounted model directory |
| `nano` | `cpu-gpu` | `linux/amd64` | Required | Linux amd64 or Windows x64 through WSL2 with NVIDIA Docker support | Same CUDA, GPU architecture, and runtime requirements as `mapped`, plus at least 8 GiB free GPU memory and enough disk for the approved nano payload |
| `2b` | `cpu-gpu` | `linux/amd64` | Required | Linux amd64 or Windows x64 through WSL2 with NVIDIA Docker support | Same CUDA, GPU architecture, and runtime requirements as `mapped`, plus at least 16 GiB host RAM and 16 GiB free GPU memory, plus enough disk for the approved 2B payload |
| `both` | `cpu-gpu` | `linux/amd64` | Required | Linux amd64 or Windows x64 through WSL2 with NVIDIA Docker support | Same CUDA, GPU architecture, and runtime requirements as `mapped`, plus at least 24 GiB host RAM and 24 GiB free GPU memory, plus enough disk for both approved payloads |
| Any | `cpu-gpu` | `linux/arm64` | Unsupported for F002 baseline | Not published | Do not claim or build GPU support until a separately reviewed CUDA/Cohear baseline exists |

### Host preflight contract

Every GPU launcher must perform, or direct the operator to perform, these checks before start:

1. Confirm that Docker/Podman exposes the NVIDIA runtime or GPU device.
2. Confirm the host NVIDIA driver and container runtime can run the CUDA version selected for the image.
   For F002, the baseline GPU image is `nvidia/cuda:13.0.2-runtime-ubuntu24.04`; the NVIDIA GPU must report compute capability 7.5 or newer.
3. Confirm that the selected model set fits the available RAM/VRAM and writable model/disk paths.
   Fail before start unless free GPU memory is at least 8 GiB for `nano`, 16 GiB for `2b`, or 24 GiB for `both`.
4. For `mapped`, confirm that `COHEAR_MODEL_PATH` or its OS-specific override resolves to a readable host model directory.
5. Refuse to start `cpu-gpu` on an unsupported `linux/arm64` host; surface the CPU variant or a future GPU arm64 variant rather than silently falling back.

CPU launch may run without NVIDIA components. `cpu-gpu` launch must never silently fall back to CPU after a device check fails.

## Deliverables

- CI workflow(s) for matrix image build + optional publish.
- Cross-platform local scripts with identical flags.
- ENV reference document with complete key list and examples.
- License/attribution artifacts included in container filesystem and release docs.

## Acceptance Criteria

- Any supported host can build the same image variants locally.
- CI can reproduce all variants deterministically.
- Images are publishable to a public registry with correct license metadata.
