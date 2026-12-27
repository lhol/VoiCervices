# Feature 003 Task Checklist

## Summary

- **Goal:** One-stop scripts for ENV generation and runtime start across Docker/Docker SBX/OpenShell/Podman.
- **Effort:** 8-12 team-days.
- **Depends on:** Feature 001 and Feature 002.

## Ordered Tasks

### F003-T01 - Define unified runtime abstraction
- [ ] Define shared command contract: `check`, `prepare`, `run`, `logs`, `stop`.
- [ ] Map backend-specific capabilities/limitations.
- **Effort:** 1 day
- **Dependencies:** F001 complete

### F003-T02 - Implement ENV generation engine
- [ ] Create schema-driven ENV generation from profile inputs.
- [ ] Add profile presets (`dev`, `test`, `prod`).
- [ ] Add validation and conflict detection.
- **Effort:** 2 days
- **Dependencies:** F003-T01

### F003-T03 - Implement cross-platform launcher scripts
- [ ] Linux shell script.
- [ ] macOS shell script.
- [ ] Windows PowerShell script.
- [ ] Consistent command-line options and output format.
- **Effort:** 2-3 days
- **Dependencies:** F003-T02, F002 complete

### F003-T04 - Implement model bootstrap for mapped-model scenarios
- [ ] Detect missing model assets for selected profile.
- [ ] Download and verify required model artifacts/checksums.
- [ ] Cache and re-use model downloads safely.
- **Effort:** 1-2 days
- **Dependencies:** F003-T03

### F003-T05 - Implement diagnostics and actionable failure handling
- [ ] Preflight checks (container runtime, GPU support, file permissions, ports).
- [ ] Structured error output with remediation hints.
- **Effort:** 1 day
- **Dependencies:** F003-T03, F003-T04

### F003-T06 - Add documentation and examples
- [ ] Quick-start per OS and runtime backend.
- [ ] ENV profile examples and command cookbook.
- **Effort:** 1 day
- **Dependencies:** F003-T05

### F003-T07 - Validate one-command onboarding path
- [ ] Validate fresh-machine flow for each OS family.
- [ ] Validate mapped-model and bundled-model scenarios.
- **Effort:** 1-2 days
- **Dependencies:** F003-T06

## Exit Criteria

- [ ] One command can generate ENV and start selected runtime on each OS family.
- [ ] Script suite provides logs/stop/status consistently.
- [ ] Missing model scenario is auto-resolved when permitted.
