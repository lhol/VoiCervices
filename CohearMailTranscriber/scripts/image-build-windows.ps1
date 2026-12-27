[CmdletBinding()]
param(
  [ValidateSet('mapped','nano','2b','both')]
  [string]$ModelSet = 'mapped',
  [ValidateSet('cpu','cpu-gpu')]
  [string]$ComputeMode = 'cpu',
  [string]$ImageVersion = '0.1.0',
  [string]$ImageRepository = 'ghcr.io/lhol/cohear-mail-transcriber-app',
  [string]$ImageRevision = '',
  [string]$LicenseManifest = 'THIRD_PARTY_NOTICES.md',
  [string]$Platforms = '',
  [string]$CohearBaseImage = '',
  [string]$CacheFrom = '',
  [string]$CacheTo = '',
  [switch]$DryRun,
  [switch]$PushImage
)

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $PSCommandPath
$bashScript = Join-Path $scriptDir 'image-build-linux.sh'
if (-not (Test-Path $bashScript)) {
  throw "Missing helper script: $bashScript"
}

$bashExecutable = Get-Command bash -ErrorAction SilentlyContinue
if (-not $bashExecutable) {
  throw "bash is required to run this script. Install Git Bash, WSL, or another bash runtime."
}

$argsList = @(
  '--model-set', $ModelSet,
  '--compute-mode', $ComputeMode,
  '--image-version', $ImageVersion,
  '--image-repository', $ImageRepository,
  '--license-manifest', $LicenseManifest
)

if ($ImageRevision) { $argsList += @('--image-revision', $ImageRevision) }
if ($Platforms) { $argsList += @('--platforms', $Platforms) }
if ($CohearBaseImage) { $argsList += @('--cohear-base-image', $CohearBaseImage) }
if ($CacheFrom) { $argsList += @('--cache-from', $CacheFrom) }
if ($CacheTo) { $argsList += @('--cache-to', $CacheTo) }
if ($DryRun.IsPresent) { $argsList += '--dry-run' }
if ($PushImage.IsPresent) { $argsList += '--push' }

$resolvedBashScript = (Resolve-Path -LiteralPath $bashScript).Path
$normalizedScriptPath = $resolvedBashScript.Replace('\', '/')
if ($normalizedScriptPath -match '^([A-Za-z]):/(.+)$') {
  $drive = $Matches[1].ToLowerInvariant()
  $tail = $Matches[2]
  $bashScriptUnix = "/mnt/$drive/$tail"
} else {
  throw "Unsupported script path for bash: $resolvedBashScript"
}
$quotedArgs = $argsList | ForEach-Object { "'$($_.Replace("'", "''"))'" }
$bashCommand = "'$bashScriptUnix' " + ($quotedArgs -join ' ')
& $bashExecutable.Source -lc $bashCommand
