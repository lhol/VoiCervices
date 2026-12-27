param(
    [ValidateSet("base", "api")]
    [string]$ImageKind = "base",

    [ValidateSet("mapped", "nano", "2b", "both")]
    [string]$ModelSet = "mapped",

    [ValidateSet("cpu", "cpu-gpu")]
    [string]$ComputeMode = "cpu",

    [string]$ImageVersion = "0.1.0",
    [string]$ImageRepository = "ghcr.io/lhol/cohear-mail-transcriber",
    [string]$ImageRevision = "",
    [string]$LicenseManifest = "THIRD_PARTY_NOTICES.md",
    [string]$Platforms = "",

    [string]$ModelNanoId = "",
    [string]$ModelNanoRevision = "",
    [string]$ModelNanoSha256 = "",
    [string]$ModelNanoLicense = "",
    [ValidateSet("true", "false")]
    [string]$ModelNanoApproved = "false",

    [string]$Model2BId = "",
    [string]$Model2BRevision = "",
    [string]$Model2BSha256 = "",
    [string]$Model2BLicense = "",
    [ValidateSet("true", "false")]
    [string]$Model2BApproved = "false",

    [string]$CacheFrom = "",
    [string]$CacheTo = "",
    [string]$CohearBaseImage = "",

    [switch]$Push,
    [switch]$DryRun
)

$ErrorActionPreference = "Stop"

function Assert-SemVer([string]$Version) {
    if ($Version -notmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$') {
        throw "Invalid ImageVersion '$Version'. Expected SemVer major.minor.patch."
    }
}

function Assert-Sha256([string]$Digest, [string]$Label) {
    if ($Digest -notmatch '^[a-f0-9]{64}$') {
        throw "$Label must be a 64-character lowercase SHA-256 digest."
    }
}

function Require-ModelFields(
    [string]$Id,
    [string]$Revision,
    [string]$Sha256,
    [string]$License,
    [string]$Approved,
    [string]$Label
) {
    if ($Approved -ne "true") {
        throw "$Label requires approved=true."
    }
    if ([string]::IsNullOrWhiteSpace($Id) -or
        [string]::IsNullOrWhiteSpace($Revision) -or
        [string]::IsNullOrWhiteSpace($Sha256) -or
        [string]::IsNullOrWhiteSpace($License)) {
        throw "$Label requires id, revision, sha256, and license."
    }
    Assert-Sha256 -Digest $Sha256 -Label $Label
}

function Get-SafeModelId([string]$Id) {
    $safe = $Id.ToLowerInvariant() -replace '[^a-z0-9]+', '-'
    $safe = $safe.Trim('-')
    if ([string]::IsNullOrWhiteSpace($safe)) {
        throw "Cannot derive safe model id path from '$Id'."
    }
    return $safe
}

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$repoRoot = (Resolve-Path (Join-Path $scriptDir "..")).Path
$projectRoot = (Resolve-Path (Join-Path $repoRoot "..\..")).Path

if ([string]::IsNullOrWhiteSpace($ImageRevision)) {
    $ImageRevision = (git -C $projectRoot rev-parse HEAD).Trim()
}

Assert-SemVer -Version $ImageVersion

if ([string]::IsNullOrWhiteSpace($Platforms)) {
    if ($ComputeMode -eq "cpu") {
        $Platforms = "linux/amd64,linux/arm64"
    }
    else {
        $Platforms = "linux/amd64"
    }
}

if ($ComputeMode -eq "cpu-gpu" -and $Platforms -like "*linux/arm64*") {
    throw "cpu-gpu builds cannot target linux/arm64 in F002 baseline."
}

$licenseManifestPath = Join-Path $projectRoot $LicenseManifest
if (-not (Test-Path -Path $licenseManifestPath -PathType Leaf)) {
    throw "Missing required license manifest: $LicenseManifest"
}
$thirdPartyBundlePath = Join-Path $projectRoot "third_party_licenses"
if (-not (Test-Path -Path $thirdPartyBundlePath -PathType Container)) {
    throw "Missing required third-party license bundle directory: third_party_licenses"
}

