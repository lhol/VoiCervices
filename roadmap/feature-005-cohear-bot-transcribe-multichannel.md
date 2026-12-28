# Feature 005 - CohearBotTranscribe (Multi-Channel Media Transcription)

## Goal

Create a new project folder `CohearBotTranscribe` as a streamlined clone/evolution of `CohearMailTranscriber`, preserving current transcription capabilities while adding multi-channel message ingestion (for example WhatsApp, Threema, Discord, and further services).

## Scope

- New project: `CohearBotTranscribe` (based on `CohearMailTranscriber` behavior and architecture).
- Shared/transferred core capabilities from mail transcriber:
  - configuration model
  - `cohear` invocation flow
  - transcription lifecycle and error handling
  - runtime/deployment compatibility already established in earlier features
- New inbound connectors for message services:
  - WhatsApp
  - Threema
  - Discord
  - extensible provider interface for additional services
- Media handling pipeline:
  - accept audio/video message attachments
  - normalize all supported media to **mono WAV 16 kHz**
  - pass normalized WAV to `cohear` for transcription
- Reply/output adapters:
  - send transcription result back to originating channel/thread where supported
- Documentation streamlining:
  - remove duplicated docs where shared behavior can be referenced once
  - define clear split between shared core docs and channel-specific docs

## Functional Plan

1. Clone and streamline baseline:
   - create `CohearBotTranscribe` from `CohearMailTranscriber`
   - remove mail-only assumptions from naming/config abstraction
2. Extract shared transcription core:
   - isolate reusable media/transcription pipeline services
   - keep mail-specific integration behind adapter boundaries
3. Implement channel connector contract:
   - common inbound message envelope
   - provider auth/session handling abstraction
   - attachment metadata contract (mime, codec/container hints, size, source id)
4. Implement media normalization pipeline:
   - detect supported audio/video formats
   - transcode to mono WAV 16 kHz with deterministic settings
   - enforce validation gates before `cohear` handoff
5. Implement provider adapters:
   - WhatsApp adapter
   - Threema adapter
   - Discord adapter
   - fallback/queue strategy for transient provider errors
6. Implement outbound transcription response:
   - map transcription text to provider reply message
   - include correlation/tracing id in logs for request/response pairing
7. Streamline docs and operator flows:
   - unified setup and runtime docs
   - channel-specific config appendices

## Non-Functional Requirements

- Keep behavioral parity with existing mail transcription flow for transcription quality and operational robustness.
- Preserve secure credential handling patterns already used in existing services.
- Ensure deterministic media conversion output (`mono`, `16_000 Hz`, WAV PCM target).
- Channel failures must be isolated (one provider outage must not stop others).
- Logging and diagnostics must remain actionable and privacy-conscious.

## Deliverables

- New `CohearBotTranscribe` project folder with channel adapter architecture.
- Working inbound connectors for WhatsApp, Threema, and Discord.
- Media normalization component producing mono WAV 16 kHz for all supported inputs.
- Updated docs set with streamlined shared + channel-specific guidance.
- Migration note describing retained/reused components from `CohearMailTranscriber`.

## Implementation Notes (current baseline)

- The first implementation provides provider adapters via channel-specific JSON inbox/outbox
  contracts, enabling integration from WhatsApp/Threema/Discord export bridges or webhook
  forwarders without hard-coding provider SDK dependencies.
- Adapter contract and shared processing core are implemented in
  `CohearBotTranscribe/src/CohearBotTranscribe/Program.cs` through
  `IMessageChannelAdapter`, `FolderJsonChannelAdapter`, and shared normalization/transcription
  pipeline functions.

## Acceptance Criteria

- `CohearBotTranscribe` can receive message attachments from WhatsApp, Threema, and Discord adapters.
- Audio and video attachments are converted to mono WAV 16 kHz before transcription.
- `cohear` receives normalized WAV input and returns transcription that is sent back through the source channel (where supported by provider API).
- Existing `CohearMailTranscriber` remains buildable and operational (no regression introduced by shared-component extraction).
- Documentation clearly describes setup, supported channels, media constraints, and troubleshooting.
