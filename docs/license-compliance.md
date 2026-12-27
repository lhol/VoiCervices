# License Compliance Baseline

## Purpose and Scope

This document records the repository evidence used for the initial MIT-target license
baseline. It is an engineering compliance record, not a legal opinion or a guarantee
that every redistributed artifact is compliant.

The baseline covers project-owned source and the directly declared dependencies and
runtime components visible in the repository. Transitive packages, downloaded model
weights, externally cloned source, container contents, and binary distributions require
separate verification before release.

## License Baseline

- **Project license target:** MIT for project-owned code.
- **Root artifact:** `LICENSE` contains the MIT license text for project-owned code.
- **Distribution model:** Source repository, container images, local executables,
  installers, and optional downloaded models/binaries. These distribution modes have
  different third-party and packaging obligations.
- **Third-party rule:** The project license does not replace upstream or component
  licenses. Third-party terms continue to apply when their code, binaries, images,
  models, or documentation are distributed.
- **Compatibility status:** The repository has no evidence of a project-level conflict
  that would prevent the MIT-target baseline. This is not a legal determination.

## Repository Evidence

- `CohearMailTranscriber/CohearMailTranscriber.csproj` declares MailKit 5.1.0.
- Python requirements files declare FastAPI, Uvicorn, HTTPX, python-multipart,
  WebSockets, Wyoming, and PySilero VAD at the versions or ranges recorded in
  `THIRD_PARTY_NOTICES.md`.
- Dockerfiles reference Microsoft .NET SDK/runtime 8.0, Python 3.12, Debian Bookworm,
  FFmpeg, Tini, PyTorch, Transformers, Safetensors, NumPy, and system packages.
- Container files also reference upstream `cohear` and `fast-cohear-transcribe` source
  repositories and model downloads. Their licenses and exact redistributed contents
  must be verified at the pinned or selected upstream revision.
- Installer scripts download FFmpeg for Linux and Windows. The downloaded binary is
  not a project-owned artifact and is not licensed by the project `LICENSE`.
- Model files and model metadata are not included in the repository as a complete
  baseline. The repository documents Hugging Face model downloads and separate model
  repositories, so model-specific terms require review before redistribution.

## Third-Party Inventory

The working inventory is maintained in `THIRD_PARTY_NOTICES.md`. It contains only
directly evidenced components and clearly labels license/notice fields that still need
upstream verification.

The distributable third-party license text bundle is maintained in
`third_party_licenses/` and must be kept in sync with `THIRD_PARTY_NOTICES.md`.
Build scripts package this directory into release image artifacts under
`/licenses/third_party`.

Required verification before a release:

1. Resolve the exact license and notice text for every direct package/component.
2. Generate a complete transitive dependency list for each build and container variant.
3. Record exact source/build revisions and downloaded artifact versions.
4. Add upstream copyrights and required notices to `THIRD_PARTY_NOTICES.md`.
5. Reconcile container base images and apt packages, including package copyright files
   where required.
6. Verify model licenses and redistribution terms for every model shipped or bundled.
7. Verify upstream redistribution permission for any cloned source repository that
   does not expose a clear root license file in authoritative upstream evidence.

## Restrictions for Distributed Models and Images

- Model weights: record the source repository, model identifier, revision/checksum,
  license, usage restrictions, and redistribution permission for every packaged model.
- Container images: list the final base image and all added binaries, packages, source
  archives, scripts, and model files. Attribution and source obligations must follow
  each component's terms.
- Downloaded binaries: record origin, exact version/build, checksum or signature
  evidence, and upstream license/notice files. Current FFmpeg download paths are
  supply-chain inputs and remain outside the project-owned MIT baseline.
- Repackaging: do not imply that containerization or bundling changes upstream license
  obligations. Verify notices and source access requirements for the actual artifact.

## Compliance Process

- **Verification cadence:** At least once per release candidate and whenever a
  dependency, container base, upstream source revision, binary, model, or installer
  changes.
- **Owner:** `SEC-LIC` for the license inventory and release decision.
- **Release gate:**
  - `LICENSE` identifies project-owned code and the third-party boundary.
  - `THIRD_PARTY_NOTICES.md` names direct components and has no unresolved
    placeholder in the final release section.
  - Direct and transitive inventories are complete for each build variant.
  - Model licenses and image contents are recorded.
  - Required notices and source information are included in each distribution artifact.
  - Any mismatch or missing upstream evidence is tracked as a release blocker.
- **CI integration target:** Automate dependency/SBOM generation, license classification,
  digest pinning, and checks that the root license and third-party notices are present.

## SPDX and LicenseRef (Terminology)

- **SPDX** is a standard identifier format for software licenses (for example `MIT`,
  `Apache-2.0`, `BSD-3-Clause`) and for software bill of materials metadata.
- **LicenseRef-...** is a custom SPDX reference used when a license does not have a
  canonical SPDX identifier yet or when a project-specific license expression is needed.
- In this repository, SPDX terms are used in release/build documentation and metadata
  planning, but a complete transitive SPDX mapping is still part of the final release
  gate.
