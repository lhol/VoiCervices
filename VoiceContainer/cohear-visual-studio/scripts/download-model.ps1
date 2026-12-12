param(
    [ValidateSet("nano","2b")][string]$Model = "nano",
    [string]$TargetDir = ""
)
$ErrorActionPreference = "Stop"
$repo = if ($Model -eq "nano") { "CohereLabs/cohere-transcribe-2.0-nano" } else { "CohereLabs/cohere-transcribe-2.0" }
$name = Split-Path $repo -Leaf
$root = Resolve-Path (Join-Path $PSScriptRoot "..")
if ([string]::IsNullOrWhiteSpace($TargetDir)) { $TargetDir = Join-Path $root "models\$name" }
New-Item -ItemType Directory -Force $TargetDir | Out-Null

function Test-CompleteModel([string]$Directory) {
    return (Test-Path (Join-Path $Directory "config.json")) -and
        ((Test-Path (Join-Path $Directory "model.safetensors")) -or (Test-Path (Join-Path $Directory "model.safetensors.index.json")))
}

if (Test-CompleteModel $TargetDir) {
    Write-Host "Cohear model already complete: $TargetDir"
    exit 0
}

$cacheRoot = if ($env:HF_HUB_CACHE) { $env:HF_HUB_CACHE } else { Join-Path $env:USERPROFILE ".cache\huggingface\hub" }
$cacheRepo = Join-Path $cacheRoot "models--CohereLabs--$name"
$snapshots = Join-Path $cacheRepo "snapshots"
if (Test-Path $snapshots) {
    foreach ($snapshot in Get-ChildItem $snapshots -Directory -ErrorAction SilentlyContinue) {
        if (Test-CompleteModel $snapshot.FullName) {
            Copy-Item -Path (Join-Path $snapshot.FullName "*") -Destination $TargetDir -Recurse -Force
            Write-Host "Cohear model reused from Hugging Face cache: $($snapshot.FullName)"
            exit 0
        }
    }
}

if (-not (Get-Command hf -ErrorAction SilentlyContinue)) {
    $python = Get-Command python -ErrorAction SilentlyContinue
    if (-not $python) { $python = Get-Command py -ErrorAction SilentlyContinue }
    if (-not $python) { throw "Python or Hugging Face CLI is required." }
    & $python.Source -m pip install --user -U huggingface_hub
}
if (-not (Get-Command hf -ErrorAction SilentlyContinue)) {
    $hfCandidates = @(
        (Join-Path $env:LOCALAPPDATA "Programs\Python\Python312\Scripts\hf.exe"),
        (Join-Path $env:APPDATA "Python\Scripts\hf.exe")
    )
    foreach ($candidate in $hfCandidates) {
        if (Test-Path $candidate) { $env:PATH = "$(Split-Path $candidate);$env:PATH"; break }
    }
}
if (-not (Get-Command hf -ErrorAction SilentlyContinue)) {
    throw "The Hugging Face CLI 'hf' is still unavailable after installing huggingface_hub."
}

hf download $repo --local-dir $TargetDir
if ($LASTEXITCODE -ne 0) { throw "Model download failed: $repo" }
$files = Get-ChildItem -Path $TargetDir -Recurse -File
if ($files.Count -eq 0) { throw "Model directory is empty: $TargetDir" }
Write-Host "Cohear model ready: $TargetDir"
