[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
  throw 'docker is required for actionlint checks.'
}

Write-Host '== actionlint (docker) =='
docker run --rm -v "${repoRoot}:/repo" -w /repo rhysd/actionlint:latest -color
if ($LASTEXITCODE -ne 0) {
  throw "actionlint failed with exit code $LASTEXITCODE"
}

$actCommand = Get-Command act -ErrorAction SilentlyContinue
if ($actCommand) {
  Write-Host '== act dry-run =='
  & $actCommand.Source -W .github/workflows/manual-image-matrix-build.yml -n workflow_dispatch
  if ($LASTEXITCODE -ne 0) { throw "act failed for manual-image-matrix-build.yml with exit code $LASTEXITCODE" }
  & $actCommand.Source -W .github/workflows/manual-cohear-mail-image-build.yml -n workflow_dispatch
  if ($LASTEXITCODE -ne 0) { throw "act failed for manual-cohear-mail-image-build.yml with exit code $LASTEXITCODE" }
  & $actCommand.Source -W .github/workflows/container-security-rebuild-check.yml -n workflow_dispatch
  if ($LASTEXITCODE -ne 0) { throw "act failed for container-security-rebuild-check.yml with exit code $LASTEXITCODE" }
}
else {
  Write-Host 'act not found. Skipping act dry-run checks.'
}

Write-Host 'Workflow checks passed.'
