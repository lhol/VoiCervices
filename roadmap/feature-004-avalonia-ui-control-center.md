# Feature 004 - Avalonia Cross-Platform Control Center

## Goal

Build an Avalonia UI application for Linux/macOS/Windows that can configure, run, and monitor the transcription stack, and optionally drive Feature 003 workflows.

## Scope

- Cross-platform desktop UI (Avalonia, .NET).
- ENV editor with guided controls (dropdowns, validation).
- Secure password handling (encrypt/decrypt workflow aligned with current RSA flow).
- Runtime launch integration (Docker/SBX/OpenShell/Podman via Feature 003).
- Log viewer (live tail + filtered view).

## Functional Plan

1. Bootstrap Avalonia app with modular architecture:
   - core domain/service layer
   - runtime adapters
   - configuration + crypto service
2. Implement ENV editor UX:
   - typed fields
   - dropdowns for enum-like options
   - validation and explainers
3. Implement secure credentials UX:
   - password input + encryption action
   - key path management and key rotation hooks
4. Integrate one-stop scripts:
   - run profile selection
   - start/stop/status/logs actions
5. Implement logs panel:
   - source selection (service/runtime)
   - searchable + exportable logs

## Non-Functional Requirements

- Works on Linux/macOS/Windows with the same project.
- No plaintext secret exposure in logs/UI state.
- Graceful handling for missing runtimes/models.
- Clear diagnostics and actionable error text.

## Deliverables

- Avalonia solution/project and packaging scripts.
- UI documentation and operator usage guide.
- Integration with one-stop scripts (Feature 003).

## Acceptance Criteria

- User can create/edit/save `.env` safely through UI.
- User can start chosen runtime from UI and observe live logs.
- Password encryption and key handling work end-to-end.
