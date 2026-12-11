#!/usr/bin/env bash
set -euo pipefail
ref="${1:-master}"
repo="${2:-https://github.com/lhol/cohear.git}"
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
rm -rf "${root}/third_party/cohear"
git clone --depth 1 --branch "${ref}" "${repo}" "${root}/third_party/cohear"
