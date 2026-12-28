# Cohear Mail Transcriber Operations Runbook

## Scope and Ownership

This runbook applies to the Cohear Mail Transcriber implementation in
`CohearMailTranscriber/`. Choose one deployment mode for a given mailbox and state file.
Do not run two daemons or overlapping schedulers against the same `STATE_FILE` unless their
instance ownership and state sharing have been deliberately designed.

Before the first production run:

1. Use a dedicated, controlled mail account.
2. Set `MAX_MESSAGES_PER_RUN=1`, `ONLY_UNREAD=true`, and `ORIGINAL_MAIL_ACTION=read`
   during an initial pilot.
3. Configure a sender allowlist or subject keyword when the mailbox can receive unrelated mail.
4. Protect the main env, security env, RSA private key, state file, and work directory.
5. Confirm the provider's IMAP/SMTP host, port, TLS mode, sender identity, and credentials.
6. Verify the configured Cohear binary and model with a single controlled attachment.

## Standard Paths

The following Linux systemd layout is documented in
`CohearMailTranscriber/deploy/linux/PLAYBOOK-ubuntu-24.04.md`:

- Application: `/opt/cohear-mail-transcriber`
- Environment: `/etc/cohear-mail-transcriber.env`
- State and work: `/var/lib/cohear-mail`
- Cohear binary: `/opt/cohear/cohear`
- Cohear models: `/opt/cohear/models`

Windows installer defaults use:

- Settings, keys, and state: `%LOCALAPPDATA%\CohearMailTransfer`
- Work: `%LOCALAPPDATA%\CohearMailTransfer\work`
- Log: `%LOCALAPPDATA%\CohearMailTransfer\work\cohear-mail.log`
- Published executable/DLL: `CohearMailTranscriber\publish\windows-x64`

Docker Compose uses:

- Main env: `COHEAR_HOST_MAIN_ENV`, defaulting to `.env`
- Data/state/work volume: `./data`
- Binary/model/ffmpeg and optional security mounts as configured in `compose.yaml`

## Configuration Check

Before starting or after a change, verify:

```text
IMAP_HOST, IMAP_PORT, IMAP_SECURITY, IMAP_FOLDER
SMTP_HOST, SMTP_PORT, SMTP_SECURITY
MAIL_USERNAME, MAIL_PASSWORD
MAIL_FROM
COHEAR_MODEL_PATH or COHEAR_MODEL_PATH_WINDOWS/COHEAR_MODEL_PATH_LINUX
WORK_DIR or the OS-specific work directory
STATE_FILE or the OS-specific state file
```

The one `MAIL_USERNAME`/`MAIL_PASSWORD` pair is used for both IMAP and SMTP. For binaries,
`COHEAR_BINARY` or `COHEAR_BINARY_WINDOWS`/`COHEAR_BINARY_LINUX` may be set explicitly;
otherwise Windows resolves `cohear.exe` and Linux resolves `cohear`. `FFMPEG_BINARY` or the
OS-specific ffmpeg setting may also be set explicitly; otherwise Windows resolves
`ffmpeg.exe` and Linux resolves `ffmpeg`.

For host execution:

```bash
cd CohearMailTranscriber
dotnet run --project src/CohearMailTranscriber/CohearMailTranscriber.csproj -- --mode once
```

Windows host execution:

```powershell
Set-Location CohearMailTranscriber
.\scripts\publish-windows-x64.ps1
.\scripts\run-transcriber.ps1 -EnvFile ".env" -PublishDir "publish\windows-x64" -Mode once
```

The once-mode command must reach the mailbox, finish the single poll, and exit.

## One-stop Runtime Status and Control

The one-stop runtime scripts support `check`, `prepare`, `run`, `status`, `logs`, and `stop`
across `docker`, `docker-sbx`, `openshell`, and `podman`.

Standard maintenance flow:

```bash
cd CohearMailTranscriber
./scripts/run-one-stop-linux.sh --command check --runtime docker --profile prod
./scripts/run-one-stop-linux.sh --command status --runtime docker --profile prod
./scripts/run-one-stop-linux.sh --command logs --runtime docker --profile prod
./scripts/run-one-stop-linux.sh --command stop --runtime docker --profile prod
```