$modelInclusion = "operator-mapped"
$modelLicenseState = "none-mapped"
$modelIds = @()

switch ($ModelSet) {
    "mapped" {
        $modelInclusion = "operator-mapped"
        $modelLicenseState = "none-mapped"
        $modelIds = @()
    }
    "nano" {
        Require-ModelFields -Id $ModelNanoId -Revision $ModelNanoRevision -Sha256 $ModelNanoSha256 -License $ModelNanoLicense -Approved $ModelNanoApproved -Label "MODEL_SET=nano"
        $modelInclusion = "bundled-nano"
        $modelLicenseState = "verified-nano"
        $modelIds = @($ModelNanoId)
    }
    "2b" {
        Require-ModelFields -Id $Model2BId -Revision $Model2BRevision -Sha256 $Model2BSha256 -License $Model2BLicense -Approved $Model2BApproved -Label "MODEL_SET=2b"
        $modelInclusion = "bundled-2b"
        $modelLicenseState = "verified-2b"
        $modelIds = @($Model2BId)
    }
    "both" {
        Require-ModelFields -Id $ModelNanoId -Revision $ModelNanoRevision -Sha256 $ModelNanoSha256 -License $ModelNanoLicense -Approved $ModelNanoApproved -Label "MODEL_SET=both(nano)"
        Require-ModelFields -Id $Model2BId -Revision $Model2BRevision -Sha256 $Model2BSha256 -License $Model2BLicense -Approved $Model2BApproved -Label "MODEL_SET=both(2b)"
        $modelInclusion = "bundled-both"
        $modelLicenseState = "verified-both"
        $modelIds = @($ModelNanoId, $Model2BId)
    }
}

$imageTag = "${ImageRepository}:$ModelSet-$ComputeMode-v$ImageVersion"
$distDir = Join-Path $repoRoot "dist\$ModelSet-$ComputeMode-v$ImageVersion"
$metadataFile = Join-Path $distDir "build-metadata.json"
$licenseDir = Join-Path $distDir "licenses"
$modelsDir = Join-Path $licenseDir "models"
New-Item -ItemType Directory -Force -Path $distDir | Out-Null
New-Item -ItemType Directory -Force -Path $modelsDir | Out-Null

$platformList = $Platforms.Split(",") | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne "" }
$primaryPlatform = $platformList[0]

$metadata = [ordered]@{
    schema_version   = "1"
    image_kind       = $ImageKind
    model_set        = $ModelSet
    compute_mode     = $ComputeMode
    image_version    = $ImageVersion
    image_revision   = $ImageRevision
    image_repository = $ImageRepository
    platforms        = $platformList
    model_inclusion  = $modelInclusion
    model_ids        = $modelIds
    cohear_base_image = $CohearBaseImage
    license_manifest = "/licenses/manifest.json"
    image_tag        = $imageTag
}

if ($ImageKind -eq "api" -and [string]::IsNullOrWhiteSpace($CohearBaseImage)) {
    $CohearBaseImage = "ghcr.io/lhol/cohear-mail-transcriber:$ModelSet-$ComputeMode-v$ImageVersion"
    $metadata.cohear_base_image = $CohearBaseImage
}

$metadata | ConvertTo-Json -Depth 8 | Set-Content -Path $metadataFile -Encoding UTF8
Write-Host "Wrote metadata: $metadataFile"

Copy-Item -Path (Join-Path $projectRoot "LICENSE") -Destination (Join-Path $licenseDir "LICENSE") -Force
Copy-Item -Path (Join-Path $projectRoot "THIRD_PARTY_NOTICES.md") -Destination (Join-Path $licenseDir "THIRD_PARTY_NOTICES.md") -Force
Copy-Item -Path $thirdPartyBundlePath -Destination (Join-Path $licenseDir "third_party") -Recurse -Force

@'
{
  "schema_version": "1",
  "app": {
    "license": "MIT",
    "file": "/licenses/LICENSE"
  },
  "third_party": {
    "file": "/licenses/THIRD_PARTY_NOTICES.md"
  },
  "third_party_bundle": {
    "directory": "/licenses/third_party"
  },
  "models": "/licenses/models/manifest.json"
}
'@ | Set-Content -Path (Join-Path $licenseDir "manifest.json") -Encoding UTF8

