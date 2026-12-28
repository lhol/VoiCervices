[CmdletBinding()]
param(
  [ValidateSet('check','prepare','run','logs','stop','status')]
  [string]$Command = 'run',
  [ValidateSet('docker','docker-sbx','openshell','podman')]
  [string]$Runtime = 'docker',
  [ValidateSet('dev','test','prod')]
  [string]$Profile = 'dev',
  [string]$EnvTemplate = '',
  [string]$OutputEnv = '',
  [string]$SecurityEnv = '',
  [string]$SecurityKey = '',
  [string]$WorkDir = '',
  [string]$StateFile = '',
  [string]$CohearBinary = '',
  [string]$FfmpegBinary = '',
  [ValidateSet('mapped','nano','2b','both')]
  [string]$ModelSet = 'mapped',
  [ValidateSet('nano','2b','both')]
  [string]$MappedModelSet = 'nano',
  [ValidateSet('nano','2b')]
  [string]$ActiveModel = 'nano',
  [string]$ModelRoot = '',
  [string]$NanoSha256 = '',
  [string]$Model2bSha256 = '',
  [switch]$SkipModelBootstrap
)

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $PSCommandPath
$bashScript = Join-Path $scriptDir 'run-one-stop-linux.sh'
if (-not (Test-Path $bashScript)) {
  throw "Missing helper script: $bashScript"
}

$bashExecutable = Get-Command bash -ErrorAction SilentlyContinue
if (-not $bashExecutable) {
  throw "bash is required to run this script. Install Git Bash, WSL, or another bash runtime."
}

$resolvedBashScript = (Resolve-Path -LiteralPath $bashScript).Path
$normalizedScriptPath = $resolvedBashScript.Replace('\', '/')
if ($normalizedScriptPath -match '^([A-Za-z]):/(.+)$') {
  $drive = $Matches[1].ToLowerInvariant()
  $tail = $Matches[2]
  $bashScriptUnix = "/mnt/$drive/$tail"
}
else {
  throw "Unsupported script path for bash: $resolvedBashScript"
}

$argsList = @(
  '--command', $Command,
  '--runtime', $Runtime,
  '--profile', $Profile
)

if ($EnvTemplate) { $argsList += @('--env-template', $EnvTemplate) }
if ($OutputEnv) { $argsList += @('--output-env', $OutputEnv) }
if ($SecurityEnv) { $argsList += @('--security-env', $SecurityEnv) }
if ($SecurityKey) { $argsList += @('--security-key', $SecurityKey) }
if ($WorkDir) { $argsList += @('--work-dir', $WorkDir) }
if ($StateFile) { $argsList += @('--state-file', $StateFile) }
if ($CohearBinary) { $argsList += @('--cohear-binary', $CohearBinary) }
if ($FfmpegBinary) { $argsList += @('--ffmpeg-binary', $FfmpegBinary) }
if ($ModelSet) { $argsList += @('--model-set', $ModelSet) }
if ($MappedModelSet) { $argsList += @('--mapped-model-set', $MappedModelSet) }
if ($ActiveModel) { $argsList += @('--active-model', $ActiveModel) }
if ($ModelRoot) { $argsList += @('--model-root', $ModelRoot) }
if ($NanoSha256) { $argsList += @('--nano-sha256', $NanoSha256) }
if ($Model2bSha256) { $argsList += @('--model-2b-sha256', $Model2bSha256) }
if ($SkipModelBootstrap.IsPresent) { $argsList += '--skip-model-bootstrap' }

$quotedArgs = $argsList | ForEach-Object { "'$($_.Replace("'", "''"))'" }
$bashCommand = "'$bashScriptUnix' " + ($quotedArgs -join ' ')
& $bashExecutable.Source -lc $bashCommand
if ($LASTEXITCODE -ne 0) {
  exit $LASTEXITCODE
}
