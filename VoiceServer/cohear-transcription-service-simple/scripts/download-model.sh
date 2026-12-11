#!/usr/bin/env bash
set -euo pipefail
MODEL="${1:-nano}"
case "$MODEL" in
  nano) REPO="CohereLabs/cohere-transcribe-2.0-nano" ;;
  2b|full) REPO="CohereLabs/cohere-transcribe-2.0" ;;
  *) echo "Usage: $0 nano|2b" >&2; exit 2 ;;
esac
mkdir -p models
if command -v hf >/dev/null 2>&1; then
  hf download "$REPO" --local-dir "models/${REPO#*/}"
else
  echo "Install HF CLI: python3 -m pip install huggingface_hub[cli]" >&2
  exit 1
fi