if ($ModelSet -eq "mapped") {
    @{ schema_version = "1"; models = @() } | ConvertTo-Json -Depth 8 | Set-Content -Path (Join-Path $modelsDir "manifest.json") -Encoding UTF8
}
else {
    $modelEntries = @()
    if ($ModelSet -eq "nano" -or $ModelSet -eq "both") {
        $safe = Get-SafeModelId -Id $ModelNanoId
        $target = Join-Path $modelsDir $safe
        New-Item -ItemType Directory -Force -Path $target | Out-Null
        @(
            "Model identifier: $ModelNanoId"
            "License reference: $ModelNanoLicense"
            "Authoritative source revision: $ModelNanoRevision"
            "SHA-256: $ModelNanoSha256"
        ) | Set-Content -Path (Join-Path $target "LICENSE.txt") -Encoding UTF8
        @(
            "Usage constraints and redistribution terms for model '$ModelNanoId' must be validated against the authoritative upstream source."
            "This artifact records build-time references only."
        ) | Set-Content -Path (Join-Path $target "NOTICE.txt") -Encoding UTF8
        $modelEntries += [ordered]@{
            id = $ModelNanoId
            revision = $ModelNanoRevision
            sha256 = $ModelNanoSha256
            license = $ModelNanoLicense
            source_url = "https://huggingface.co/$ModelNanoId"
            license_file = "/licenses/models/$safe/LICENSE.txt"
            notice_file = "/licenses/models/$safe/NOTICE.txt"
            redistribution_approved = $true
        }
    }
    if ($ModelSet -eq "2b" -or $ModelSet -eq "both") {
        $safe = Get-SafeModelId -Id $Model2BId
        $target = Join-Path $modelsDir $safe
        New-Item -ItemType Directory -Force -Path $target | Out-Null
        @(
            "Model identifier: $Model2BId"
            "License reference: $Model2BLicense"
            "Authoritative source revision: $Model2BRevision"
            "SHA-256: $Model2BSha256"
        ) | Set-Content -Path (Join-Path $target "LICENSE.txt") -Encoding UTF8
        @(
            "Usage constraints and redistribution terms for model '$Model2BId' must be validated against the authoritative upstream source."
            "This artifact records build-time references only."
        ) | Set-Content -Path (Join-Path $target "NOTICE.txt") -Encoding UTF8
        $modelEntries += [ordered]@{
            id = $Model2BId
            revision = $Model2BRevision
            sha256 = $Model2BSha256
            license = $Model2BLicense
            source_url = "https://huggingface.co/$Model2BId"
            license_file = "/licenses/models/$safe/LICENSE.txt"
            notice_file = "/licenses/models/$safe/NOTICE.txt"
            redistribution_approved = $true
        }
    }
    @{ schema_version = "1"; models = $modelEntries } | ConvertTo-Json -Depth 10 | Set-Content -Path (Join-Path $modelsDir "manifest.json") -Encoding UTF8
}

if ($DryRun) {
    Write-Host "Dry run complete."
    exit 0
}

$dockerFile = Join-Path $repoRoot "cohear\Dockerfile.base.release"
if ($ComputeMode -eq "cpu-gpu") {
    $dockerFile = Join-Path $repoRoot "cohear\Dockerfile.base.cuda.release"
}
if ($ImageKind -eq "api") {
    $dockerFile = Join-Path $repoRoot "cohear\Dockerfile.api.release"
    if ($ComputeMode -eq "cpu-gpu") {
        $dockerFile = Join-Path $repoRoot "cohear\Dockerfile.api.cuda.release"
    }
}

$buildContext = Join-Path $repoRoot "cohear"
$buildxMetadataFile = Join-Path $distDir "buildx-metadata.json"

$cohearRef = if ([string]::IsNullOrWhiteSpace($env:COHEAR_REF)) { "master" } else { $env:COHEAR_REF }

