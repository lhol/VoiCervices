#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
test -f .env || cp .env.example .env
exec docker compose --env-file .env -f docker-compose.gpu.yml up -d --build
