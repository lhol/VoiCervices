# Feature 003 Task Checklist

## Summary

- **Goal:** One-stop scripts for ENV generation and runtime start across Docker/Docker SBX/OpenShell/Podman.
- **Effort:** 8-12 team-days.
- **Depends on:** Feature 001 and Feature 002.

## Ordered Tasks

### F003-T01 - Define unified runtime abstraction
- [x] Define shared command contract: `check`, `prepare`, `run`, `status`, `logs`, `stop`.
- [x] Map backend-specific capabilities/limitations.
- **Effort:** 1 day
- **Dependencies:** F001 complete

### F003-T02 - Implement ENV generation engine
- [x] Create schema-driven ENV generation from profile inputs.
- [x] Add profile presets (`dev`, `test`, `prod`).
- [x] Add validation and conflict detection.
- **Effort:** 2 days
- **Dependencies:** F003-T01

### F003-T03 - Implement cross-platform launcher scripts
- [x] Linux shell script.
- [x] macOS shell script.
- [x] Windows PowerShell script.
- [x] Consistent command-line options and output format.
- **Effort:** 2-3 days
- **Dependencies:** F003-T02, F002 complete

### F003-T04 - Implement model bootstrap for mapped-model scenarios
- [x] Detect missing model assets for selected profile.
- [x] Download and verify required model artifacts/checksums.
- [x] Cache and re-use model downloads safely.
- **Effort:** 1-2 days
- **Dependencies:** F003-T03

### F003-T05 - Implement diagnostics and actionable failure handling
- [x] Preflight checks (container runtime, GPU support, file permissions, ports).
- [x] Structured error output with remediation hints.
- **Effort:** 1 day
- **Dependencies:** F003-T03, F003-T04

### F003-T06 - Add documentation and examples
- [x] Quick-start per OS and runtime backend.
- [x] ENV profile examples and command cookbook.
- **Effort:** 1 day
- **Dependencies:** F003-T05

### F003-T07 - Validate one-command onboarding path
- [x] Validate fresh-machine flow for each OS family.
- [x] Validate mapped-model and bundled-model scenarios.
- **Effort:** 1-2 days
- **Dependencies:** F003-T06

## Exit Criteria

- [x] One command can generate ENV and start selected runtime on each OS family.
- [x] Script suite provides logs/stop/status consistently.
- [x] Missing model scenario is auto-resolved when permitted.