`status` behavior:

- Compose-backed runtimes (`docker`, `docker-sbx`, `podman`) call runtime `ps`.
- `openshell` prints PID/log based runtime status.

For `docker-sbx`, set one of:

- `DOCKER_SBX_CONTEXT=<context-name>`
- `DOCKER_SBX_HOST=<docker-host-url>`

These can be supplied by shell environment or runtime profile env files.

## Start Procedures

### Local daemon

Linux:

```bash
cd CohearMailTranscriber
dotnet run --project src/CohearMailTranscriber/CohearMailTranscriber.csproj
```

Windows, after publishing:

```powershell
Set-Location CohearMailTranscriber
.\scripts\run-transcriber.ps1 -EnvFile ".env" -PublishDir "publish\windows-x64" -Mode daemon
```

The process requires the required environment variables and writable work/state paths.

### Docker Compose CPU

```bash
cd CohearMailTranscriber
docker compose build
docker compose up -d
docker compose ps
docker compose logs --tail=100 cohear-mail
```

Set `COHEAR_HOST_MAIN_ENV` when the main env file is not the default `.env`. Set host binary,
model, ffmpeg, security env, and key paths in the env or shell. The service is configured with
`restart: unless-stopped`.

### Docker Compose GPU

Set `COHEAR_CUDA=true` and confirm the host has a CUDA-compatible NVIDIA driver and runtime.
Then start:

```bash
cd CohearMailTranscriber
docker compose -f compose.yaml -f compose.gpu.yaml up -d --build
docker compose -f compose.yaml -f compose.gpu.yaml ps
docker compose -f compose.yaml -f compose.gpu.yaml logs --tail=100 cohear-mail
```

The GPU overlay extends `compose.yaml`; both files must be supplied for GPU operation.

### Linux systemd

Follow `CohearMailTranscriber/deploy/linux/PLAYBOOK-ubuntu-24.04.md` for initial deployment.
For an existing deployment:

```bash
sudo systemctl start cohear-mail-transcriber
sudo systemctl status cohear-mail-transcriber --no-pager
journalctl -u cohear-mail-transcriber -f
```

The unit runs as `cohear-mail`, starts after network-online, restarts on failure after 10
seconds, and restricts writes to `/var/lib/cohear-mail`.

### Windows Task Scheduler

Publish the Windows x64 application and register the task:

```powershell
Set-Location CohearMailTranscriber
.\scripts\publish-windows-x64.ps1
.\deploy\windows\install-scheduled-task.ps1 -EveryMinutes 20
Get-ScheduledTask -TaskName CohearMailTranscriber | Format-List *
```

The task invokes the once-mode runner, so each trigger performs one bounded poll.

### Windows service or autostart

Run the Windows installer as an administrator when selecting the service option:

```powershell
Set-Location CohearMailTranscriber
.\deploy\windows\install-cohear-mail-transcriber.ps1
```

Choose Windows service for an NSSM-managed background service or autostart for a user/session
startup mechanism. The installer also creates main and security env files and RSA keys.

### Local administration

Start only on the host where the main and security env files are accessible:

```powershell
CohearMailTranscriber.exe --mode admin --admin-port 5080
```

Open `http://127.0.0.1:5080/`. The server exposes the main and security configuration, key
rotation, and edit endpoints only on IPv4 loopback. Stop normal pollers or coordinate config
changes while rotating credentials, because configuration is applied when a poller process
starts.

## Stop and Restart

### Local daemon

Press `Ctrl+C`. The process cancels the loop and closes the current poll when possible.

### Docker Compose

Stop without removing the state volume or host data:

```bash
docker compose stop cohear-mail
docker compose start cohear-mail
docker compose restart cohear-mail
```

To remove containers and recreate them after an update:

```bash
docker compose down
docker compose up -d --build
```

### Systemd

```bash
sudo systemctl stop cohear-mail-transcriber
sudo systemctl restart cohear-mail-transcriber
sudo systemctl status cohear-mail-transcriber --no-pager
```

### Windows Task Scheduler

Temporarily disable or fully remove:

```powershell
Disable-ScheduledTask -TaskName CohearMailTranscriber
Enable-ScheduledTask -TaskName CohearMailTranscriber
.\deploy\windows\remove-scheduled-task.ps1
```

