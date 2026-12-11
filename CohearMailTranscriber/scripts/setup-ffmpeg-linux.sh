#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
target_dir="${1:-$root/tools/ffmpeg/linux-x64}"
mkdir -p "$target_dir"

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
echo "ffmpeg installiert: $target_dir/ffmpeg"
