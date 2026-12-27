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

## Workflow Trigger Policy

- Image matrix builds are **manual only** and must use `workflow_dispatch`.
- No `push`, `pull_request`, or scheduled trigger may start image builds automatically.
- This supports two required operating modes:
  1. feature/code releases without image publication;
  2. image refresh runs caused by upstream base-package updates.
- The manual workflow must accept operator-selected matrix scope and publish mode, so only required variants are built.
- In `tagged-release` mode, the workflow must validate that the selected tag matches `v<image-version>` and publish only immutable semver tags.

## Design Notes

- `none(mapped)` images must run without bundled model weights and require explicit model volume mapping.
- `both` images must include both model families only after each family's independent redistribution approval and digest verification pass; no pull-on-first-run substitute is permitted.
- `cpu-gpu` variants must clearly declare host requirements (NVIDIA runtime/toolkit).

## Canonical Image Variant Taxonomy and Tags

### Taxonomy

The build matrix is authoritative and uses two required dimensions:

| Dimension | Canonical value | Meaning |
|---|---|---|
| Model set | `mapped` | No model weights are bundled. A host model directory must be mounted. This is the implementation spelling for `none(mapped)` in the task checklist. |
| Model set | `nano` | The nano model family is bundled in the image only after the model license and redistribution path are approved. |
| Model set | `2b` | The 2B model family is bundled in the image only after the model license and redistribution path are approved. |
| Model set | `both` | Both nano and 2B model families are bundled only after each family's independent approval and digest verification pass. |
| Compute mode | `cpu` | CPU-only runtime. No NVIDIA device or CUDA-capable image payload is required. |
| Compute mode | `cpu-gpu` | GPU-capable runtime. The image contains or can resolve the required CUDA/Cohear components and expects an NVIDIA host. |

F002-T02 is responsible for the exact model inclusion and license policy. F002-T01 defines only the identifiers that every later build, script, workflow, and release artifact must consume. `none(mapped)` is a human description, not a tag token.

## Shared Build Metadata and Manifest Policy

F002-T03 and F002-T04 must consume one machine-readable build contract; scripts and CI must not maintain separate variant lists. The contract is generated from the canonical taxonomy in F002-T01 and has the same meaning in local builds and GitHub Actions.

### Authoritative build contract

Each build invocation must resolve exactly these inputs:

| Key | Type | Required | Allowed values or format | Consumer |
|---|---|---:|---|---|
| `MODEL_SET` | string | Yes | `mapped`, `nano`, `2b`, `both` | scripts, Docker build args, OCI labels, manifest |
| `COMPUTE_MODE` | string | Yes | `cpu`, `cpu-gpu` | scripts, Docker build args, OCI labels, manifest |
| `IMAGE_VERSION` | SemVer string | Yes | `<major>.<minor>.<patch>` | OCI `org.opencontainers.image.version`, release tags |
| `IMAGE_REPOSITORY` | string | Yes | Registry/namespace/repository; default `ghcr.io/lhol/cohear-mail-transcriber` | local build and publish |
| `IMAGE_REVISION` | string | Yes | Full Git commit SHA | OCI `org.opencontainers.image.revision`, metadata |
| `IMAGE_PLATFORMS` | ordered list | Yes | CPU: `linux/amd64,linux/arm64`; GPU: `linux/amd64` | Buildx and final manifest |
| `LICENSE_MANIFEST` | path | Yes | Repository-relative path to the image license manifest source | Docker build, image label, release artifact |

Build tools must fail before a Docker build or registry action when:

- `MODEL_SET` or `COMPUTE_MODE` is unknown.
- `IMAGE_VERSION` is not canonical SemVer.
- a GPU build requests `linux/arm64`.
- a bundled-model variant does not pass the model-inclusion gate in this section.
- a license manifest is missing or omits an exact SPDX expression or upstream notice source for a bundled component.

### Generated build manifest

F002-T03 must write a build manifest at `dist/<model_set>-<compute_mode>-v<IMAGE_VERSION>/build-metadata.json`. F002-T04 must place the same data at the release-artifact root for each matrix combination. The JSON must contain these stable fields:

```json
{
  "schema_version": "1",
  "model_set": "mapped",
  "compute_mode": "cpu",
  "image_version": "1.0.0",
  "image_revision": "<full-git-sha>",
  "image_repository": "ghcr.io/lhol/cohear-mail-transcriber",
  "platforms": ["linux/amd64", "linux/arm64"],
  "model_inclusion": "operator-mapped",
  "model_ids": [],
  "license_manifest": "/licenses/manifest.json",
  "image_tag": "ghcr.io/lhol/cohear-mail-transcriber:mapped-cpu-v1.0.0"
}
```

