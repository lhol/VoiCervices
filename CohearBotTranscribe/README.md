# CohearBotTranscribe

CohearBotTranscribe is a multi-channel transcription worker. It ingests media messages from
channel-specific inboxes (WhatsApp, Threema, Discord), normalizes audio/video to mono WAV 16 kHz,
transcribes with local `cohear`, and writes channel replies to channel-specific outboxes.

## What this baseline provides

- Shared transcription core (normalize + transcribe + reply envelope generation).
- Adapter boundary via `IMessageChannelAdapter`.
- Built-in channel adapters:
  - `whatsapp`
  - `threema`
  - `discord`
- Channel isolation: one channel failure does not stop other channels in the same poll loop.
- Deterministic normalization (`pcm_s16le`, mono, 16 kHz).

## Ingestion contract (JSON inbox)

Each adapter reads `*.json` files from its `*_INBOX_DIR`.

Payload format:

```json
{
  "messageId": "msg-123",
  "conversationId": "conv-7",
  "sender": "user-or-handle",
  "attachments": [
    { "path": "./media/voice-1.ogg", "name": "voice-1.ogg", "mimeType": "audio/ogg" },
    { "path": "./media/video-1.mp4", "name": "video-1.mp4", "mimeType": "video/mp4" }
  ]
}
```

`path` may be absolute or relative to the payload file directory.

## Reply contract (JSON outbox)

For each processed message, CohearBotTranscribe writes a reply JSON into `*_OUTBOX_DIR` with:

- success/error state
- generated body text
- transcript entries per attachment

## Quick start

1. Copy env:

```bash
cp .env.example .env
```

2. Set `COHEAR_BINARY_*`, `COHEAR_MODEL_PATH_*`, and `FFMPEG_BINARY_*`.
3. Add one test payload in a channel inbox (for example
   `data/channels/discord/inbox/test.json`) with at least one audio/video attachment.
4. Run once:

```bash
dotnet run --project src/CohearBotTranscribe/CohearBotTranscribe.csproj -- --mode once
```

## Runtime modes

- `--mode daemon` (default): poll continuously
- `--mode once`: one bounded poll and exit
- `--mode admin`: local admin server

## Main configuration

- Channel enable flags: `WHATSAPP_ENABLED`, `THREEMA_ENABLED`, `DISCORD_ENABLED`
- Channel base directory: `CHANNELS_BASE_DIR`
- Polling/schedule: `POLL_SECONDS`, `SCHEDULE_*`
- Media rules:
  - `AUDIO_EXTENSIONS`
  - `VIDEO_EXTENSIONS`
  - `NORMALIZE_EXTENSIONS`
  - `NORMALIZE_SAMPLE_RATE=16000`
- Limits: `MAX_MESSAGES_PER_RUN`, `MAX_ATTACHMENT_MIB`

## Security env support

If `COHEAR_SECURITY_ENV_FILE` and `COHEAR_SECURITY_PRIVATE_KEY_PATH` are set, `RSA4096:...`
values are decrypted at startup (also supports channel token fields).

## Build

```bash
dotnet build src/CohearBotTranscribe/CohearBotTranscribe.csproj -c Release
```