$dockerArgs = @(
    "buildx", "build",
    "--file", $dockerFile,
    "--platform", $primaryPlatform,
    "--build-context", "generated_licenses=$licenseDir",
    "--build-context", "generated_metadata=$distDir",
    "--metadata-file", $buildxMetadataFile,
    "--tag", $imageTag,
    "--label", "org.opencontainers.image.title=cohear-mail-transcriber",
    "--label", "org.opencontainers.image.source=https://github.com/lhol/VoiCervices",
    "--label", "org.opencontainers.image.version=$ImageVersion",
    "--label", "org.opencontainers.image.revision=$ImageRevision",
    "--label", "org.opencontainers.image.licenses=MIT",
    "--label", "io.cohear.model-set=$ModelSet",
    "--label", "io.cohear.compute-mode=$ComputeMode",
    "--label", "io.cohear.image-kind=$ImageKind",
    "--label", "io.cohear.platform=$primaryPlatform",
    "--label", "io.cohear.app-license=MIT",
    "--label", "io.cohear.third-party-license-manifest=/licenses/THIRD_PARTY_NOTICES.md",
    "--label", "io.cohear.model-license-state=$modelLicenseState",
    "--label", "io.cohear.model-license-manifest=/licenses/models/manifest.json",
    "--label", "io.cohear.license-manifest=/licenses/manifest.json",
    "--build-arg", "COHEAR_REF=$cohearRef"
)

if ($ImageKind -eq "api") {
    $dockerArgs += @("--build-arg", "COHEAR_BASE_IMAGE=$CohearBaseImage")
    $dockerArgs += @("--label", "io.cohear.base-image=$CohearBaseImage")
}

if ($ComputeMode -eq "cpu-gpu") {
    $cudaArch = if ([string]::IsNullOrWhiteSpace($env:CUDA_ARCHITECTURES)) { "75" } else { $env:CUDA_ARCHITECTURES }
    $cudaDevel = if ([string]::IsNullOrWhiteSpace($env:CUDA_DEVEL_IMAGE)) { "nvidia/cuda:13.0.2-devel-ubuntu24.04" } else { $env:CUDA_DEVEL_IMAGE }
    $cudaRuntime = if ([string]::IsNullOrWhiteSpace($env:CUDA_RUNTIME_IMAGE)) { "nvidia/cuda:13.0.2-runtime-ubuntu24.04" } else { $env:CUDA_RUNTIME_IMAGE }
    $dockerArgs += @("--build-arg", "CUDA_ARCHITECTURES=$cudaArch")
    $dockerArgs += @("--build-arg", "CUDA_DEVEL_IMAGE=$cudaDevel")
    $dockerArgs += @("--build-arg", "CUDA_RUNTIME_IMAGE=$cudaRuntime")
}

if (-not [string]::IsNullOrWhiteSpace($CacheFrom)) {
    $dockerArgs += @("--cache-from", $CacheFrom)
}

if (-not [string]::IsNullOrWhiteSpace($CacheTo)) {
    $dockerArgs += @("--cache-to", $CacheTo)
}

if ($Push) {
    $dockerArgs += "--push"
}
else {
    $dockerArgs += "--load"
}

$dockerArgs += $buildContext

Write-Host "Building image: $imageTag"
& docker @dockerArgs
if ($LASTEXITCODE -ne 0) {
    throw "Docker build failed with exit code $LASTEXITCODE."
}

if (Test-Path -Path $buildxMetadataFile -PathType Leaf) {
    try {
        $metadataJson = Get-Content -Path $buildxMetadataFile -Raw | ConvertFrom-Json
        $digest = $metadataJson.'containerimage.digest'
        if ([string]::IsNullOrWhiteSpace($digest) -and $metadataJson.'containerimage.descriptor') {
            $digest = $metadataJson.'containerimage.descriptor'.digest
        }
        if (-not [string]::IsNullOrWhiteSpace($digest)) {
            Set-Content -Path (Join-Path $distDir "image-digest.txt") -Value $digest -Encoding UTF8
            Write-Host "Resolved image digest: $digest"
        }
    }
    catch {
        Write-Warning "Could not parse buildx metadata file '$buildxMetadataFile': $($_.Exception.Message)"
    }
}

Write-Host "Build completed: $imageTag"
