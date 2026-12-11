#!/usr/bin/env bash
set -euo pipefail
FILE="${1:?Aufruf: $0 audio.wav}"
PORT="${PORT:-8011}"
curl --fail --show-error -X POST "http://127.0.0.1:${PORT}/v1/audio/transcriptions" -F "file=@${FILE}" -F "language=${LANGUAGE:-de}"
