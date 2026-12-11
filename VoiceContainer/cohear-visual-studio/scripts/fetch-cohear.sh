#!/usr/bin/env bash
set -euo pipefail
ref="${1:-v0.1.0}"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
rm -rf "${root}/third_party/cohear"
git clone --depth 1 --branch "${ref}" https://github.com/5z3f/cohear.git "${root}/third_party/cohear"
