# Third-Party License Bundle

This folder is the canonical source for third-party license texts that must be distributed with release artifacts (images, binaries, installers).

## Best-practice policy

1. Keep one entry per shipped third-party component in `components/`.
2. Store the exact upstream license text in `texts/` (do not paraphrase).
3. Record source URL, version/revision, and retrieval date in the component entry.
4. Update this folder whenever dependencies, base images, model sources, or bundled binaries change.
5. Treat missing required license text as a release blocker.

## Structure

- `components/`: component metadata and mapping to license texts.
- `components/REQUIRED_COMPONENTS.md`: release checklist for required coverage.
- `texts/`: exact license texts shipped with artifacts.

## Release integration

Build scripts package this directory into image artifacts under `/licenses/third_party`.
`THIRD_PARTY_NOTICES.md` remains the human-readable inventory; this folder contains distributable license texts.

## Verification note

Some components remain marked with `LicenseRef-*` or `needs-*` status until upstream license text verification is completed (for example variant-specific FFmpeg binaries and packages with non-standard/compound licensing such as PyTorch and NumPy).
