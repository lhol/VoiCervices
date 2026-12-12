#!/usr/bin/env bash
set -euo pipefail
model="${1:-nano}"
target_dir="${2:-}"
case "$model" in
  nano) repo="CohereLabs/cohere-transcribe-2.0-nano" ;;
  2b) repo="CohereLabs/cohere-transcribe-2.0" ;;
  *) echo "Usage: $0 nano|2b" >&2; exit 2 ;;
esac
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
name="${repo##*/}"
target_dir="${target_dir:-$root/models/$name}"
mkdir -p "$target_dir"

model_is_complete() {
  local dir="$1"
  [[ -f "$dir/config.json" ]] && [[ -f "$dir/model.safetensors" || -f "$dir/model.safetensors.index.json" ]]
}

if model_is_complete "$target_dir"; then
  echo "Cohear model already complete: $target_dir"
  exit 0
fi

cache_root="${HF_HUB_CACHE:-$HOME/.cache/huggingface/hub}"
cache_repo="$cache_root/models--CohereLabs--${repo##*/}"
if [[ -d "$cache_repo/snapshots" ]]; then
  if [[ -f "$cache_repo/refs/main" ]]; then
    snapshot="$cache_repo/snapshots/$(cat "$cache_repo/refs/main")"
    if model_is_complete "$snapshot"; then
      cp -a "$snapshot"/. "$target_dir"/
      echo "Cohear model reused from Hugging Face cache: $snapshot"
      exit 0
    fi
  fi
  for snapshot in "$cache_repo"/snapshots/*; do
    if [[ -d "$snapshot" ]] && model_is_complete "$snapshot"; then
      cp -a "$snapshot"/. "$target_dir"/
      echo "Cohear model reused from Hugging Face cache: $snapshot"
      exit 0
    fi
  done
fi

if ! command -v hf >/dev/null 2>&1; then
  python3 -m pip install --user -U huggingface_hub
fi
if ! command -v hf >/dev/null 2>&1 && [[ -x "$HOME/.local/bin/hf" ]]; then
  export PATH="$HOME/.local/bin:$PATH"
fi
command -v hf >/dev/null 2>&1 || { echo "Hugging Face CLI 'hf' unavailable" >&2; exit 1; }
hf download "$repo" --local-dir "$target_dir"
find "$target_dir" -type f -print -quit | grep -q . || { echo "Model directory is empty: $target_dir" >&2; exit 1; }
echo "Cohear model ready: $target_dir"
