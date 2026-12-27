# Security Review

## Scope

Reviewed areas:

- Application code in `CohearMailTranscriber/src/CohearMailTranscriber/`
- Runtime/deployment scripts under `CohearMailTranscriber/scripts/` and `CohearMailTranscriber/deploy/`
- Container/runtime configuration in Compose and Docker assets
- Declared dependency surface in project files and CI workflows

Threat boundaries:

- Mail credentials and key material protection
- Local admin endpoint trust boundary
- Supply-chain integrity for downloaded binaries and CI/build dependencies
- Transport security for IMAP/SMTP channels
- Runtime privilege boundaries for service/scheduler/container modes

## Findings Summary

Detailed findings are documented in [SECURITY-REVIEW.md](../SECURITY-REVIEW.md).

Current summary:

- **High**: download integrity checks missing for multiple script-driven binary downloads.
- **Medium**: localhost admin endpoint allows sensitive operations and decrypted secret exposure without auth.
- **Medium**: security/key files can be created without explicit restrictive permissions.
- **Medium**: insecure transport modes are still configurable in runtime/installers.
- **Medium**: service privilege defaults can be too broad (for example `LocalSystem` option).

## Remediation Backlog

### Critical path (next implementation batch)
1. Add checksum/signature verification to all downloaded binaries and archives.
2. Restrict SMTP/IMAP transport modes to secure options in production paths.
3. Add local authentication/authorization gate for admin endpoints and remove decrypted secret values from config GET responses.

### Hardening path
1. Enforce secure ACL/permissions for key and security env files on creation/rotation.
2. Restrict elevated service-account installation paths by default.
3. Add CI security controls (dependency audit, pinned actions/images, SBOM, and policy checks).

## Dependency Security Baseline

- Declared package surface currently includes `MailKit` in the .NET project.
- No complete dependency-audit, SBOM, or transitive-license verification workflow is enforced yet in CI.
- Docker base images and GitHub actions are not fully pinned to immutable digests/SHAs.

## Cadence and Ownership

- Security review cadence: at least once per release candidate and after any dependency/runtime installer change.
- Owner role: `SEC-LIC` on the execution board.
- Tracking location: `roadmap/execution-board.md` and the security review report.

## Verification Status

- Initial review completed.
- Remediation implementation is pending.
- Re-test and closure evidence will be added after fixes are applied.
