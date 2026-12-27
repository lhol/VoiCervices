# Required Third-Party License Text Coverage

This checklist tracks components that must have distributable license text entries in `third_party_licenses/`.

## Status

- [x] Cohere model repositories (`cohere-transcribe-2.0-nano`, `cohere-transcribe-2.0`) mapped to Apache-2.0 text.
- [x] MailKit (NuGet)
- [x] FastAPI
- [x] Uvicorn
- [x] HTTPX
- [x] python-multipart
- [x] WebSockets
- [x] Wyoming
- [x] PySilero VAD
- [ ] PyTorch
- [x] Transformers
- [x] Safetensors
- [ ] NumPy
- [ ] FFmpeg binary distribution license text
- [x] cohear upstream repository license text
- [ ] fast-cohere-transcribe upstream repository license text
- [ ] Base image and OS package notice strategy per release variant

Keep this list aligned with `THIRD_PARTY_NOTICES.md` and close all unchecked items before release distribution.
