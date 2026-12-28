# Operator and Pilot User Guide

## Purpose

The Cohear Mail Transcriber accepts audio attachments by IMAP, transcribes them locally with
`cohear`, and replies through SMTP. It is designed for a controlled mailbox operated by a named
technical owner, not as a public transcription service.

## Target Audience

- Pilot operators who manage a dedicated mail account.
- Mail and messaging administrators who configure IMAP/SMTP providers.
- Release or service owners who install and monitor one or more service instances.
- Support staff who verify transcripts and reconcile failed messages.

This guide assumes the operator has host or container administration rights. It does not grant
application users direct access to the service.

## Prerequisites

Before installation, prepare:

- A dedicated mailbox that can send and receive mail.
- IMAP and SMTP hostnames, ports, security modes, account credentials, and the allowed sender
  identity.
- A compatible `cohear` binary and model.
- `ffmpeg` for attachment normalization.
- `.NET 8` runtime or SDK for local host operation.
- Docker Engine and Docker Compose for container operation.
- Sufficient memory and disk for the model, temporary audio, logs, and state.
- An operator-owned backup location for environment, key, state, and model data.

For GPU pilot use, verify the NVIDIA driver, CUDA container/runtime support, and a CUDA-built
`cohear` binary. The GPU overlay requires `gpus: all`.

Credential and configuration rules:

- Use `MAIL_USERNAME` and `MAIL_PASSWORD` for both IMAP authentication and SMTP authentication.
- Store real secrets outside source control.
- Protect the environment file and, when used, the security environment and RSA private key.
- Start with `ONLY_UNREAD=true`, `MAX_MESSAGES_PER_RUN=1`, and
  `ORIGINAL_MAIL_ACTION=read` for the pilot.
- Do not run multiple daemons or schedulers against the same mailbox and `STATE_FILE` unless
  instance ownership and shared-state behavior are explicitly designed and documented.

## Setup and Installation

Start in `CohearMailTranscriber/`. Copy `.env.example` to `.env`, replace the example provider
values, and set the OS-specific binary, model, work, and state paths. The configuration reference
is [`.env.example`](../CohearMailTranscriber/.env.example); Windows examples are in
[`.env.windows.example`](../CohearMailTranscriber/.env.windows.example).

### Local setup on Windows

1. Install .NET 8 and `ffmpeg`, or use the project setup script:
   `.\scripts\setup-ffmpeg-windows.ps1`.
2. Prepare a `.env` file and set `COHEAR_BINARY_WINDOWS`,
   `COHEAR_MODEL_PATH_WINDOWS`, `FFMPEG_BINARY_WINDOWS`, `WORK_DIR_WINDOWS`, and
   `STATE_FILE_WINDOWS`.
3. Restore and publish:

   ```powershell
   cd CohearMailTranscriber
   dotnet restore src\CohearMailTranscriber\CohearMailTranscriber.csproj
   .\scripts\publish-windows-x64.ps1
   ```

4. Use one-poll mode for initial verification:

   ```powershell
   .\scripts\run-transcriber.ps1 -EnvFile ".env" -PublishDir "publish\windows-x64" -Mode once
   ```

For repeated host operation, use the Task Scheduler or Windows installer. See
[Windows autostart instructions](../CohearMailTranscriber/deploy/windows/AUTOSTART.md) and
[Windows installer](../CohearMailTranscriber/deploy/windows/install-cohear-mail-transcriber.ps1).

### Local setup on Linux

1. Install .NET 8, `ffmpeg`, a `cohear` binary, and the Cohear model.
2. Create a restricted `.env` and set `COHEAR_BINARY_LINUX`,
   `COHEAR_MODEL_PATH_LINUX`, `FFMPEG_BINARY_LINUX`, `WORK_DIR_LINUX`, and
   `STATE_FILE_LINUX`.
3. Publish and test one poll:

   ```bash
   cd CohearMailTranscriber
   dotnet restore src/CohearMailTranscriber/CohearMailTranscriber.csproj
   ./scripts/publish-linux-x64.sh
   dotnet run --project src/CohearMailTranscriber/CohearMailTranscriber.csproj -- --mode once
   ```

