#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
dotnet publish src/CohearBotTranscribe/CohearBotTranscribe.csproj -c Release -r linux-x64 --self-contained false -o publish/linux-x64

