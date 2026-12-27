#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
cd "$repo_root"

DOCKER_CMD=""
if command -v docker >/dev/null 2>&1; then
  DOCKER_CMD="docker"
elif command -v docker.exe >/dev/null 2>&1; then
  DOCKER_CMD="docker.exe"
fi

if [[ -z "$DOCKER_CMD" ]]; then
  echo "docker is required for actionlint checks." >&2
  exit 1
fi

if [[ "$DOCKER_CMD" == "docker" ]] && ! docker info >/dev/null 2>&1 && command -v docker.exe >/dev/null 2>&1; then
  DOCKER_CMD="docker.exe"
fi

echo "== actionlint (docker) =="
"$DOCKER_CMD" run --rm -v "${repo_root}:/repo" -w /repo rhysd/actionlint:latest -color

if command -v act >/dev/null 2>&1; then
  echo "== act dry-run =="
  act -W .github/workflows/manual-image-matrix-build.yml -n workflow_dispatch
  act -W .github/workflows/manual-cohear-mail-image-build.yml -n workflow_dispatch
  act -W .github/workflows/container-security-rebuild-check.yml -n workflow_dispatch
else
  echo "act not found. Skipping act dry-run checks."
fi

echo "Workflow checks passed."
