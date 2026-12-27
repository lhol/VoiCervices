# Development and Testing Rules

These rules apply to all code and documentation changes in this repository.

## Language and Working-Document Policy

- All active working documents, roadmap files, task checklists, plans, issues, commits, pull requests, code comments, identifiers, log messages, and API documentation must be in English.
- German is permitted only for final, audience-facing user documentation, such as a German installation or operator guide, and for explicit German translations in the archived `roadmap/attic/de/` area.
- Do not add German text to active English working documents or code.
- English and German user-facing documents must describe the same behavior and limitations.

## Contribution Workflow

1. Start from the latest `main` branch.
2. Use a task-specific branch name:
   - `feature/<short-name>` for new functionality.
   - `fix/<short-name>` for defects.
   - `docs/<short-name>` for documentation.
   - `chore/<short-name>` for maintenance.
   - Roadmap implementation work should include the task ID when applicable, for example `feature/F003-T02-env-generation`.
3. Keep one pull request focused on one roadmap task or one cohesive defect fix.
4. Use imperative, English commit subjects and reference the roadmap task or issue when applicable.
5. Rebase or update the branch before review rather than merging unrelated work into the branch.
6. Open a pull request against `main`. The pull request must explain the problem, the implementation, affected operating modes, validation performed, and any user-visible behavior change.
7. A pull request requires at least one maintainer approval and no unresolved review comments.
8. Do not merge a pull request with failing required checks, merge conflicts, accidental secrets, or unreviewed release-impacting changes.
9. Squash merge is the preferred default. Preserve the task or issue reference in the final commit or pull request title.

Direct pushes to `main` are prohibited except for repository maintenance approved by the release owner.

## Roadmap and Documentation Workflow

- The roadmap under `roadmap/` is an execution source: feature plans, task checklists, the execution plan, and `roadmap/execution-board.md` must remain English-only.
- Implement only the task explicitly assigned by a checklist. Do not silently expand scope.
- Update `roadmap/execution-board.md` when a task is accepted:
  - set the task status to `done`;
  - add a concise note identifying the completed result.
- Update related roadmap or specification documents only when the implementation changes an accepted requirement or adds a user-visible behavior.

## Code Quality Rules

- The application is a .NET 8 project. Changes must compile with the configured .NET 8 SDK and must not introduce a required higher framework version without an approved task.
- Follow the existing C# style, .NET naming conventions, nullable-safety practices, and project structure. Formatting changes must be limited to files required by the task.
- Keep secrets out of source, logs, examples, test fixtures, commits, and pull requests. Never weaken TLS validation or expose the administration server beyond loopback.
- Build warnings in modified projects must be resolved. Warning suppression requires an approved, documented reason and must not be used to hide a test or build failure.
- Pull requests must include no generated artifacts, local model files, credentials, personal data, or environment-specific absolute paths.
- Dependency additions require a license review, security scan, and an update to the dependency inventory or lock/manifests where applicable.
- Dependency additions or updates that affect shipped third-party software require updates to both `THIRD_PARTY_NOTICES.md` and `third_party_licenses/` before merge.

## Required Local Checks

Run the applicable checks from `CohearMailTranscriber/`:

- Restore dependencies:
  `dotnet restore`
- Build the affected project in Release configuration:
  `dotnet build src/CohearMailTranscriber/CohearMailTranscriber.csproj -c Release`
- Run tests when test projects exist:
  `dotnet test -c Release`
- Publish the affected runtime target with the same options as CI:
  - Windows: `dotnet publish src/CohearMailTranscriber/CohearMailTranscriber.csproj -c Release -r win-x64 --self-contained true --no-restore -p:PublishSingleFile=true -p:DebugType=None -p:DebugSymbols=false -o ./publish/win-x64`
  - Linux: `dotnet publish src/CohearMailTranscriber/CohearMailTranscriber.csproj -c Release -r linux-x64 --self-contained true --no-restore -p:PublishSingleFile=true -p:DebugType=None -p:DebugSymbols=false -o ./publish/linux-x64`

For any change that adds or modifies GitHub workflow files under `.github/workflows/`, run the workflow validation script as a Definition-of-Done item before requesting review:

