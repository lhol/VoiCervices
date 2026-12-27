#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  ./scripts/image-build-linux.sh [options]

Options:
  --image-kind <base|api>               Default: base
  --model-set <mapped|nano|2b|both>     Default: mapped
  --compute-mode <cpu|cpu-gpu>          Default: cpu
  --image-version <semver>              Default: 0.1.0
  --image-repository <repository>       Default: ghcr.io/lhol/cohear-mail-transcriber
  --image-revision <git-sha>            Default: current HEAD
  --license-manifest <path>             Default: licenses/manifest.json
  --platforms <csv>                     Default: cpu=linux/amd64,linux/arm64; cpu-gpu=linux/amd64
  --model-nano-id <id>
  --model-nano-revision <rev>
  --model-nano-sha256 <64-hex>
  --model-nano-license <spdx-or-licenseref>
  --model-nano-approved <true|false>    Default: false
  --model-2b-id <id>
  --model-2b-revision <rev>
  --model-2b-sha256 <64-hex>
  --model-2b-license <spdx-or-licenseref>
  --model-2b-approved <true|false>      Default: false
  --cache-from <cache-source>            Optional buildx cache source
  --cache-to <cache-destination>         Optional buildx cache destination
  --cohear-base-image <image-ref>        Required for --image-kind api (or inferred)
  --push                                Push image instead of local load
  --dry-run                             Validate inputs and write metadata, no build
  --help                                Show this help
EOF
}

SEMVER_REGEX='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
SHA256_REGEX='^[a-f0-9]{64}$'

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
project_root="$(cd "$repo_root/../.." && pwd)"

MODEL_SET="mapped"
COMPUTE_MODE="cpu"
IMAGE_KIND="base"
IMAGE_VERSION="0.1.0"
IMAGE_REPOSITORY="ghcr.io/lhol/cohear-mail-transcriber"
IMAGE_REVISION="$(git -C "$project_root" rev-parse HEAD)"
LICENSE_MANIFEST="THIRD_PARTY_NOTICES.md"
IMAGE_PLATFORMS=""
COHEAR_BASE_IMAGE=""

MODEL_NANO_ID=""
MODEL_NANO_REVISION=""
MODEL_NANO_SHA256=""
MODEL_NANO_LICENSE=""
MODEL_NANO_APPROVED="false"

MODEL_2B_ID=""
MODEL_2B_REVISION=""
MODEL_2B_SHA256=""
MODEL_2B_LICENSE=""
MODEL_2B_APPROVED="false"
CACHE_FROM=""
CACHE_TO=""

DRY_RUN="false"
PUSH_IMAGE="false"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --image-kind) IMAGE_KIND="${2:-}"; shift 2 ;;
    --model-set) MODEL_SET="${2:-}"; shift 2 ;;
    --compute-mode) COMPUTE_MODE="${2:-}"; shift 2 ;;
    --image-version) IMAGE_VERSION="${2:-}"; shift 2 ;;
    --image-repository) IMAGE_REPOSITORY="${2:-}"; shift 2 ;;
    --image-revision) IMAGE_REVISION="${2:-}"; shift 2 ;;
    --license-manifest) LICENSE_MANIFEST="${2:-}"; shift 2 ;;
    --platforms) IMAGE_PLATFORMS="${2:-}"; shift 2 ;;
    --model-nano-id) MODEL_NANO_ID="${2:-}"; shift 2 ;;
    --model-nano-revision) MODEL_NANO_REVISION="${2:-}"; shift 2 ;;
    --model-nano-sha256) MODEL_NANO_SHA256="${2:-}"; shift 2 ;;
    --model-nano-license) MODEL_NANO_LICENSE="${2:-}"; shift 2 ;;
    --model-nano-approved) MODEL_NANO_APPROVED="${2:-}"; shift 2 ;;
    --model-2b-id) MODEL_2B_ID="${2:-}"; shift 2 ;;
    --model-2b-revision) MODEL_2B_REVISION="${2:-}"; shift 2 ;;
    --model-2b-sha256) MODEL_2B_SHA256="${2:-}"; shift 2 ;;
    --model-2b-license) MODEL_2B_LICENSE="${2:-}"; shift 2 ;;
    --model-2b-approved) MODEL_2B_APPROVED="${2:-}"; shift 2 ;;
    --cache-from) CACHE_FROM="${2:-}"; shift 2 ;;
    --cache-to) CACHE_TO="${2:-}"; shift 2 ;;
    --cohear-base-image) COHEAR_BASE_IMAGE="${2:-}"; shift 2 ;;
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

if [[ "$IMAGE_KIND" != "base" && "$IMAGE_KIND" != "api" ]]; then
  echo "Invalid --image-kind: $IMAGE_KIND (expected base|api)" >&2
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
  echo "cpu-gpu builds cannot target linux/arm64 in F002 baseline." >&2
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