For an Ubuntu 24.04 service, follow the
[Linux deployment playbook](../CohearMailTranscriber/deploy/linux/PLAYBOOK-ubuntu-24.04.md).
It defines `/opt/cohear-mail-transcriber`, `/var/lib/cohear-mail`, and
`/etc/cohear-mail-transcriber.env`.

### Local setup on macOS

macOS is treated as a Unix host by the runtime. Use the common variables or the
`*_LINUX` variables documented in `.env.example`.

1. Install .NET 8, `ffmpeg`, and the matching `cohear` binary and model.
2. Copy `.env.example` to `.env` and set `COHEAR_BINARY`, `COHEAR_MODEL_PATH`,
   `FFMPEG_BINARY`, `WORK_DIR`, and `STATE_FILE` to local macOS paths.
3. Run one poll:

   ```bash
   cd CohearMailTranscriber
   dotnet restore src/CohearMailTranscriber/CohearMailTranscriber.csproj
   dotnet run --project src/CohearMailTranscriber/CohearMailTranscriber.csproj -- --mode once
   ```

macOS has no dedicated installer or packaging script in the current project state. Use a
process supervisor or scheduled launch mechanism approved by the operator.

### One-stop runtime script usage

The project provides cross-platform one-stop runtime wrappers:

- Linux: `scripts/run-one-stop-linux.sh`
- macOS: `scripts/run-one-stop-macos.sh`
- Windows: `scripts/run-one-stop-windows.ps1`

Supported commands are:

- `check`
- `prepare`
- `run`
- `status`
- `logs`
- `stop`

Typical flow:

```bash
./scripts/run-one-stop-linux.sh --command check --runtime docker --profile dev
./scripts/run-one-stop-linux.sh --command prepare --runtime docker --profile dev
./scripts/run-one-stop-linux.sh --command run --runtime docker --profile dev
./scripts/run-one-stop-linux.sh --command status --runtime docker --profile dev
./scripts/run-one-stop-linux.sh --command logs --runtime docker --profile dev
./scripts/run-one-stop-linux.sh --command stop --runtime docker --profile dev
```

For `docker-sbx`, configure exactly one of:

- `DOCKER_SBX_CONTEXT=<context-name>`
- `DOCKER_SBX_HOST=<docker-host-url>`

These can be set in the shell or in one of `scripts/runtime/profiles/*.env`.

### Docker CPU setup

From `CohearMailTranscriber/`, set the host paths used by `compose.yaml`:

```bash
cp .env.example .env
export COHEAR_HOST_MAIN_ENV=.env
export COHEAR_HOST_BINARY=/opt/cohear/cohear
export COHEAR_HOST_MODELS=/opt/cohear/models
export COHEAR_HOST_FFMPEG=/usr/bin/ffmpeg

docker compose build
docker compose up -d
docker compose ps
docker compose logs --tail=100 cohear-mail
```

The default Compose mount uses `./data:/var/lib/cohear-mail` for state and work data. The service
runs as the container `app` user and has Linux capabilities removed.

### Docker GPU setup

Set `COHEAR_CUDA=true` and confirm CUDA and NVIDIA container support. Start the CPU base file
and the GPU overlay together:

```bash
cd CohearMailTranscriber
docker compose -f compose.yaml -f compose.gpu.yaml up -d --build
docker compose -f compose.yaml -f compose.gpu.yaml ps
docker compose -f compose.yaml -f compose.gpu.yaml logs --tail=100 cohear-mail
```

See [Docker Compose CPU configuration](../CohearMailTranscriber/compose.yaml),
[Docker GPU overlay](../CohearMailTranscriber/compose.gpu.yaml), and the
[technical documentation](./technical-docs.md).

## First-Run Checklist

Use an isolated test mailbox or a controlled test folder. Before accepting live pilot traffic:

