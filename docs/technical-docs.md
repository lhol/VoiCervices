# Cohear Mail Transcriber Technical Documentation

## System Overview

The Cohear Mail Transcriber is a .NET 8, cross-platform mail polling service. Its primary
implementation is in `CohearMailTranscriber/src/CohearMailTranscriber/`. It is not a public
web or upload service: the normal daemon polls an operator-controlled IMAP account, retrieves
selected messages, locally transcribes audio attachments, and sends a threaded SMTP reply.

### Components

| Component | Responsibility |
|---|---|
| `Program` | Parses `--mode daemon`, `--mode once`, or `--mode admin`; loads configuration and security environment; validates settings; schedules polling; orchestrates the mailbox flow. |
| Mail processing | Connects to IMAP and SMTP through MailKit/MimeKit, applies sender and subject filters, reads recognized audio attachments, creates replies, and applies post-send mailbox actions. |
| Audio normalization | Invokes `ffmpeg` to convert configured attachment types to PCM 16-bit, mono, 16 kHz WAV. |
| Local transcription | Invokes the configured `cohear` executable and local model; supports CPU or CUDA arguments, language, cleaning, INT8, thread count, dither, and timing settings. |
| State store | Atomically updates the JSON file configured by `STATE_FILE` or `STATE_FILE_WINDOWS`/`STATE_FILE_LINUX`. Keys are `UIDVALIDITY:UID` values. |
| Work and log storage | Stores temporary attachment files and the timestamped `cohear-mail.log` in `WORK_DIR` or the OS-specific work directory. |
| Local administration server | When run with `--mode admin`, starts an HTTP server on `127.0.0.1:5080` (or `--admin-port`) for local editing of the main and security environment files. |
| Deployment wrappers | Publish scripts, Docker Compose files, systemd unit, Linux installer, Windows Task Scheduler installer, NSSM-based Windows service installer, and Windows autostart scripts. |

## Runtime Modes

| Mode | Entry point | Intended use |
|---|---|---|
| Local daemon | `dotnet run --project src/CohearMailTranscriber/CohearMailTranscriber.csproj` or the published DLL | Continuous local process polling inside its configured schedule. |
| Local once mode | `CohearMailTranscriber.exe --mode once` or `dotnet ... --mode once` | Exactly one bounded mailbox poll, then exit. |
| Administration mode | `CohearMailTranscriber.exe --mode admin --admin-port 5080` | Localhost-only configuration editing. It does not poll mail. |
| Docker Compose CPU | `docker compose up -d --build` with `compose.yaml` | Containerized daemon with no host .NET runtime requirement. |
| Docker Compose GPU | `docker compose -f compose.yaml -f compose.gpu.yaml up -d --build` | Containerized daemon using `gpus: all`; requires a CUDA-capable host and CUDA-built `cohear`. |
| Linux systemd | `/usr/bin/dotnet /opt/cohear-mail-transcriber/CohearMailTranscriber.dll` | Managed host daemon under the `cohear-mail` system user. |
| Linux cron | Installer-generated cron option, if selected | Runs a once-mode polling cycle on the operating system scheduler. |
| Windows Task Scheduler | `scripts/run-transcriber.ps1 -Mode once` | Repeated one-poll executions using a registered scheduled task. |
| Windows service | Installer option 2; `NSSM` or the selected service mechanism | Continuous daemon managed as a Windows service. |
| Windows autostart | Installer option 3 or the generated autostart mechanism | User/session startup for the daemon executable. |

The default CLI mode is `daemon`. All three modes accept `--mode daemon`, `--mode once`,
and `--mode admin`; `--once`, `--daemon`, and `--admin` shorthand forms are also recognized
by the implementation.

## Data and Process Flow

1. The process loads `COHEAR_SECURITY_ENV_FILE` first, then applies the private RSA key if
   `COHEAR_SECURITY_PRIVATE_KEY_PATH` is set. Values prefixed with `RSA4096:` are decrypted
   with RSA-OAEP/SHA-256 for supported mail password and username fields.
2. OS-specific values are resolved before common fallbacks:
   `*_WINDOWS` and `*_LINUX` take precedence over the corresponding common `*_` variable.
3. Configuration creates or resolves the work directory and loads the state JSON. The
   timestamped log is written as `cohear-mail.log` in the work directory.
4. A daemon checks `SCHEDULE_DAYS`, weekday/Saturday start and end times, and the poll
   interval. An outside-schedule run is skipped and retried after `POLL_SECONDS`.
5. Once mode executes one bounded poll and exits. Daemon mode repeatedly polls until
   stopped or canceled.