- Windows PowerShell: `./scripts/check-workflows.ps1`
- Linux/macOS shell: `./scripts/check-workflows.sh`

The script runs `actionlint` in Docker and, when `act` is installed locally, runs workflow dry-runs with `act`.
Installing `act` is strongly recommended to validate workflow execution locally before pushing workflow changes.

Quick `act` installation commands:

- Windows (winget): `winget install nektos.act`
- macOS (Homebrew): `brew install act`
- Linux (Homebrew): `brew install act`
- Linux (binary): download the latest release from `https://github.com/nektos/act/releases` and place `act` on `PATH`

At this baseline the repository has no dedicated test project. Adding tests is a required work product for behavior changes as test coverage is introduced; do not report `dotnet test` as passing if no test project or tests were executed.

## Testing Policy

- Add an automated regression test for every defect fix and every newly specified behavior.
- Tests must be deterministic and must not require live mail accounts, credentials, private keys, Hugging Face access, a local `cohear` binary, or `ffmpeg`.
- Unit tests should isolate mail parsing, attachment filtering, filename normalization, state tracking, environment resolution, and scheduling logic.
- Integration tests must use temporary or containerized fixtures for IMAP/SMTP, filesystem, and process boundaries. Live services are not required for pull-request unit checks.
- Before release, verify at least:
  - Windows and Linux Release builds;
  - Windows and Linux service startup or single-run mode;
  - receipt and processing of one small authorized test attachment;
  - an actual in-thread response containing the transcription and original attachment;
  - a restart does not produce duplicate responses;
  - malformed attachments, oversized attachments, and unread/no-audio cases are rejected or left unchanged according to specification.
- Tests must validate only synthetic, non-sensitive data. Production mailboxes and secrets must not be used as test fixtures.

## Required CI Checks

Pull requests to `main` and pushes to `main` must run both existing GitHub Actions workflows stored under `CohearMailTranscriber/github/workflows/`:

- `build-linux-x64.yml`: restores dependencies and publishes a self-contained Linux x64 Release artifact.
- `build-windows-x64.yml`: restores dependencies and publishes a self-contained Windows x64 Release artifact.

Both workflows use .NET 8 and upload a named artifact. CI publishing a missing artifact, an unsuccessful restore, or an unsuccessful publish is a blocking failure.

The CI check set is the minimum current build gate. A task that introduces a test project must add test execution to the appropriate workflow. Future security, license, container, and code-quality workflows must be explicitly registered as required branch checks before their release gate can be considered active.

## Pull-Request Acceptance

A pull request is ready to merge only when:

- the change is scoped to the stated task or defect;
- English-only active working documents and code comments are satisfied;
- local build and publish checks for the affected platforms pass;
- the test policy is satisfied or an accepted test gap is documented in the pull request;
- documentation and configuration examples match the implementation;
- no secret or personal data is present;
- at least one maintainer has approved; and
- all required Linux and Windows CI checks are green.
- if workflows were changed, local workflow checks (`scripts/check-workflows.*`) were run and passed.

## Release Gates

No release, tag, registry publication, or roll-out may proceed unless all applicable gates pass:

1. Every included task is `done` on `roadmap/execution-board.md`, and the board notes identify acceptance evidence.
2. `main` contains no unresolved merge or build failure.
3. Both Linux x64 and Windows x64 Release publications succeed and produce complete artifacts.
4. Release-candidate smoke tests cover service startup, mail send/receive, transcription, attachment handling, duplicate suppression, and restart behavior on the target platform.
5. Dependency, security, and license checks required by F001-T06 and F001-T07 are complete, with findings assigned owners and due dates.
6. Third-party licenses and redistribution restrictions are packaged or documented before distributing binaries, images, or models.
7. Operator and user-facing documentation matches the release behavior, configuration keys, rollback steps, and known limitations.
8. The release owner has approved a rollback and a stop/rollback trigger.

Release rollback is required when a candidate has:

- mailbox data loss or unintended message deletion;
- duplicate or missing expected replies;
- secret or credential exposure;
- failed TLS or authentication behavior;
- startup failure on a supported target platform;
- an unresolved security or license violation; or
- corrupted, incomplete, or unverifiable artifacts.
