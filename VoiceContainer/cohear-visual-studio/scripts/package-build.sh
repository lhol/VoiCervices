#!/usr/bin/env bash
set -euo pipefail
preset="${1:?preset required}"
out="${2:?output directory required}"
build="out/build/${preset}"
mkdir -p "$out"
found=0
while IFS= read -r -d '' f; do
  cp "$f" "$out/"
  found=1
done < <(find "$build" -type f \( -name cohear -o -name cohear_server -o -name cohear.exe -o -name cohear_server.exe \) -print0)
if [ "$found" -ne 1 ]; then
  echo "No cohear binaries found below $build" >&2
  exit 1
fi
