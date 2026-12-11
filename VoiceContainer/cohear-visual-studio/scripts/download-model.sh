#!/usr/bin/env bash
set -euo pipefail
model="${1:-nano}"
case "$model" in
  nano) repo="CohereLabs/cohere-transcribe-2.0-nano" ;;
  2b) repo="CohereLabs/cohere-transcribe-2.0" ;;
  *) echo "Usage: $0 nano|2b" >&2; exit 2 ;;
esac
mkdir -p models
hf download "$repo" --local-dir "models/${repo##*/}"
