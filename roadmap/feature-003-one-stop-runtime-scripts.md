# Feature 003 - One-Stop Runtime Scripts (ENV + run + optional model fetch)

## Goal

Provide one-stop scripts that generate ENV files and start the selected image on Docker, Docker SBX, OpenShell, or Podman, including model download when mapped models are required.

## Scope

- Interactive and non-interactive script modes.
- Runtime backends:
  - Docker
  - Docker SBX
  - OpenShell
  - Podman
- Automatic ENV generation from templates/profiles.
- Optional model download/bootstrap when selected image expects mapped models.

## Implementation Plan

1. Define runtime abstraction contract:
   - common commands: `check`, `prepare`, `run`, `status`, `logs`, `stop`
2. Create shared configuration schema:
   - profile file (JSON/YAML/ENV-based)
   - output `.env` generation with validation
3. Implement scripts:
   - `scripts/run-one-stop-linux.sh`
   - `scripts/run-one-stop-macos.sh`
   - `scripts/run-one-stop-windows.ps1`
4. Add model resolver/downloader:
   - resolve `nano|2b|both`
   - validate checksums
   - skip when local mapping already valid
5. Add startup diagnostics:
   - preflight checks (engine availability, GPU availability, path permissions)
   - clear error messages and remediation hints

## Deliverables

- One-stop runtime scripts for all three OS families.
- ENV generator with profile presets (dev/test/prod examples).
- Model bootstrap helper and cache strategy.
- Operator quick-start guide.

## Acceptance Criteria

- Fresh machine can generate a working `.env` and start selected runtime with one command.
- Mapped-model scenarios auto-download required models when missing.
- Logs can be streamed via the same script family.
