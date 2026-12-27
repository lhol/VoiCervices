# F002-T07 Validation Report

Date: 2026-12-27  
Scope: End-to-end validation for Feature 002 task F002-T07.

## Validation Matrix (Current)

| Area | Result | Evidence |
|---|---|---|
| Linux/macOS script syntax checks | PASS | `bash -n` on `scripts/image-build-linux.sh` and `scripts/image-build-macos.sh` |
| Linux matrix dry-run across all model-set x compute-mode combinations | PASS | `--dry-run` succeeded for `mapped|nano|2b|both` × `cpu|cpu-gpu` with required model inputs |
| Windows script dry-run | PASS | `image-build-windows.ps1 -DryRun` for representative variants (`mapped/cpu`, `both/cpu-gpu`) |
| Manual CI workflow contract checks | PASS | Workflow remains `workflow_dispatch` only and enforces publish mode rules |
| Real local image build and startup smoke test (`mapped/cpu`) | PASS | Built `ghcr.io/lhol/cohear-mail-transcriber:mapped-cpu-v0.1.4` and verified `/health` returns HTTP 200 |
| Registry publish dry-run against target open registry | PENDING MANUAL RUN | Requires manual `workflow_dispatch` run in GitHub with `push_images=true` to validate registry-path behavior in target environment |

## Resolved Build Blocker

The previous local build blocker was resolved by updating the `cohear` release build stage toolchain:

- CPU release build stage now uses Ubuntu 24.04 in [Dockerfile.release](../VoiceContainer/cohere-transcribe-containers/cohear/Dockerfile.release).
- The same base alignment was applied to [Dockerfile](../VoiceContainer/cohere-transcribe-containers/cohear/Dockerfile).

Before fix, build failed with:

- `fatal error: format: No such file or directory`
- `'contains' is not a member of 'std::ranges'`

After fix, the image build and runtime startup check passed.

## Current Status

- Local validation requirements are satisfied.
- The remaining F002-T07 gap is an intentional manual CI/public-registry verification run, consistent with the manual-only workflow policy.

## Required Manual Completion Step

Run `.github/workflows/manual-image-matrix-build.yml` in GitHub Actions with:

- `model_set=all`
- `compute_mode=all`
- `push_images=true` for a controlled registry dry-run/verification window

Then attach resulting artifacts and execution evidence to this report and close F002-T07.
