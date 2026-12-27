# Third-Party Notices

This file is an initial attribution and compliance baseline. It identifies components
that are evidenced by repository manifests, Dockerfiles, scripts, or reviewed
documentation. It does not assert upstream license terms until each component's
license and notice files have been verified from the authoritative source or package.

The root `LICENSE` applies to project-owned code only. Third-party licenses and
redistribution terms continue to apply.

## Distributed License Text Bundle

The repository-maintained distributable third-party license text bundle is located in:

- `third_party_licenses/`

It is packaged into release images under `/licenses/third_party` by build scripts.
When adding or changing shipped third-party software, update both this notice file and
the corresponding entries/texts in `third_party_licenses/`.

## Directly Evidenced Dependencies

| Component | Evidence | Declared version or range | License/notice status |
|---|---|---|---|
| MailKit | `CohearMailTranscriber/CohearMailTranscriber.csproj` | 5.1.0 | Mapped to MIT license text bundle entry |
| FastAPI | Unified and simple Python requirements | 0.115.6 | Mapped to MIT license text bundle entry |
| Uvicorn | Unified and simple Python requirements | 0.34.0 | Mapped to BSD-3-Clause license text bundle entry |
| HTTPX | Unified Python requirements | 0.28.1 | Mapped to BSD-3-Clause license text bundle entry |
| python-multipart | Unified and simple Python requirements | 0.0.20 | Mapped to Apache-2.0 license text bundle entry |
| WebSockets | Simple Python requirements | 14.1 | Mapped to BSD-3-Clause license text bundle entry |
| Wyoming | Simple and VAD/streaming requirements | 1.6.1 or >=1.7,<2 | Mapped to MIT license text bundle entry |
| PySilero VAD | VAD and Wyoming requirements | >=2,<3 | Mapped to MIT license text bundle entry |
| PyTorch | `VoiceContainer/cohere-transcribe-containers/fast-cohere-transcribe/Dockerfile` | 2.15.0+cpu | Upstream license text bundled; full upstream redistribution conditions still require release verification |
| Transformers | Same Dockerfile; pinned Git archive commit | commit 99072df78023800debf516bf7f37b92ba39ebfeb | Mapped to Apache-2.0 license text bundle entry |
| Safetensors | Same Dockerfile | 0.8.0 | Mapped to Apache-2.0 license text bundle entry |
| NumPy | Same Dockerfile | Unpinned in Dockerfile | Upstream license text bundled; release-specific transitive verification still required |
| FFmpeg | Dockerfiles and mail-transcriber setup scripts | System package or downloaded latest release/build | Binary-specific license/notice evidence not yet verified |

## Evidenced Runtime and Build Components

| Component | Evidence | Release/variant status |
|---|---|---|
| .NET SDK/runtime 8.0 | `CohearMailTranscriber/Dockerfile` | License/notice attribution for final image remains to be completed |
| Python 3.12 | Multiple Dockerfiles | Base-image and package notices remain to be completed |
| Debian Bookworm | Cohear container build/runtime | System package attribution inventory remains to be completed |
| Debian/Python slim variants | Python container Dockerfiles | Final package inventory remains to be completed |
| NVIDIA CUDA runtime | GPU Compose configuration and repository documentation | CUDA image/package terms and final contents remain to be verified |
| Tini | Simple transcription container Dockerfile | Upstream license/notice text not yet verified |
| Debian/Ubuntu system packages | Dockerfiles and installer scripts | Exact package licenses are image/platform dependent |

## Evidenced External Source and Model Components

| Component | Evidence | Required follow-up |
|---|---|---|
| `cohear` upstream | `VoiceContainer/cohere-transcribe-containers/cohear/Dockerfile` clones `https://github.com/5z3f/cohear.git` | Verify upstream license, selected `COHEAR_REF`, exact source revision, and any required notices |
| `fast-cohere-transcribe` upstream | Fast Dockerfile clones `https://github.com/nocdn/fast-cohere-transcribe.git` | Verify upstream license, selected `FAST_COHERE_REF`, exact revision, and required notices |
| Cohere transcribe model repositories | Repository scripts and READMEs | Verify model license, allowed uses, source checksum, and redistribution terms |
| Hugging Face CLI/downloaded model artifacts | Download scripts and container documentation | Verify each model and tokenizer license plus any separate artifact terms |

## Transitive and Final-Artifact Completion Placeholders

The following sections are required completion work and are not yet supported as
release-ready evidence:

- **.NET transitive packages:** Generate the restore list and resolved package licenses
  for each project and target.
- **Python transitive packages:** Generate resolved package lists and licenses for each
  requirements file and container build.
- **Container package inventory:** Record OS packages, base-image packages, pip/NuGet
  packages, and their exact versions for every final image.
- **Application binaries:** Record exact FFmpeg, upstream source, and model builds
  actually shipped or downloaded.
- **Generated SBOM:** Attach or publish an SBOM for each release artifact.
- **Required upstream notices:** Insert the exact notice text and copyright statements
  obtained from verified upstream/package metadata.

Until those placeholders are completed with evidence, they must remain visible in
release review and must not be represented as a completed transitive-license audit.

## Current Bundle Coverage Snapshot

The `third_party_licenses/` bundle currently includes mapped distributable license
texts for:

- MIT-covered components (MailKit, FastAPI, Wyoming, PySilero VAD baseline mapping)
- BSD-3-Clause components (Uvicorn, HTTPX, WebSockets baseline mapping)
- Apache-2.0 components (Cohere models, python-multipart, Transformers, Safetensors, cohear upstream)

Still pending before final release distribution:

- fast-cohere-transcribe upstream project does not currently expose a clear root
  repository license file in observed evidence; legal verification for source
  redistribution remains required
