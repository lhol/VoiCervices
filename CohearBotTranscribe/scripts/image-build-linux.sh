#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  ./scripts/image-build-linux.sh [options]

Options:
  --model-set <mapped|nano|2b|both>     Default: mapped
  --compute-mode <cpu|cpu-gpu>          Default: cpu
  --image-version <semver>              Default: 0.1.0
  --image-repository <repository>       Default: ghcr.io/lhol/cohear-mail-transcriber-app
  --image-revision <git-sha>            Default: current HEAD
  --license-manifest <path>             Default: THIRD_PARTY_NOTICES.md
  --platforms <csv>                     Default: cpu=linux/amd64,linux/arm64; cpu-gpu=linux/amd64
  --cohear-base-image <image-ref>       Optional shared cohear base image reference
  --cache-from <cache-source>           Optional buildx cache source
  --cache-to <cache-destination>        Optional buildx cache destination
  --push                                Push image instead of local load
  --dry-run                             Validate inputs and write metadata, no build
  --help                                Show this help
EOF
}

SEMVER_REGEX='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
project_root="$(cd "$repo_root/.." && pwd)"

MODEL_SET="mapped"
COMPUTE_MODE="cpu"
IMAGE_VERSION="0.1.0"
IMAGE_REPOSITORY="ghcr.io/lhol/cohear-mail-transcriber-app"
IMAGE_REVISION="$(git -C "$project_root" rev-parse HEAD)"
LICENSE_MANIFEST="THIRD_PARTY_NOTICES.md"
IMAGE_PLATFORMS=""
COHEAR_BASE_IMAGE=""
CACHE_FROM=""
CACHE_TO=""
DRY_RUN="false"
PUSH_IMAGE="false"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --model-set) MODEL_SET="${2:-}"; shift 2 ;;
    --compute-mode) COMPUTE_MODE="${2:-}"; shift 2 ;;
    --image-version) IMAGE_VERSION="${2:-}"; shift 2 ;;
    --image-repository) IMAGE_REPOSITORY="${2:-}"; shift 2 ;;
    --image-revision) IMAGE_REVISION="${2:-}"; shift 2 ;;
    --license-manifest) LICENSE_MANIFEST="${2:-}"; shift 2 ;;
    --platforms) IMAGE_PLATFORMS="${2:-}"; shift 2 ;;
    --cohear-base-image|--cohear-image) COHEAR_BASE_IMAGE="${2:-}"; shift 2 ;;
    --cache-from) CACHE_FROM="${2:-}"; shift 2 ;;
    --cache-to) CACHE_TO="${2:-}"; shift 2 ;;
    --dry-run) DRY_RUN="true"; shift ;;
    --push) PUSH_IMAGE="true"; shift ;;
    --help|-h) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage; exit 2 ;;
  esac
done

if [[ "$MODEL_SET" != "mapped" && "$MODEL_SET" != "nano" && "$MODEL_SET" != "2b" && "$MODEL_SET" != "both" ]]; then
  echo "Invalid --model-set: $MODEL_SET" >&2
  exit 2
fi

if [[ "$COMPUTE_MODE" != "cpu" && "$COMPUTE_MODE" != "cpu-gpu" ]]; then
  echo "Invalid --compute-mode: $COMPUTE_MODE" >&2
  exit 2
fi

if [[ ! "$IMAGE_VERSION" =~ $SEMVER_REGEX ]]; then
  echo "Invalid --image-version (must be SemVer major.minor.patch): $IMAGE_VERSION" >&2
  exit 2
fi

if [[ -z "$IMAGE_PLATFORMS" ]]; then
  if [[ "$COMPUTE_MODE" == "cpu" ]]; then
    IMAGE_PLATFORMS="linux/amd64,linux/arm64"
  else
    IMAGE_PLATFORMS="linux/amd64"
  fi
fi

if [[ "$COMPUTE_MODE" == "cpu-gpu" && "$IMAGE_PLATFORMS" == *"linux/arm64"* ]]; then
  echo "cpu-gpu builds cannot target linux/arm64 in current baseline." >&2
  exit 2
fi

license_manifest_source="$project_root/$LICENSE_MANIFEST"
if [[ ! -f "$license_manifest_source" ]]; then
  echo "Missing required license manifest: $LICENSE_MANIFEST" >&2
  exit 2
fi

third_party_bundle_source="$project_root/third_party_licenses"
if [[ ! -d "$third_party_bundle_source" ]]; then
  echo "Missing required third-party license bundle directory: third_party_licenses" >&2
  exit 2
fi

model_license_state="none-mapped"
model_ids_json="[]"
if [[ "$MODEL_SET" == "nano" ]]; then
  model_license_state="referenced-nano"
  model_ids_json='["CohereLabs/cohere-transcribe-2.0-nano"]'
elif [[ "$MODEL_SET" == "2b" ]]; then
  model_license_state="referenced-2b"
  model_ids_json='["CohereLabs/cohere-transcribe-2.0"]'
elif [[ "$MODEL_SET" == "both" ]]; then
  model_license_state="referenced-both"
  model_ids_json='["CohereLabs/cohere-transcribe-2.0-nano","CohereLabs/cohere-transcribe-2.0"]'
fi

