#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
set -a; [ -f .env ] && source .env; set +a
mkdir -p models outputs
IMAGE=local/fast-cohere-transcribe:latest
docker compose build
# Upstream bootstrap lädt und prüft die exakt benötigten Artefakte. Das Modellvolume bleibt auf dem Host.
docker compose run --rm --entrypoint bash fast-cohere-transcribe -lc '
set -e
cd /opt/fast
export COHERE_2B_MODELS=/opt/fast/models
if [ "${MODEL_SIZE:-nano}" = 2b ]; then
  if [ "${ACCURACY:-balanced}" = fast ]; then python3.12 tools/bootstrap.py fast; else python3.12 tools/bootstrap.py tuned; fi
else
  if [ -f nano/tools/bootstrap.py ]; then python3.12 nano/tools/bootstrap.py; elif [ -f nano/bootstrap.py ]; then python3.12 nano/bootstrap.py; else exit 3; fi
fi'
