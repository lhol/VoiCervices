param([string]$Ref = "v0.1.0")
$ErrorActionPreference = "Stop"
$dest = Join-Path $PSScriptRoot "..\third_party\cohear"
if (Test-Path $dest) { Remove-Item -Recurse -Force $dest }
git clone --depth 1 --branch $Ref https://github.com/5z3f/cohear.git $dest