require_model_fields() {
  local id="$1" rev="$2" sha="$3" license="$4" approved="$5" label="$6"
  if [[ "$approved" != "true" ]]; then
    echo "$label requires approval flag set to true." >&2
    exit 2
  fi
  if [[ -z "$id" || -z "$rev" || -z "$sha" || -z "$license" ]]; then
    echo "$label requires id, revision, sha256, and license." >&2
    exit 2
  fi
  if [[ ! "$sha" =~ $SHA256_REGEX ]]; then
    echo "$label sha256 must be 64 lowercase hex characters." >&2
    exit 2
  fi
}

safe_model_id() {
  local raw="$1"
  local lowered
  lowered="$(echo "$raw" | tr '[:upper:]' '[:lower:]')"
  echo "$lowered" | sed -E 's/[^a-z0-9]+/-/g; s/^-+//; s/-+$//'
}

MODEL_IDS_JSON="[]"
MODEL_INCLUSION="operator-mapped"
MODEL_LICENSE_STATE="none-mapped"

case "$MODEL_SET" in
  mapped)
    MODEL_INCLUSION="operator-mapped"
    MODEL_LICENSE_STATE="none-mapped"
    MODEL_IDS_JSON="[]"
    ;;
  nano)
    require_model_fields "$MODEL_NANO_ID" "$MODEL_NANO_REVISION" "$MODEL_NANO_SHA256" "$MODEL_NANO_LICENSE" "$MODEL_NANO_APPROVED" "MODEL_SET=nano"
    MODEL_INCLUSION="bundled-nano"
    MODEL_LICENSE_STATE="verified-nano"
    MODEL_IDS_JSON="[\"$MODEL_NANO_ID\"]"
    ;;
  2b)
    require_model_fields "$MODEL_2B_ID" "$MODEL_2B_REVISION" "$MODEL_2B_SHA256" "$MODEL_2B_LICENSE" "$MODEL_2B_APPROVED" "MODEL_SET=2b"
    MODEL_INCLUSION="bundled-2b"
    MODEL_LICENSE_STATE="verified-2b"
    MODEL_IDS_JSON="[\"$MODEL_2B_ID\"]"
    ;;
  both)
    require_model_fields "$MODEL_NANO_ID" "$MODEL_NANO_REVISION" "$MODEL_NANO_SHA256" "$MODEL_NANO_LICENSE" "$MODEL_NANO_APPROVED" "MODEL_SET=both (nano)"
    require_model_fields "$MODEL_2B_ID" "$MODEL_2B_REVISION" "$MODEL_2B_SHA256" "$MODEL_2B_LICENSE" "$MODEL_2B_APPROVED" "MODEL_SET=both (2b)"
    MODEL_INCLUSION="bundled-both"
    MODEL_LICENSE_STATE="verified-both"
    MODEL_IDS_JSON="[\"$MODEL_NANO_ID\",\"$MODEL_2B_ID\"]"
    ;;
esac

image_tag="${IMAGE_REPOSITORY}:${MODEL_SET}-${COMPUTE_MODE}-v${IMAGE_VERSION}"
dist_dir="$repo_root/dist/${MODEL_SET}-${COMPUTE_MODE}-v${IMAGE_VERSION}"
metadata_file="$dist_dir/build-metadata.json"
license_dir="$dist_dir/licenses"
models_dir="$license_dir/models"
mkdir -p "$models_dir"

platform_json="$(echo "$IMAGE_PLATFORMS" | awk -F',' '{printf "["; for(i=1;i<=NF;i++){gsub(/^ +| +$/,"",$i); printf "%s\"%s\"", (i==1?"":","), $i} printf "]"}')"
primary_platform="${IMAGE_PLATFORMS%%,*}"

if [[ "$IMAGE_KIND" == "api" && -z "$COHEAR_BASE_IMAGE" ]]; then
  COHEAR_BASE_IMAGE="ghcr.io/lhol/cohear-mail-transcriber:${MODEL_SET}-${COMPUTE_MODE}-v${IMAGE_VERSION}"
fi

cat > "$metadata_file" <<EOF
{
  "schema_version": "1",
  "image_kind": "$IMAGE_KIND",
  "model_set": "$MODEL_SET",
  "compute_mode": "$COMPUTE_MODE",
  "image_version": "$IMAGE_VERSION",
  "image_revision": "$IMAGE_REVISION",
  "image_repository": "$IMAGE_REPOSITORY",
  "platforms": $platform_json,
  "model_inclusion": "$MODEL_INCLUSION",
  "model_ids": $MODEL_IDS_JSON,
  "cohear_base_image": "$COHEAR_BASE_IMAGE",
  "license_manifest": "/licenses/manifest.json",
  "image_tag": "$image_tag"
}
EOF