6. IMAP selects `IMAP_FOLDER` and, when `ONLY_UNREAD=true`, unread messages. At most
   `MAX_MESSAGES_PER_RUN` messages are handled per poll.
7. A message is ignored if it has the loop header, is already in the state file, fails the
   sender allowlist or subject keyword, or has no recognized attachment.
8. Attachment names are cleaned, sizes are checked against `MAX_ATTACHMENT_MIB`, and work
   files are placed in a per-message work directory.
9. Normalization runs `ffmpeg` for extensions in `NORMALIZE_EXTENSIONS`. Other recognized
   attachments are passed unchanged to `cohear`. A process timeout or failure is attached to
   the current message as an error instead of stopping unrelated polling.
10. `cohear` receives the model path and optional language, cleaning, INT8, CUDA, thread,
    dither, timeout, and timing arguments.
11. MIMEKit constructs a reply containing one transcript section per attachment. It attaches
    the original audio and preserves `In-Reply-To` and `References`. The reply recipient is
    selected by `RETURN_TO`: `From`, `ReplyTo`, `Address`/`Static`.
12. SMTP sends the reply. Only after successful delivery does the implementation apply
    `ORIGINAL_MAIL_ACTION=read` or `delete`. The state entry is saved afterward. A
    restart therefore does not resend a successfully delivered UID.

When `SEND_ERROR_REPLY=true`, a failure reply can be sent. `MARK_SEEN_ON_ERROR=true`
controls whether failed sources are marked seen.

## Configuration

The baseline `.env.example` is the configuration reference. The Windows-specific
`.env.windows.example` supplies Windows path examples. Store real credentials outside source
control and protect env/key files with OS permissions.

### Required settings

- `IMAP_HOST`, `IMAP_PORT`, `IMAP_SECURITY`, and `IMAP_FOLDER`
- `SMTP_HOST`, `SMTP_PORT`, and `SMTP_SECURITY`
- `MAIL_USERNAME`, `MAIL_PASSWORD`, `MAIL_FROM`, and `MAIL_FROM_NAME`
- `COHEAR_MODEL_PATH` or `COHEAR_MODEL_PATH_WINDOWS`/`COHEAR_MODEL_PATH_LINUX`
- Writable `WORK_DIR`/OS-specific work directory and `STATE_FILE`/OS-specific state file

One `MAIL_USERNAME` and `MAIL_PASSWORD` pair is used for the implementation's IMAP and SMTP
authentication. `IMAP_PASSWORD` and `SMTP_PASSWORD` are recognized by security-env loading
only for RSA decryption and are not selected as separate authentication credentials by
`Settings.FromEnvironment`.

`COHEAR_BINARY` or `COHEAR_BINARY_WINDOWS`/`COHEAR_BINARY_LINUX` is optional; the
implementation uses `cohear.exe` on Windows or `cohear` on Linux as its default executable
name. `FFMPEG_BINARY` or the OS-specific path is likewise optional for normal resolution,
with `ffmpeg.exe` or `ffmpeg` used as the OS default.

### Mail and filtering

- `ALLOWED_SENDER_LIST` and `KEYWORD` restrict processing. Both are optional.
- `AUDIO_EXTENSIONS` defines recognized attachment extensions.
- `MAX_ATTACHMENT_MIB` is the per-file decoded attachment limit.
- `ONLY_UNREAD=true` selects unread mail; `MAX_MESSAGES_PER_RUN` bounds each poll.
- `ORIGINAL_MAIL_ACTION=read` marks a processed source as answered and seen.
  `ORIGINAL_MAIL_ACTION=delete` deletes and expunges it.

### Transcription and normalization

- `COHEAR_LANGUAGE=de`, another supported language, or `auto`
- `COHEAR_CLEAN`, `COHEAR_INT8`, `COHEAR_CUDA`, `COHEAR_THREADS`,
  `COHEAR_NO_DITHER`, `COHEAR_TIMING`, and `COHEAR_TIMEOUT_SECONDS`
- `FFMPEG_BINARY` or the OS-specific ffmpeg path
- `FFMPEG_TIMEOUT_SECONDS`, `NORMALIZE_SAMPLE_RATE`, and `NORMALIZE_EXTENSIONS`

### Scheduling and reply behavior

- `POLL_SECONDS` overrides `POLL_MINUTES * 60` for daemon polling.
- `SCHEDULE_DAYS`, `SCHEDULE_WEEKDAY_START`, `SCHEDULE_WEEKDAY_END`,
  `SCHEDULE_SATURDAY_START`, and `SCHEDULE_SATURDAY_END`
