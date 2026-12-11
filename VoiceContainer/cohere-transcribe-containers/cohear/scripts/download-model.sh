#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
set -a; [ -f .env ] && source .env; set +a
case "${MODEL_SIZE:-nano}" in
 nano) REPO=CohereLabs/cohere-transcribe-2.0-nano ;;
 2b) REPO=CohereLabs/cohere-transcribe-2.0 ;;
 *) echo "MODEL_SIZE muss nano oder 2b sein" >&2; exit 2 ;;
esac
TARGET="models/${REPO#*/}"
mkdir -p "$TARGET"
AUTH=(); [ -n "${HF_TOKEN:-}" ] && AUTH=(-H "Authorization: Bearer ${HF_TOKEN}")
curl -fsSL "${AUTH[@]}" "https://huggingface.co/api/models/${REPO}" \
 | python3 -c 'import json,sys; [print(x["rfilename"]) for x in json.load(sys.stdin)["siblings"]]' \
 | while IFS= read -r f; do
     mkdir -p "$TARGET/$(dirname "$f")"
     curl -fL --retry 3 "${AUTH[@]}" -o "$TARGET/$f" "https://huggingface.co/${REPO}/resolve/main/$f"
   done
printf 'Modell geladen: %s\n' "$TARGET"