- [ ] Copy `.env.example` to `.env` and keep real secrets outside version control.
- [ ] Confirm IMAP folder and polling schedule.
- [ ] Set `ALLOWED_SENDER_LIST` or `KEYWORD` if unrelated mail must be excluded.
- [ ] Set `MAX_MESSAGES_PER_RUN=1`, `ONLY_UNREAD=true`, and `ORIGINAL_MAIL_ACTION=read`.
- [ ] Confirm `MAIL_FROM` is permitted by the SMTP provider.
- [ ] Confirm `COHEAR_MODEL_PATH` resolves and `cohear` starts.
- [ ] Confirm `ffmpeg` runs and can normalize the pilot attachment.
- [ ] Confirm the work and state directories are writable.
- [ ] Send one small supported audio attachment from an allowed sender.
- [ ] Confirm exactly one reply is received and the original is handled as configured.
- [ ] Record the log location and retain the sample for pilot evidence.

Do not increase limits or enable deletion until one poll and one reply have succeeded.

## Verification Flow

Run verification in this order:

1. **Configuration load:** start once mode and confirm startup completes without missing-variable
   or path errors.
2. **Mail access:** confirm IMAP selection and SMTP account authentication.
3. **Attachment recognition:** send a supported format such as `.wav`, `.mp3`, or `.m4a`.
4. **Normalization:** inspect the log for `ffmpeg` success or a normalization error.
5. **Transcription:** confirm the `cohear` process returns a transcript.
6. **Reply:** confirm `In-Reply-To`, `References`, recipient selection, and the reply body.
7. **State:** confirm the `UIDVALIDITY:UID` entry is saved after successful delivery.
8. **Restart:** start a second poll and confirm the same source is not transcribed again.

The main log is timestamped `cohear-mail.log` below `WORK_DIR`; the Docker path is also captured
by the log stream in the documented work directory. There is no public health endpoint, metrics
endpoint, or Compose healthcheck. Healthy verification is therefore based on process state,
restart behavior, logs, mailbox evidence, and state contents.

On Windows, the default work and log location is
`%LOCALAPPDATA%\CohearMailTransfer\work\cohear-mail.log`.
On Linux systemd deployments, check:

```bash
sudo systemctl status cohear-mail-transcriber --no-pager
journalctl -u cohear-mail-transcriber -n 100 --no-pager
```

For Docker, use `docker compose ps` and `docker compose logs --tail=100 cohear-mail`.

## Staged Pilot Rollout

### Stage 0: Operator preparation

- Name a release owner and support owner.
- Choose one mailbox and one deployment mode.
- Back up environment, state, security key, and model locations.
- Define the pilot sender allowlist and accepted audio formats.
- Document the first-rung rollback command for the selected platform.

### Stage 1: Controlled test

- Run once mode with one allowed sender and one attachment.
- Keep `MAX_MESSAGES_PER_RUN=1`.
- Keep `ORIGINAL_MAIL_ACTION=read`.
- Review the reply and logs before more mail is added.

### Stage 2: Small pilot

- Enable a daemon or scheduled once-mode task.
- Limit the pilot to a small named sender group.
- Keep `MAX_MESSAGES_PER_RUN` at 1 or another low operator-approved value.
- Operate for at least one full normal mail cycle.
- Review duplicate prevention, error replies, and work/log growth.

### Stage 3: Expanded pilot

- Raise `MAX_MESSAGES_PER_RUN` gradually only after state and reply behavior are stable.
- Monitor disk growth, processing duration, provider throttling, and failed attachments.
- Add sender/submission volume in bounded increments.
- Stop expansion if the service misses replies or duplicates work.

### Stage 4: Operational handoff

- Record installed version, model, binary, host paths, schedule, and owner.
- Configure approved backups and log/work retention.
- Validate stop, restart, update, and rollback procedures in
  [operations-runbook.md](./operations-runbook.md).
- Obtain owner acceptance before moving to broader deployment.

For destructive actions, use `ORIGINAL_MAIL_ACTION=read` as the reversible pilot default.
Move to `delete` only after a separate reconciliation and backup review.

## Troubleshooting Matrix