Rules for the manifest:

- `schema_version` is fixed at `1` for F002.
- `model_inclusion` is one of `operator-mapped`, `bundled-nano`, `bundled-2b`, `bundled-both`, and must agree with `model_set`.
- `model_ids` contains the canonical repository/model identifiers actually included or mapped; it is `[]` for `mapped`.
- `platforms` contains only canonical OCI platform strings and matches the platform rules above.
- `image_tag` is the exact canonical immutable release tag.
- `image_revision` is the full commit SHA; a platform-specific builder artifact must also inherit the same revision.
- The manifest must be included as a release artifact and copied into each image as `/metadata/build-metadata.json`.

The build manifest, immutable image tag, OCI labels, and image contents must be generated from the same values in one build invocation. Separate hand-written copies are prohibited.

## Model Inclusion Policy

The model set controls image payload behavior, not merely the tag name.

| `MODEL_SET` | Inclusion behavior | Build gate | Runtime behavior | `model_ids` |
|---|---|---|---|---|
| `mapped` | Bundle no model weights, tokenizer files, or model download payloads. | Build and publish may proceed only when no model artifact is copied under `/models`, `/app/models`, or another model payload directory. | Operator mounts a host model directory at `COHEAR_MODEL_PATH`; startup fails when the required mapped model is absent. | `[]` |
| `nano` | Bundle only the explicitly approved nano model artifacts. | `MODEL_NANO_APPROVED=true`, authoritative model ID and exact source revision, checksum, license SPDX expression or valid license identifier, redistribution approval, and notice source are all required. | Runtime selects the bundled nano model; it must not download a different model or silently fall back. | One canonical nano model ID |
| `2b` | Bundle only the explicitly approved 2B model artifacts. | `MODEL_2B_APPROVED=true`, authoritative model ID and exact source revision, checksum, license SPDX expression or valid license identifier, redistribution approval, and notice source are all required. | Runtime selects the bundled 2B model; it must not download a different model or silently fall back. | One canonical 2B model ID |
| `both` | Bundle only the separately approved nano and 2B model artifacts. | Both model-specific approval gates must pass independently; each model needs its own revision, checksum, license, redistribution approval, and notice. | Runtime exposes both model choices and must never treat a missing or unverified payload as present. | Two canonical model IDs |

For this policy, “none(mapped)” and `mapped` are synonymous. `none(mapped)` is descriptive documentation only and must not be written into tags, `MODEL_SET`, OCI labels, JSON fields, or environment variables.

### Mandatory model verification fields

F002-T03 and F002-T04 must surface model build inputs with these names:

```text
MODEL_NANO_ID
MODEL_NANO_REVISION
MODEL_NANO_SHA256
MODEL_NANO_LICENSE
MODEL_NANO_APPROVED

MODEL_2B_ID
MODEL_2B_REVISION
MODEL_2B_SHA256
MODEL_2B_LICENSE
MODEL_2B_APPROVED
```

Implementation rules:

- `*_ID` is the canonical source-repository/model identifier, not a display name.
- `*_REVISION` is an exact commit/revision or immutable artifact identifier; floating branches and mutable tags are forbidden.
- `*_SHA256` is the lowercase 64-character SHA-256 digest of the exact model artifact or archive.
- `*_LICENSE` is a verified SPDX expression when available, or `LicenseRef-<stable-name>` in the image license manifest with an authoritative source URL and retained notice text.
- `*_APPROVED` is `true` only after the SEC-LIC release check confirms redistribution and model-use terms.
- Multi-file model directories require a SHA-256 manifest with paths and digests. The top-level `*_SHA256` may be the digest of that manifest.
- Pull-on-first-run is not an image inclusion mechanism for F002. It is not a substitute for a bundled or explicitly mapped model and must not be described as successful bundling.

### Model inclusion decision

The build system must implement this order:

1. Validate the model set and compute mode.
2. For `mapped`, verify that no weight-bearing model artifacts are copied and emit an empty `model_ids` list.
3. For `nano`, `2b`, or `both`, verify each selected model approval, source revision, and digest.
4. Build a license manifest entry for every selected model.
5. Build the image and copy `/metadata/build-metadata.json`.
6. Label the image with `io.cohear.model-set` and `io.cohear.model-license-state`.
7. Publish only after the image labels and build manifest agree with `model_set`.

An unverified model license or digest is a hard build failure. The fallback is `mapped`, not an implicit model download or undeclared bundle.

## License Metadata and Injection Policy

License metadata must describe three independent components: project-owned application code, third-party dependencies, and bundled models.

### Required OCI labels

Local and CI builds must apply these labels:

