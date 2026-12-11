param([ValidateSet("nano","2b")][string]$Model = "nano")
$ErrorActionPreference = "Stop"
$repo = if ($Model -eq "nano") { "CohereLabs/cohere-transcribe-2.0-nano" } else { "CohereLabs/cohere-transcribe-2.0" }
$name = Split-Path $repo -Leaf
New-Item -ItemType Directory -Force models | Out-Null
hf download $repo --local-dir "models/$name"