| Symptom | Likely cause | Operator action |
|---|---|---|
| Service starts but no mail is handled | Outside schedule, no unread mail, sender/subject filter mismatch, or folder mismatch | Check schedule variables, `IMAP_FOLDER`, `ALLOWED_SENDER_LIST`, `KEYWORD`, and `ONLY_UNREAD`; send a controlled test message. |
| Missing `cohear` or model error | Incorrect binary/model path or missing model files | Confirm the resolved OS-specific variable and run `cohear` and the model path directly on the host or in the container. |
| `ffmpeg` error or normalization failure | Binary missing, timeout too low, or damaged/unsupported attachment | Verify `ffmpeg` directly, check `FFMPEG_TIMEOUT_SECONDS`, and retry with a known `.wav` or `.mp3` file. |
| IMAP authentication fails | Wrong credentials, provider app password required, account lock, or folder/port mismatch | Verify provider settings and create or rotate an approved app password; do not relax certificate validation. |
| SMTP authentication or reply fails | Wrong SMTP credentials, disallowed sender identity, provider policy, or wrong TLS mode | Verify `MAIL_USERNAME`, `MAIL_PASSWORD`, `MAIL_FROM`, SMTP port/security, and provider send permissions. |
| Duplicate reply after restart | State file missing or not persistent | Stop overlapping pollers and confirm `STATE_FILE`/`STATE_FILE_LINUX` or the Docker `./data` volume is writable and backed up. |
| Original mail is marked or deleted unexpectedly | `ORIGINAL_MAIL_ACTION` or error settings are too aggressive | Set `read` during pilot; keep `MARK_SEEN_ON_ERROR=false`; switch to `delete` only after reconciliation. |
| Docker cannot find host binary, model, or ffmpeg | Host paths or Compose env variables are incorrect | Set `COHEAR_HOST_BINARY`, `COHEAR_HOST_MODELS`, and `COHEAR_HOST_FFMPEG`; verify files exist and are readable. |
| GPU is not used | CUDA binary or runtime missing, `COHEAR_CUDA=false`, or GPU overlay omitted | Set `COHEAR_CUDA=true`, verify NVIDIA container support, and start both Compose files. |
| Service replies with an error transcript | A source attachment failed transcription or normalization | Inspect `cohear-mail.log`, sample the attachment, and set `SEND_ERROR_REPLY=false` only if operational policy approves. |
| The work directory grows | Work files are retained or logs are not cleaned | Set `KEEP_WORK_FILES=false` and establish log/work retention consistent with pilot policy. |
| Service is slow or times out | Large attachment, insufficient CPU/GPU/memory, or low timeout | Lower pilot file size/volume, set an approved timeout, and verify model and hardware capacity. |
| Two instances conflict | Multiple pollers share mailbox or state | Stop one instance and assign one owner per mailbox/state file. |

When a problem is unknown, stop broad polling, run once mode with one controlled message, and
preserve `cohear-mail.log`, configuration with secrets redacted, provider error text, and the
state file for support analysis.

## Known Limits

- The service has no public health endpoint, metrics endpoint, or Compose healthcheck.
- The local administration server listens only on `127.0.0.1`; remote unauthenticated
  administration is not supported.
- macOS has no dedicated installer or packaged launcher in the current project state.
- GPU operation depends on matching NVIDIA drivers, container runtime, CUDA, and `cohear`
  compatibility.
- Processing quality and speed depend on the selected model, hardware, language, and source audio.
- IMAP folders, provider MIME behavior, UIDs, flags, and SMTP identity rules may vary.
- The state file is local and not a distributed transaction; mailbox and delivery interruptions
  may require reconciliation.
- Multiple pollers sharing one mailbox and state require deliberate ownership; state sharing alone
  is not automatic coordination.
- Transcription is not a legal-quality or final proofing service.
- The implementation does not provide malware scanning, public relay features, tenant isolation,
  or guaranteed availability.
- Work-file cleanup and log retention are operator responsibilities.

Use [technical-docs.md](./technical-docs.md) for component and configuration details and
[operations-runbook.md](./operations-runbook.md) for start, stop, update, rollback, and incident
procedures.
