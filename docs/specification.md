# Cohear Mail Transcriber Product Specification

## Purpose

Cohear Mail Transcriber polls a mail account for audio attachments, converts them to a predictable WAV format, transcribes them with a local Cohear model, and sends the transcript back by email. The service is intended for controlled mailboxes and private or local transcription workloads. It must not require an external transcription API.

## Scope

### In scope

- Polling an IMAP mailbox on a configured schedule or for one explicit run.
- Processing only messages selected by configured filters: unread state, sender allowlist, subject keyword, and attachment type.
- Saving attachments in a per-message work directory, validating file names and attachment size, and cleaning work files according to configuration.
- Normalizing supported audio formats with `ffmpeg` to PCM 16-bit, mono, 16 kHz WAV.
- Transcribing each normalized attachment with the configured local `cohear` binary and model.
- Returning a reply to the configured recipient: `Reply-To`, `From`, or a static address.
- Including the transcript in the plain-text reply and attaching the original audio files.
- Creating threaded replies with `In-Reply-To`, `References`, and an anti-loop header.
- Recording processed messages in a state file so a restart does not resend duplicates.
- Supporting local execution on Windows and Linux, Docker Compose with CPU or NVIDIA GPU support, Linux systemd, Windows Task Scheduler, and Windows service or autostart installations.
- Optional RSA-4096/OAEP-SHA-256 protection for mail secrets and a localhost-only administration mode.
- Operational configuration, timestamped logs, retry-friendly scheduling, and configurable handling of the source mail.

### Out of scope

- Hosting or operating a public mail relay or web upload service.
- Cloud transcription, automatic model licensing, or transcription quality guarantees.
- A general-purpose mail client, calendar client, or mailbox management interface.
- Automatic malware scanning or legal classification of uploaded or emailed content.
- Guaranteed processing of every mailbox provider behavior, attachment format, or provider-specific MIME representation.
- Multi-tenant isolation beyond operating separate configured service instances.
- Replacing the local Cohear model or `ffmpeg` software in this specification.

## Behavior Contracts

### Mail polling

- The default run mode is `daemon`; `--mode once` performs one poll and exits, and `--mode admin` starts only the localhost administration server.
- A daemon polls at `POLL_SECONDS`, falling back to `POLL_MINUTES * 60`, and does not process outside `SCHEDULE_DAYS` and the configured weekday/Saturday time windows.
- `ONLY_UNREAD=true` selects unread messages; `false` selects all messages subject to `MAX_MESSAGES_PER_RUN`.
- Processing starts with the newest or next result set as returned by IMAP, but each run is bounded to `MAX_MESSAGES_PER_RUN`.
- A message is ignored without being duplicated if it is loop traffic, has no disallowed sender match that can be processed, lacks a matching subject keyword, has no recognized audio attachment, or is already recorded as processed.
- `ALLOWED_SENDER_LIST` and `KEYWORD` are optional filters. When configured, the sender address and subject must match.
- The sender allowlist supports comma- or semicolon-separated addresses and ignores case.
- A processed UID is keyed by IMAP `UIDVALIDITY:UID` and persisted in `STATE_FILE`.

### Attachment and transcription flow

- Recognized attachment extensions come from `AUDIO_EXTENSIONS`; the default set is `.wav, .mp3, .m4a, .flac, .ogg, .opus, .aac, and .wma`.
- Attachment file names must be safely handled. A named attachment is accepted only when its decoded size is at or below `MAX_ATTACHMENT_MIB`.
- Extensions listed in `NORMALIZE_EXTENSIONS` are normalized with `ffmpeg`; the default target is PCM `s16le`, mono, and `NORMALIZE_SAMPLE_RATE` Hz (16000 by default).
- A recognized audio attachment that is not configured for normalization is passed to `cohear` unchanged.
- Each attachment is transcribed separately with the configured model path and optional language, cleaning, INT8, CUDA, thread, dither, and timing arguments.
- `cohear` and `ffmpeg` process failures or process timeouts fail the current message without failing the whole polling loop.
- Work directories may be retained with `KEEP_WORK_FILES=true`; otherwise they are removed after success or failure.

### Reply and mailbox state

- The reply recipient is selected by `RETURN_TO`: `ReplyTo`, `From`, or a static `Address`/`Static` value.
- Reply subject, thread headers, sender identity, reply text, attachments, and loop-header behavior are generated for each source message.
- The success reply contains one transcript section per attachment and reattaches the original decoded audio.
- Optional timing diagnostics are included only when `INCLUDE_TIMING=true`.
- After successful SMTP delivery, `ORIGINAL_MAIL_ACTION=read` marks the source as `Answered` and `Seen`; `delete` marks it deleted and expunges it.
- State is recorded only after the configured mailbox success action completes.
- With `SEND_ERROR_REPLY=true`, a failure reply is sent through SMTP. `MARK_SEEN_ON_ERROR=true` marks a failed source as seen.
- The loop header configured by `LOOP_HEADER` is added to replies and prevents a reply from being processed as new input.

### Configuration and secrets

