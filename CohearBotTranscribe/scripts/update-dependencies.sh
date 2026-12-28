#!/usr/bin/env bash
set -euo pipefail

component="${1:-all}"
model="${2:-nano}"
variant="${3:-cpu}"
settings_dir="${4:-$HOME/.config/CohearMailTransfer}"

case "$component" in all|cohear|ffmpeg|nvvm|dotnet|model) ;; *) echo "Usage: $0 all|cohear|ffmpeg|nvvm|dotnet|model [nano|2b] [cpu|cuda13] [settings-dir]" >&2; exit 2 ;; esac

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cohear_project="$root/../VoiceContainer/cohear-visual-studio"
arch="$(uname -m)"
case "$arch" in x86_64|amd64) arch=x64 ;; aarch64|arm64) arch=arm64 ;; esac
target_cohear="$settings_dir/run/cohear/${arch}-${variant}"
target_ffmpeg="$settings_dir/run/ffmpeg"
if [[ "$model" == "nano" ]]; then target_model="$settings_dir/run/models/cohere-transcribe-2.0-nano"; else target_model="$settings_dir/run/models/cohere-transcribe-2.0"; fi

if [[ "$component" == all || "$component" == ffmpeg ]]; then
  "$root/scripts/setup-ffmpeg-linux.sh" "$target_ffmpeg"
fi
if [[ "$component" == all || "$component" == cohear ]]; then
  "$cohear_project/scripts/build-and-stage.sh" "$variant" "$arch" "$target_cohear"
fi
if [[ "$component" == all || "$component" == model ]]; then
  "$cohear_project/scripts/download-model.sh" "$model" "$target_model"
fi
if [[ "$component" == all || "$component" == nvvm ]]; then
  if command -v apt-get >/dev/null 2>&1; then
    sudo apt-get update
    sudo apt-get install -y nvidia-cuda-toolkit
  else
    echo "NVVM/CUDA konnte nicht automatisch aktualisiert werden: kein apt-get." >&2
  fi
  if [[ "$component" == all || "$component" == dotnet ]]; then
    curl -fsSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh
    bash /tmp/dotnet-install.sh --channel 8.0 --runtime dotnet --install-dir "$settings_dir/runtime/dotnet"
    rm -f /tmp/dotnet-install.sh
  fi
fi