```text
org.opencontainers.image.licenses=<SPDX expression for verified image software; use MIT for project-owned MIT baseline>
io.cohear.app-license=MIT
io.cohear.third-party-license-manifest=/licenses/THIRD_PARTY_NOTICES.md
io.cohear.model-license-state=none-mapped|verified-nano|verified-2b|verified-both
io.cohear.model-license-manifest=/licenses/models/manifest.json
io.cohear.license-manifest=/licenses/manifest.json
```

Label rules:

- `org.opencontainers.image.licenses` is not a catch-all model-license field. Use a valid SPDX expression for the verified software payload. The project baseline is `MIT`; add third-party SPDX expressions only after the exact package inventory is verified.
- `io.cohear.app-license=MIT` identifies the project-owned code and documentation license in `LICENSE`.
- `io.cohear.third-party-license-manifest` points to the in-image file containing third-party notices and attribution evidence.
- `io.cohear.model-license-state` must agree with `MODEL_SET`: `none-mapped` for `mapped`, `verified-nano` for `nano`, `verified-2b` for `2b`, and `verified-both` for `both`.
- `io.cohear.model-license-manifest=/licenses/models/manifest.json` is present for every image. For `mapped`, it must contain an empty `models` array and no model-weight license claim.
- `io.cohear.license-manifest=/licenses/manifest.json` is the machine-readable index for license-related image files.

The existing F002-T01 label keys remain mandatory:

```text
org.opencontainers.image.title
org.opencontainers.image.source
org.opencontainers.image.version
org.opencontainers.image.revision
org.opencontainers.image.licenses
io.cohear.model-set
io.cohear.compute-mode
io.cohear.platform
```

### Image filesystem injection points

F002-T05 must create and copy these paths in every final image:

| Path | Required content | `mapped` | Bundled model variants |
|---|---|---|---|
| `/licenses/LICENSE` | Exact project `LICENSE` text | Required | Required |
| `/licenses/THIRD_PARTY_NOTICES.md` | Third-party and system-package notices for the resolved image contents | Required | Required |
| `/licenses/manifest.json` | Machine-readable index with application, third-party, and model license entries | Required | Required |
| `/licenses/models/manifest.json` | Model license index; empty for `mapped` | Empty `models` array | One entry for `nano`/`2b`; two entries for `both` |
| `/licenses/models/<model-id>/LICENSE.txt` | Exact license text or authoritative license copy | Not present | Required for each bundled model |
| `/licenses/models/<model-id>/NOTICE.txt` | Attribution, usage constraints, and upstream notice text | Not present | Required for each bundled model |
| `/metadata/build-metadata.json` | Generated build manifest | Required | Required |

`<model-id>` must be a safe lowercase path component derived from the canonical model identifier. A build must reject identifiers that escape the `/licenses/models/` root or collide with another model.

The license files must be copies of repository/build inputs, not runtime-generated placeholders. Docker build args may supply a license source, revision, checksum, and target path, but they must not synthesize an upstream license. Missing source text fails the build.

### Release artifact injection points

F002-T05 and F002-T06 must publish these files alongside every image tag or release:

- `LICENSE`
- `THIRD_PARTY_NOTICES.md`
- `build-metadata.json`
- `licenses/manifest.json`
- `licenses/models/manifest.json`
- `sbom.spdx.json` or a supported SBOM format chosen by F002-T06
- Bundled model license and notice files, preserving the `/licenses/models/<model-id>/` layout

Release artifacts must use the exact image version and revision from the build invocation. The release manifest must list every model, license identifier, source URL, revision, and SHA-256 digest. A release with a bundled model and missing model notice fails the publish gate.

### JSON manifest shapes

The image license index must use this top-level shape:

```json
{
  "schema_version": "1",
  "app": {
    "license": "MIT",
    "file": "/licenses/LICENSE"
  },
  "third_party": {
    "file": "/licenses/THIRD_PARTY_NOTICES.md"
  },
  "models": "/licenses/models/manifest.json"
}
```

The model license index must use this shape:

```json
{
  "schema_version": "1",
  "models": [
    {
      "id": "<canonical-model-id>",
      "revision": "<exact-revision>",
      "sha256": "<64-character digest>",
      "license": "<SPDX expression or LicenseRef-name>",
      "source_url": "<authoritative-model-source-url>",
      "license_file": "/licenses/models/<safe-model-id>/LICENSE.txt",
      "notice_file": "/licenses/models/<safe-model-id>/NOTICE.txt",
      "redistribution_approved": true
    }
  ]
}
```

For `mapped`, `"models"` is exactly `[]`. No model entry may claim redistribution approval unless it passed SEC-LIC and the exact artifact digest is recorded.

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