To change the poll interval, rerun
`install-scheduled-task.ps1 -EveryMinutes 20`; `-Force` replaces the existing registration.
The script requires an interval of at least 1 minute.

### Windows service

Use the applicable Windows service controls or Services console. `install-cohear-mail-transcriber.ps1`
creates the NSSM service name `CohearMailTranscriber`. Confirm it with:

```powershell
Get-Service
```

## Update Procedure

### Application update

Create a backup before an update. Stop or disable the active poller first.

For local Linux publishing:

```bash
cd CohearMailTranscriber
./scripts/publish-linux-x64.sh
sudo systemctl stop cohear-mail-transcriber
sudo cp -a publish/linux-x64/. /opt/cohear-mail-transcriber/
sudo systemctl start cohear-mail-transcriber
```

For local Windows publishing:

```powershell
Set-Location CohearMailTranscriber
.\scripts\publish-windows-x64.ps1
```

Replace or restart the registered Task Scheduler, service, or autostart target according to
its existing installation method.

For Docker:

```bash
cd CohearMailTranscriber
docker compose down
docker compose build
docker compose up -d
docker compose ps
```

For GPU, include both Compose files in the down/build/up commands.

### Dependency, binary, and model update

Use the checked-in dependency scripts:

- Linux: `CohearMailTranscriber/scripts/update-dependencies.sh`
- Windows: `CohearMailTranscriber/scripts/update-dependencies.ps1`

The scripts support coordinated updates of Cohear, ffmpeg, CUDA/NVVM, or models where the
selected platform and existing installation permit it. Back up the prior binary/model before
replacement and test once mode before returning to daemon mode.

### Secret rotation

Linux helper:

```bash
~/.config/CohearMailTransfer/rotate-secrets.sh
```

Windows helper:

```powershell
%LOCALAPPDATA%\CohearMailTransfer\rotate-secrets.ps1
```

The RSA key rotation helper can replace the private/public pair and re-encrypt the mail
password. Restart the poller after the security env is updated. Preserve a rollback copy of
the key and security env under approved secret-storage controls.

## Monitoring and Health Indicators

Check one or more indicators based on deployment:

- Process/container state: `systemctl is-active`, Docker `ps`, Task Scheduler last result,
  or Windows service state
- Log output: `journalctl -u cohear-mail-transcriber`
- Local log: `cohear-mail.log` in `WORK_DIR`
- Docker stream: `docker compose logs -f cohear-mail`
- Windows Docker log, if configured: `%LOCALAPPDATA%\CohearMailTransfer\work\cohear-mail-docker.log`
- State growth and successful UID entries in `STATE_FILE`
- SMTP replies and provider-side error/queue counters
- Work directory cleanup and disk usage
- Process CPU/memory, ffmpeg/Cohear process completion, and model access

No HTTP health endpoint or built-in metrics endpoint is present. Successful polling and
new state entries are therefore the primary application indicators; platform status alone does
not prove that IMAP or SMTP is functioning.

Common log patterns to investigate include configuration validation failures, IMAP/SMTP
authentication failures, certificate/TLS failures, missing binary/model paths, `ffmpeg`
or `cohear` timeout and exit failures, attachment size rejection, and state JSON write errors.

## Backup

Before maintenance, copy:

- Main env file
- Security env file
- RSA private and public keys
- State JSON
- Application publish or container image/configuration reference
- Any custom work/log retention policy
- Any non-cache model or binary with restore instructions

Example Linux backup:

```bash
sudo tar -czf cohear-mail-backup-$(date +%Y%m%d-%H%M%S).tar.gz \
  /etc/cohear-mail-transcriber.env \
  /var/lib/cohear-mail/state.json \
  /var/lib/cohear-mail/work \
  /opt/cohear-mail-transcriber
```

Example Windows backup:

```powershell
$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
Compress-Archive -Path `
  "$env:LOCALAPPDATA\CohearMailTransfer\CohearMailTranscriber.env", `
  "$env:LOCALAPPDATA\CohearMailTransfer\CohearMailTransfer.security.env", `
  "$env:LOCALAPPDATA\CohearMailTransfer\private-key.pem", `
  "$env:LOCALAPPDATA\CohearMailTransfer\private-key-public.pem", `
  "$env:LOCALAPPDATA\CohearMailTransfer\state.json", `
  "$env:LOCALAPPDATA\CohearMailTransfer\work" `
  -DestinationPath "cohear-mail-backup-$stamp.zip"