image_tag="${IMAGE_REPOSITORY}:${MODEL_SET}-${COMPUTE_MODE}-v${IMAGE_VERSION}"
if [[ -z "$COHEAR_BASE_IMAGE" ]]; then
  COHEAR_BASE_IMAGE="ghcr.io/lhol/cohear-mail-transcriber:${MODEL_SET}-${COMPUTE_MODE}-v${IMAGE_VERSION}"
fi

dist_dir="$repo_root/dist/${MODEL_SET}-${COMPUTE_MODE}-v${IMAGE_VERSION}"
license_dir="$dist_dir/licenses"
models_dir="$license_dir/models"
metadata_file="$dist_dir/build-metadata.json"
buildx_metadata_file="$dist_dir/buildx-metadata.json"
mkdir -p "$models_dir"

platform_json="$(echo "$IMAGE_PLATFORMS" | awk -F',' '{printf "["; for(i=1;i<=NF;i++){gsub(/^ +| +$/,"",$i); printf "%s\"%s\"", (i==1?"":","), $i} printf "]"}')"
primary_platform="${IMAGE_PLATFORMS%%,*}"

cat > "$metadata_file" <<EOF
{
  "schema_version": "1",
  "project": "cohear-mail-transcriber",
  "model_set": "$MODEL_SET",
  "compute_mode": "$COMPUTE_MODE",
  "image_version": "$IMAGE_VERSION",
  "image_revision": "$IMAGE_REVISION",
  "image_repository": "$IMAGE_REPOSITORY",
  "platforms": $platform_json,
  "model_ids": $model_ids_json,
  "cohear_base_image": "$COHEAR_BASE_IMAGE",
  "license_manifest": "/licenses/manifest.json",
  "image_tag": "$image_tag"
}
EOF

cp "$project_root/LICENSE" "$license_dir/LICENSE"
cp "$project_root/THIRD_PARTY_NOTICES.md" "$license_dir/THIRD_PARTY_NOTICES.md"
mkdir -p "$license_dir/third_party"
cp -R "$third_party_bundle_source"/. "$license_dir/third_party/"

cat > "$license_dir/manifest.json" <<EOF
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
EOF

if [[ "$MODEL_SET" == "mapped" ]]; then
  cat > "$models_dir/manifest.json" <<EOF
{
  "schema_version": "1",
  "models": []
}
EOF
else
  cat > "$models_dir/manifest.json" <<EOF
{
  "schema_version": "1",
  "models": $model_ids_json
}
EOF
fi

echo "Wrote metadata: $metadata_file"

if [[ "$DRY_RUN" == "true" ]]; then
  echo "Dry run complete."
  exit 0
fi

dockerfile="$repo_root/Dockerfile.release"
build_context="$repo_root"
declare -a build_cmd
build_cmd=(
  docker buildx build
  --file "$dockerfile"
  --platform "$primary_platform"
  --build-context "generated_licenses=$license_dir"
  --build-context "generated_metadata=$dist_dir"
  --metadata-file "$buildx_metadata_file"
  --tag "$image_tag"
  --label "org.opencontainers.image.title=cohear-mail-transcriber"
  --label "org.opencontainers.image.source=https://github.com/lhol/VoiCervices"
  --label "org.opencontainers.image.version=$IMAGE_VERSION"
  --label "org.opencontainers.image.revision=$IMAGE_REVISION"
  --label "org.opencontainers.image.licenses=MIT"
  --label "io.cohear.model-set=$MODEL_SET"
  --label "io.cohear.compute-mode=$COMPUTE_MODE"
  --label "io.cohear.platform=$primary_platform"
  --label "io.cohear.app-license=MIT"
  --label "io.cohear.third-party-license-manifest=/licenses/THIRD_PARTY_NOTICES.md"
  --label "io.cohear.model-license-state=$model_license_state"
  --label "io.cohear.model-license-manifest=/licenses/models/manifest.json"
  --label "io.cohear.license-manifest=/licenses/manifest.json"
  --label "io.cohear.base-image=$COHEAR_BASE_IMAGE"
  --build-arg "COHEAR_BASE_IMAGE=$COHEAR_BASE_IMAGE"
)

if [[ -n "$CACHE_FROM" ]]; then
  build_cmd+=(--cache-from "$CACHE_FROM")
fi

if [[ -n "$CACHE_TO" ]]; then
  build_cmd+=(--cache-to "$CACHE_TO")
fi

if [[ "$PUSH_IMAGE" == "true" ]]; then
  build_cmd+=(--push)
else
  build_cmd+=(--load)
fi

build_cmd+=("$build_context")

echo "Building image: $image_tag"
"${build_cmd[@]}"

if [[ -f "$buildx_metadata_file" ]]; then
  image_digest="$(sed -n 's/.*"containerimage.digest"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$buildx_metadata_file" | head -n1)"
  if [[ -z "$image_digest" ]]; then
    image_digest="$(sed -n 's/.*"containerimage.descriptor"[[:space:]]*:[[:space:]]*{.*"digest"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$buildx_metadata_file" | head -n1)"
  fi
  if [[ -n "$image_digest" ]]; then
    echo "$image_digest" > "$dist_dir/image-digest.txt"
    echo "Resolved image digest: $image_digest"
  fi
fi

echo "Build completed: $image_tag"