- Required baseline settings are IMAP host, IMAP credentials, SMTP delivery settings or a provider fallback, mail sender identity, Cohear binary, model path, and writable work/state paths.
- Environment variables may use common or OS-specific binary, model, work, and state settings. OS-specific values take precedence for Windows or Linux.
- `COHEAR_SECURITY_ENV_FILE` may contain a separate security environment. When `COHEAR_SECURITY_PRIVATE_KEY_PATH` is set, supported mail password fields prefixed with `RSA4096:` are decrypted locally with RSA-OAEP/SHA-256.
- Plain-text secret files must be protected by operating-system permissions and must not be committed.
- The Docker mode uses a non-root application user, read-only binary/model/ffmpeg mounts, dropped Linux capabilities, and `no-new-privileges`.
- IMAP and SMTP certificate revocation checks remain enabled. TLS must be selected explicitly through the configured security mode.
- The administration server binds only to `127.0.0.1`, defaults to port 5080, and exposes only main configuration and security editing endpoints on the local host.

### One-stop runtime command contract

- The one-stop runtime scripts (`run-one-stop-linux.sh`, `run-one-stop-macos.sh`, `run-one-stop-windows.ps1`) provide a shared command contract: `check`, `prepare`, `run`, `status`, `logs`, `stop`.
- `check` validates runtime dependencies and connectivity for the selected backend (`docker`, `docker-sbx`, `openshell`, `podman`).
- `prepare` generates a validated runtime env file from `.env.example` plus the selected runtime profile (`dev`, `test`, `prod`) and can bootstrap mapped models.
- `run` performs `prepare`, re-validates runtime prerequisites, and starts the selected backend.
- `status` reports runtime state without starting workloads (container status for compose-backed runtimes, PID/log based status for `openshell`).
- `logs` streams runtime logs and `stop` stops runtime workloads with backend-specific behavior.
- `docker-sbx` requires either `DOCKER_SBX_CONTEXT` or `DOCKER_SBX_HOST`, supplied by shell environment or runtime profile.

## Compatibility and Dependencies

### Runtime modes

| Mode | Windows | Linux | Notes |
|---|---|---|---|
| Local process | Supported | Supported | Run with `dotnet run` or a published executable. |
| Once mode | Supported | Supported | Invoke `--mode once` for a single mailbox poll. |
| Daemon mode | Supported | Supported | Invoke `--mode daemon`; daemon is the default. |
| Administration mode | Supported | Supported | Invoke `--mode admin`; listen on localhost only. |
| Docker Compose | Supported where Docker is available | Supported | CPU Compose is the baseline; GPU Compose adds NVIDIA GPU support. |
| Task Scheduler | Supported | Not applicable | Run the once-mode wrapper at a configured interval. |
| Windows service/autostart | Supported | Not applicable | Use the installer-generated service, NSSM, or autostart mechanism. |
| systemd | Not applicable | Supported | Run as a dedicated system user with restricted filesystem access. |

### Required dependencies

- .NET 8 runtime or the .NET 8 SDK for source builds.
- MailKit/MimeKit-compatible IMAP and SMTP providers.
- A reachable IMAP server with a supported TLS/security mode and an SMTP server accepted by the configured account.
- A local Cohear-compatible binary and a compatible local transcription model.
- `ffmpeg` for configured audio normalization.
- A writable work directory and state file location.
- Docker Engine and Compose for container operation.
- Windows PowerShell and optional Task Scheduler/NSSM for Windows automation.
- Ubuntu 24.04 or an equivalent Linux systemd environment for the documented systemd deployment.
- NVIDIA drivers and a CUDA-built Cohear binary for GPU container operation.

## Acceptance Criteria

- [ ] A configured unread email with one or more recognized audio attachments is fetched from the selected IMAP folder.
- [ ] A sender outside `ALLOWED_SENDER_LIST` or a subject outside `KEYWORD` is skipped and recorded according to state rules.
- [ ] An attachment larger than `MAX_ATTACHMENT_MIB` is rejected and produces the configured error behavior.
- [ ] Supported attachments are normalized to PCM 16-bit mono WAV at the configured sample rate before transcription.
- [ ] Each attachment produces a transcript section and the original audio file is attached to the reply.
- [ ] The reply is delivered to the selected `Reply-To`, `From`, or static recipient and preserves the original thread headers.
- [ ] The loop header is present on reply messages and generated replies are not retranscribed.
- [ ] `ORIGINAL_MAIL_ACTION=read` marks the source answered and seen after a successful SMTP delivery.
- [ ] `ORIGINAL_MAIL_ACTION=delete` deletes and expunges the source only after successful SMTP delivery.
- [ ] Restarting in daemon or once mode does not resend a successful message already recorded in state.
- [ ] `--mode once` exits after one bounded poll and `--mode daemon` continues on its configured poll interval and schedule.
- [ ] Local Windows and Linux execution resolve the correct OS-specific binaries, models, work directory, and state file.
- [ ] Docker CPU and GPU Compose configurations start with the expected read-only mounts and service restrictions.
- [ ] One-stop runtime `status` reports backend state without starting workloads.
- [ ] The systemd unit and Windows scheduled-task wrapper execute one service instance with the required environment and logs.
- [ ] Missing or invalid required configuration fails before mailbox processing with an actionable error.
- [ ] `cohear` or `ffmpeg` timeout/failure produces the configured error reply and does not corrupt state or abort unrelated daemon runs.
- [ ] Secrets are never written to working logs or source-controlled default configuration.
- [ ] The administration server listens only on loopback and can read and update the configured main/security environment files.
