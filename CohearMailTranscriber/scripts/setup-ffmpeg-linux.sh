#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
target_dir="${1:-$root/tools/ffmpeg/linux-x64}"
license_dir="$target_dir/licenses"
mkdir -p "$target_dir"
mkdir -p "$license_dir"
if [[ -x "$target_dir/ffmpeg" ]]; then
  "$target_dir/ffmpeg" -version | head -n 1
  echo "ffmpeg bereits installiert: $target_dir/ffmpeg"
  exit 0
fi

if command -v ffmpeg >/dev/null 2>&1; then
  system_bin="$(command -v ffmpeg)"
  install -m 0755 "$system_bin" "$target_dir/ffmpeg"
  if [[ -f "/usr/share/doc/ffmpeg/copyright" ]]; then
    install -m 0644 "/usr/share/doc/ffmpeg/copyright" "$license_dir/ffmpeg-system-copyright.txt"
  fi
  "$target_dir/ffmpeg" -version | head -n 1
  echo "ffmpeg aus dem System übernommen: $target_dir/ffmpeg"
  exit 0
fi

tmp_tgz="$(mktemp)"
trap 'rm -f "$tmp_tgz"' EXIT

curl -fsSL "https://johnvansickle.com/ffmpeg/releases/ffmpeg-release-amd64-static.tar.xz" -o "$tmp_tgz"
extract_dir="$(mktemp -d)"
trap 'rm -f "$tmp_tgz"; rm -rf "$extract_dir"' EXIT
tar -xJf "$tmp_tgz" -C "$extract_dir"

bin_path="$(find "$extract_dir" -type f -name ffmpeg | head -n 1)"
if [ -z "$bin_path" ]; then
  echo "ffmpeg binary nicht gefunden" >&2
  exit 1
fi

install -m 0755 "$bin_path" "$target_dir/ffmpeg"

license_files_found=0
while IFS= read -r -d '' f; do
  install -m 0644 "$f" "$license_dir/$(basename "$f")"
  license_files_found=1
done < <(find "$extract_dir" -type f \( -iname 'copying*' -o -iname 'license*' -o -iname 'notice*' \) -print0)

if [[ "$license_files_found" -eq 0 ]]; then
  if [[ -f "$root/third_party_licenses/texts/FFmpeg-COPYING.GPLv3.txt" ]]; then
    install -m 0644 "$root/third_party_licenses/texts/FFmpeg-COPYING.GPLv3.txt" "$license_dir/FFmpeg-COPYING.GPLv3.txt"
  fi
  if [[ -f "$root/third_party_licenses/texts/FFmpeg-COPYING.LGPLv2.1.txt" ]]; then
    install -m 0644 "$root/third_party_licenses/texts/FFmpeg-COPYING.LGPLv2.1.txt" "$license_dir/FFmpeg-COPYING.LGPLv2.1.txt"
  fi
fi

echo "ffmpeg installiert: $target_dir/ffmpeg"