echo "Wrote metadata: $metadata_file"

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
  model_entries=""
  append_model_entry() {
    local model_id="$1" model_revision="$2" model_sha="$3" model_license="$4"
    local safe_id
    safe_id="$(safe_model_id "$model_id")"
    mkdir -p "$models_dir/$safe_id"
    cat > "$models_dir/$safe_id/LICENSE.txt" <<EOF
Model identifier: $model_id
License reference: $model_license
Authoritative source revision: $model_revision
SHA-256: $model_sha
EOF
    cat > "$models_dir/$safe_id/NOTICE.txt" <<EOF
Usage constraints and redistribution terms for model '$model_id' must be validated against the authoritative upstream source.
This artifact records build-time references only.
EOF

    local entry
    entry=$(cat <<EOF
{
      "id": "$model_id",
      "revision": "$model_revision",
      "sha256": "$model_sha",
      "license": "$model_license",
      "source_url": "https://huggingface.co/$model_id",
      "license_file": "/licenses/models/$safe_id/LICENSE.txt",
      "notice_file": "/licenses/models/$safe_id/NOTICE.txt",
      "redistribution_approved": true
    }
EOF
)
    if [[ -z "$model_entries" ]]; then
      model_entries="$entry"
    else
      model_entries="$model_entries,$entry"
    fi
  }

  if [[ "$MODEL_SET" == "nano" || "$MODEL_SET" == "both" ]]; then
    append_model_entry "$MODEL_NANO_ID" "$MODEL_NANO_REVISION" "$MODEL_NANO_SHA256" "$MODEL_NANO_LICENSE"
  fi

  if [[ "$MODEL_SET" == "2b" || "$MODEL_SET" == "both" ]]; then
    append_model_entry "$MODEL_2B_ID" "$MODEL_2B_REVISION" "$MODEL_2B_SHA256" "$MODEL_2B_LICENSE"
  fi

  cat > "$models_dir/manifest.json" <<EOF
{
  "schema_version": "1",
  "models": [
$model_entries
  ]
}
EOF
fi

if [[ "$DRY_RUN" == "true" ]]; then
  echo "Dry run complete."
  exit 0
fi

if ! command -v docker >/dev/null 2>&1; then
  echo "docker command not found." >&2
  exit 1
fi

dockerfile="$repo_root/cohear/Dockerfile.base.release"
if [[ "$COMPUTE_MODE" == "cpu-gpu" ]]; then
  dockerfile="$repo_root/cohear/Dockerfile.base.cuda.release"
fi

if [[ "$IMAGE_KIND" == "api" ]]; then
  dockerfile="$repo_root/cohear/Dockerfile.api.release"
  if [[ "$COMPUTE_MODE" == "cpu-gpu" ]]; then
    dockerfile="$repo_root/cohear/Dockerfile.api.cuda.release"
  fi
fi

if [[ ! -f "$dockerfile" ]]; then
  echo "Dockerfile not found: $dockerfile" >&2
  exit 1
fi

build_context="$repo_root/cohear"
buildx_metadata_file="$dist_dir/buildx-metadata.json"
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
  --label "io.cohear.image-kind=$IMAGE_KIND"
  --label "io.cohear.platform=$primary_platform"
  --label "io.cohear.app-license=MIT"
  --label "io.cohear.third-party-license-manifest=/licenses/THIRD_PARTY_NOTICES.md"
  --label "io.cohear.model-license-state=$MODEL_LICENSE_STATE"
  --label "io.cohear.model-license-manifest=/licenses/models/manifest.json"
  --label "io.cohear.license-manifest=/licenses/manifest.json"
  --build-arg "COHEAR_REF=${COHEAR_REF:-master}"
)

if [[ "$IMAGE_KIND" == "api" ]]; then
  build_cmd+=(--build-arg "COHEAR_BASE_IMAGE=${COHEAR_BASE_IMAGE}")
  build_cmd+=(--label "io.cohear.base-image=${COHEAR_BASE_IMAGE}")
fi

if [[ "$COMPUTE_MODE" == "cpu-gpu" ]]; then
  build_cmd+=(--build-arg "CUDA_ARCHITECTURES=${CUDA_ARCHITECTURES:-75}")
  build_cmd+=(--build-arg "CUDA_DEVEL_IMAGE=${CUDA_DEVEL_IMAGE:-nvidia/cuda:13.0.2-devel-ubuntu24.04}")
  build_cmd+=(--build-arg "CUDA_RUNTIME_IMAGE=${CUDA_RUNTIME_IMAGE:-nvidia/cuda:13.0.2-runtime-ubuntu24.04}")
fi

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
