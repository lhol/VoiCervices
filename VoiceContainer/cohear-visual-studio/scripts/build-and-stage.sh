#!/usr/bin/env bash
set -euo pipefail

variant="${1:-cpu}"
architecture="${2:-$(uname -m)}"
target_dir="${3:-}"

case "$variant" in cpu|cuda13) ;; *) echo "Variant must be cpu or cuda13" >&2; exit 2 ;; esac
case "$architecture" in x86_64|amd64) architecture=x64 ;; aarch64|arm64) architecture=arm64 ;; *) echo "Unsupported architecture: $architecture" >&2; exit 2 ;; esac

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if [[ -z "$target_dir" ]]; then
  target_dir="$root/../../CohearMailTranscriber/run/cohear/${architecture}-${variant}"
fi
mkdir -p "$target_dir"

for tool in git cmake; do command -v "$tool" >/dev/null || { echo "Missing dependency: $tool" >&2; exit 1; }; done
"$root/scripts/fetch-cohear.sh"
preset="linux-${architecture}-${variant}"
cmake --preset "$preset"
cmake --build --preset "$preset" --parallel

build_root="$root/out/build/$preset"
found=0
while IFS= read -r -d '' file; do
  install -m 0755 "$file" "$target_dir/$(basename "$file")"
  found=1
done < <(find "$build_root" -type f \( -name cohear -o -name cohear_server \) -print0)

if [[ "$found" -ne 1 ]]; then echo "No Cohear binaries found after build" >&2; exit 1; fi
printf 'Variant=%s\nArchitecture=%s\nBuilt=%s\n' "$variant" "$architecture" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$target_dir/build-info.txt"
echo "Cohear binaries installed: $target_dir"
