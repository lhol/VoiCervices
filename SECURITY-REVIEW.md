# Security Review Summary

Date: 2026-12-27  
Scope: `CohearMailTranscriber` code, scripts, deployment assets, and dependency surface.

## Findings Table

| # | Severity | File | Lines | Vulnerability | Confidence |
|---|----------|------|-------|---------------|------------|
| 1 | 🟠 HIGH | `CohearMailTranscriber/scripts/setup-ffmpeg-linux.sh` | 24-27 | Downloaded binaries are used without checksum/signature verification | 9/10 |
| 2 | 🟠 HIGH | `CohearMailTranscriber/scripts/setup-ffmpeg-windows.ps1` | 22-27 | Downloaded binaries are used without checksum/signature verification | 9/10 |
| 3 | 🟠 HIGH | `CohearMailTranscriber/scripts/update-dependencies.ps1` | 57-66 | Downloaded binaries are used without checksum/signature verification | 9/10 |
| 4 | 🟡 MEDIUM | `CohearMailTranscriber/src/CohearMailTranscriber/AdminServer.cs` | 17-20, 87-178 | Local admin endpoints have no auth and can expose decrypted secrets | 9/10 |
| 5 | 🟡 MEDIUM | `CohearMailTranscriber/src/CohearMailTranscriber/AdminServer.cs` | 151, 229-245 | Security/key files are created without explicit restrictive permissions | 9/10 |
| 6 | 🟡 MEDIUM | `CohearMailTranscriber/src/CohearMailTranscriber/Program.cs` | 518-523, 582-584 | Insecure transport modes are allowed (`None` and weak auto modes) | 9/10 |
| 7 | 🟡 MEDIUM | `CohearMailTranscriber/deploy/windows/install-cohear-mail-transcriber.ps1` | 118-128, 575-605 | Insecure transport options and permissive service account path (`LocalSystem`) | 8/10 |
| 8 | 🟡 MEDIUM | `CohearMailTranscriber/deploy/linux/install-cohear-mail-transcriber.sh` | 80-85 | Insecure transport options and broad service-user permissiveness | 9/10 |

## Prioritized Remediation Backlog

### High priority
1. Add checksum/signature verification for all downloaded artifacts before use.
2. Remove insecure mail transport options in production paths (`None`, weak auto modes).
3. Add authentication/authorization gate for local admin endpoints and stop returning decrypted secrets in config responses.

### Medium priority
1. Enforce secure permissions/ACLs when creating or rotating security and key files.
2. Restrict service-account choices (avoid `LocalSystem`/root defaults).
3. Add dependency and supply-chain guardrails in CI (audit, pinned actions/images, SBOM, license/security checks).

## Observed Strengths

- Container runtime hardening includes non-root user, dropped capabilities, and `no-new-privileges`.
- Secrets rotation helpers already exist and can be extended with stronger permission enforcement and auditability.

## Next Action Options

- Fix highest severity issues first (recommended).
- Fix all issues in scoped batches.
- Integrate recurring security and license checks into CI/release gates.
