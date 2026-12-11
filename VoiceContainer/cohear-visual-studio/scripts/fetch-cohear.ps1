param(
    [string]$Ref = "master",
    [string]$Repository = "https://github.com/lhol/cohear.git"
)
$ErrorActionPreference = "Stop"
$dest = Join-Path $PSScriptRoot "..\third_party\cohear"
if (Test-Path $dest) { Remove-Item -Recurse -Force $dest }
git clone --depth 1 --branch $Ref $Repository $dest
