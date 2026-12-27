# F002-T07 Validation Report

Date: 2026-12-27  
Scope: End-to-end validation for Feature 002 task F002-T07.

## Validation Matrix

| Area | Result | Evidence |
|---|---|---|
| Linux/macOS script syntax checks | PASS | `bash -n` on `scripts/image-build-linux.sh` and `scripts/image-build-macos.sh` |
| Linux matrix dry-run across all model-set x compute-mode combinations | PASS | `--dry-run` succeeded for `mapped|nano|2b|both` × `cpu|cpu-gpu` with required model inputs |
| Windows script dry-run | PASS | `image-build-windows.ps1 -DryRun` for representative variants (`mapped/cpu`, `both/cpu-gpu`) |
| Manual CI workflow contract checks | PASS | Workflow remains `workflow_dispatch` only and enforces publish mode rules |
| Real local image build and startup smoke test (`mapped/cpu`) | FAIL (blocked) | Build failed compiling upstream `cohear` in `cohear/Dockerfile.release` |
| Registry publish dry-run against target open registry | BLOCKED | Cannot validate publish path until successful image build artifact exists |

## Blocking Failure Details

During real local build of `ghcr.io/lhol/cohear-mail-transcriber:mapped-cpu-v0.1.3`, the build failed in the upstream C++ compilation stage:

- `fatal error: format: No such file or directory`
- `'contains' is not a member of 'std::ranges'`

The failing step is the `cohear` build within [Dockerfile.release](../VoiceContainer/cohere-transcribe-containers/cohear/Dockerfile.release), currently based on Debian Bookworm toolchain (`g++-12`).

## Impact

- F002-T07 cannot be marked complete.
- F003 tasks that depend on validated image build/publish flow remain gated by this blocker.

## Recommended Next Step

Create and execute a follow-up fix task to align the container build toolchain with upstream `cohear` C++ requirements, then rerun this report's full validation sequence.
