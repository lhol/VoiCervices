# Execution Plan Overview

## Sequencing Strategy

1. **Feature 001 first** (documentation, rules, security, license baseline).
2. **Feature 002 second** (image build/publish foundation).
3. **Feature 003 third** (operator one-stop runtime scripts; consumes image variants from Feature 002).
4. **Feature 004 last** (Avalonia UI, built on Feature 003 capabilities).

## Dependency Graph (high-level)

- F001 -> F002
- F001 -> F003
- F002 -> F003
- F003 -> F004

## Estimated Effort (team-days)

- Feature 001: **8-12**
- Feature 002: **10-15**
- Feature 003: **8-12**
- Feature 004: **15-25**
- **Total**: **41-64 team-days** (excluding unknown remediation from security/license findings)

## Delivery Milestones

- **M1:** F001 complete and approved.
- **M2:** F002 complete with reproducible CI matrix and publish-ready artifacts.
- **M3:** F003 complete with cross-platform one-stop scripts and model bootstrap.
- **M4:** F004 complete with usable cross-platform desktop control center.