```

Encrypt backup archives and restrict access. Do not copy real secrets into an issue,
ticket, chat transcript, or source repository.

Back up the state file before changing `ORIGINAL_MAIL_ACTION`, switching state paths, or
restoring a mailbox snapshot.

## Incident Response

### Triage

1. Stop further duplicate or repeated processing only if duplicates may be sent.
2. Record the deployment mode, time window, host/container/service identity, and version.
3. Preserve logs and the current state JSON before restarting.
4. Check process/container/service status and resource pressure.
5. Check network, IMAP, SMTP, TLS, credentials, sender permissions, and provider outages.
6. Check binary/model/ffmpeg existence and read/execute permissions.
7. Check work/state filesystem access and remaining disk space.
8. Run one once-mode poll with `MAX_MESSAGES_PER_RUN=1` after the cause is identified.
9. Compare provider mail state with the local state file before releasing normal schedules.

### Duplicate replies

The loop header and state file prevent processed mail from being handled again. If duplicates
occur:

1. Stop the poller/scheduler.
2. Preserve state JSON and logs.
3. Verify the loop header and state path are identical across instances.
4. Confirm no second daemon or scheduler is active.
5. Search for the source UID in state and mail provider flags.
6. Correct the duplicate source manually only after mailbox ownership is confirmed.
7. Resume with once mode and `MAX_MESSAGES_PER_RUN=1`.

### Mailbox state mismatch

If provider-side flags or deletions differ from state:

- Do not reset or delete state until the provider side is reconciled.
- Verify `ORIGINAL_MAIL_ACTION`, `ONLY_UNREAD`, and provider IMAP flags.
- Use one manual once-mode run on a known test message.
- Restore state from backup only when the restored UIDs accurately match the intended provider state.

### Failure reply or attachment failure

Check `SEND_ERROR_REPLY`, `MARK_SEEN_ON_ERROR`, `MAX_ATTACHMENT_MIB`,
`AUDIO_EXTENSIONS`, and `NORMALIZE_EXTENSIONS`. Preserve the source message and work files
long enough to distinguish a provider issue from a local process failure.

### Configuration or secret leak

1. Stop the affected process.
2. Rotate the mail credentials and RSA key.
3. Replace the security env and update the private key.
4. Revoke or replace provider API/password credentials when applicable.
5. Search logs and tickets for exposed values.
6. Restore clean permissions and restart one instance.

## Rollback

### Application rollback

1. Stop the active poller or scheduled task.
2. Restore the application publish/container image and the matching env/state backups.
3. Restore the approved Cohear binary, model, and ffmpeg versions together.
4. Verify configuration and state integrity.
5. Run once mode with `MAX_MESSAGES_PER_RUN=1`.
6. Inspect provider state and local state before restarting daemon mode.

For systemd, restore `/opt/cohear-mail-transcriber`, restart the unit, and inspect
`journalctl`. For Docker, restore the previous image/build context and rerun the same Compose
file combination. For Windows, restore the published directory and scheduled-task or
service registration.

### Configuration rollback

Stop the service, restore the main env and security env atomically, restore the matching RSA
key, verify file permissions, and restart. Do not mix a new security env with an old private
key or re-encrypted credentials unless the key relation has been verified.

### State rollback

Restore state only when the duplicate prevention effects are understood. A stale state can
skip valid mail; a missing state can permit duplicate replies. Prefer a provider reconcile and
one controlled test message over an automatic broad state reset.

## Post-Incident Checklist

- Preserve incident timeline, commands, logs, and configuration checksum where secrets are excluded.
- Record root cause and affected message/provider state.
- Confirm no second poller or scheduler remains active.
- Confirm no duplicate replies or source deletions remain.
- Verify credentials and keys were rotated if exposure is possible.
- Verify state and work directories are readable and writable by the runtime user.
- Run once mode and one known test message.
- Gradually restore normal poll limits and schedule.
- Record remaining risks and owners in the operator's incident tracker.
