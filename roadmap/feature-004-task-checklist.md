# Feature 004 Task Checklist

## Summary

- **Goal:** Cross-platform Avalonia control center for configuration, secure secret handling, runtime control, and logs.
- **Effort:** 15-25 team-days.
- **Depends on:** Feature 003 (and indirectly 001/002).

## Ordered Tasks

### F004-T01 - Define UI architecture and module boundaries
- [ ] Define MVVM/module layout and service interfaces.
- [ ] Define integration boundaries to script/runtime layer.
- **Effort:** 1-2 days
- **Dependencies:** F003 complete

### F004-T02 - Bootstrap Avalonia solution and cross-platform packaging
- [ ] Create solution/projects and build pipeline.
- [ ] Create packaging approach for Linux/macOS/Windows.
- **Effort:** 2-3 days
- **Dependencies:** F004-T01

### F004-T03 - Implement typed ENV editor
- [ ] Field mapping with dropdowns/booleans/validated paths.
- [ ] Read/write `.env` with comments/help metadata where possible.
- **Effort:** 3-4 days
- **Dependencies:** F004-T02

### F004-T04 - Implement secure credential workflow
- [ ] Password input and encryption action.
- [ ] Key-path handling and key-rotation operations.
- [ ] Prevent plaintext secret leakage in logs/UI state.
- **Effort:** 2-3 days
- **Dependencies:** F004-T03

### F004-T05 - Integrate runtime execution controls
- [ ] Start/stop/status/logs UI actions tied to Feature 003 scripts.
- [ ] Runtime selection (Docker/Docker SBX/OpenShell/Podman).
- **Effort:** 2-3 days
- **Dependencies:** F004-T03, F004-T04

### F004-T06 - Implement log viewer and troubleshooting UX
- [ ] Live tail and search/filter.
- [ ] Error grouping and copy/export support.
- **Effort:** 2 days
- **Dependencies:** F004-T05

### F004-T07 - Validate UX and operations end-to-end
- [ ] Validate typical operator flows on all target OS.
- [ ] Validate failure flows (missing runtime, bad ENV, missing model).
- [ ] Create user/admin guide screenshots and workflow docs.
- **Effort:** 2-3 days
- **Dependencies:** F004-T06

## Exit Criteria

- [ ] Operator can configure and launch runtime without CLI editing.
- [ ] Secret handling remains encrypted and auditable.
- [ ] Logs are visible and useful for first-line troubleshooting.