- `RETURN_TO`, `RETURN_TO_ADDRESS`, `REPLY_INTRO`, `REPLY_FOOTER`, `LOOP_HEADER`
- `KEEP_WORK_FILES`, `SEND_ERROR_REPLY`, `MARK_SEEN_ON_ERROR`, and `INCLUDE_TIMING`

### Environment precedence and secret storage

For binaries, models, work, and state, OS-specific variables take precedence over the common
variables. `COHEAR_SECURITY_ENV_FILE` can point to a separate environment file. If
`COHEAR_SECURITY_PRIVATE_KEY_PATH` is set, it must point to an accessible RSA private key;
encrypted values in the security env use `RSA4096:` plus Base64 ciphertext.

The Windows and Linux installers create separate main and security env files, a 4096-bit
RSA private/public key pair, and a localhost administration entry point. Plain-text secrets
must not be committed and should use the platform's restricted permissions.

## Interface and Data Details

### External interfaces

- IMAP: TCP to `IMAP_HOST:IMAP_PORT`, with `IMAP_SECURITY` controlling TLS.
- SMTP: TCP to `SMTP_HOST:SMTP_PORT`, with `SMTP_SECURITY` controlling TLS.
- Local administration: HTTP only on `127.0.0.1`; no external network binding.
- Process interfaces: local `cohear` and `ffmpeg` executables.

The implementation does not require an external transcription API.

### Persistent files

| Path | Purpose | Backup and permissions |
|---|---|---|
| Main env file | Non-secret and operational configuration | Back up with secrets redacted; protect according to local policy. |
| Security env file | Mail credentials, optionally RSA-encrypted | Restrict read access; never commit. |
| RSA private key | Decrypts security env values | Highest-privilege secret; back up encrypted or through the approved key-management process. |
| State JSON | Prevent duplicate replies across restarts | Required for operational continuity; back up with env files. |
| Work directory | Temporary audio, work files, and `cohear-mail.log` | Operational data; retention is controlled by `KEEP_WORK_FILES` and log cleanup. |
| Model directory | Local Cohear model | Large binary data; reinstall or restore only from an approved model source. |
| `cohear` binary | CPU or CUDA transcription executable | Reinstall or restore separately from the application publish. |

## Dependencies

### Required software

- .NET 8 runtime for host execution; .NET 8 SDK for source builds or publishing
- MailKit/MimeKit-compatible .NET dependencies restored from NuGet
- Reachable IMAP and SMTP endpoints and valid account credentials
- A compatible local Cohear executable and model
- `ffmpeg`
- Docker Engine and Docker Compose for container operation
- NVIDIA drivers and a CUDA-built Cohear executable for GPU Compose
- Ubuntu 24.04 or an equivalent systemd Linux host for the documented Linux deployment
- Windows PowerShell, optional Task Scheduler, and optional NSSM for Windows automation

### Container dependencies

`CohearMailTranscriber/Dockerfile` uses `mcr.microsoft.com/dotnet/sdk:8.0` for build,
`mcr.microsoft.com/dotnet/runtime:8.0` for runtime, and installs `ffmpeg`. The runtime
container runs as the `app` user (UID 10001).

`compose.yaml` mounts:

- `./data:/var/lib/cohear-mail`
- host binary, model, and ffmpeg paths read-only
- optional host security env and RSA key files read-only

It drops all Linux capabilities and sets `no-new-privileges`. The GPU overlay adds
`gpus: all`.

## Known Constraints

- No public health endpoint, metrics endpoint, or external health probe is provided.
- The container configuration has no Compose healthcheck.
- The administrator listens on loopback only and exposes configuration editing endpoints;
  remote or unauthenticated administration is not supported.
- IMAP and SMTP certificate revocation checks remain enabled; this implementation does not
  disable certificate validation.
- Mail behavior depends on provider-specific MIME, IMAP flags, UID behavior, sender identity,
  SMTP identity, and TLS support.
- Mail state is local to the configured state file. Multiple daemons sharing one mailbox must
  coordinate shared state and should not run without an operational ownership rule.
- The state file is not a distributed transaction record; a mailbox update or SMTP delivery
  interruption can require operator reconciliation.
- GPU support requires matching NVIDIA, driver, container runtime, and CUDA/Cohear versions.
- Cohear model size and transcription time require sufficient memory and disk capacity.
- `ffmpeg` normalization may fail for damaged or unsupported audio.
- Work-file cleanup and log retention are local operator responsibilities.
- Backup and restore do not automatically preserve a live mailbox provider's server-side state.
- This service is intended for controlled mailboxes and private workloads; it does not provide
  malware scanning, multi-tenant isolation, public relay features, or transcription quality guarantees.
