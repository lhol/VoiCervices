#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  ./scripts/run-one-stop-linux.sh [options]

Commands:
  --command <check|prepare|run|logs|stop|status>

Options:
  --runtime <docker|docker-sbx|openshell|podman>   Default: docker
  --profile <dev|test|prod>                        Default: dev
  --env-template <path>                            Default: .env.example
  --output-env <path>                              Default: .env.one-stop
  --security-env <path>                            Optional security env file
  --security-key <path>                            Optional RSA key for security env
  --work-dir <path>                                Default: data/work
  --state-file <path>                              Default: data/state.json
  --cohear-binary <path>                           Default: /opt/cohear/cohear
  --ffmpeg-binary <path>                           Default: /usr/bin/ffmpeg
  --model-set <mapped|nano|2b|both>               Default: mapped
  --mapped-model-set <nano|2b|both>               Default: nano
  --active-model <nano|2b>                         Default: nano
  --model-root <path>                              Default: data/models
  --nano-sha256 <hex>                              Optional checksum verification
  --model-2b-sha256 <hex>                          Optional checksum verification
  --skip-model-bootstrap                           Disable mapped-model downloads
  --help                                           Show help

Examples:
  ./scripts/run-one-stop-linux.sh --command prepare --runtime docker --profile dev
  ./scripts/run-one-stop-linux.sh --command run --runtime podman --profile prod
  ./scripts/run-one-stop-linux.sh --command status --runtime docker-sbx
  ./scripts/run-one-stop-linux.sh --command logs --runtime docker
  ./scripts/run-one-stop-linux.sh --command stop --runtime openshell
EOF
}

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
workspace_root="$(cd "$repo_root/.." && pwd)"
profiles_dir="$script_dir/runtime/profiles"

command_name=""
runtime="docker"
profile="dev"
env_template="$repo_root/.env.example"
output_env="$repo_root/.env.one-stop"
security_env=""
security_key=""
work_dir="$repo_root/data/work"
state_file="$repo_root/data/state.json"
cohear_binary="/opt/cohear/cohear"
ffmpeg_binary="/usr/bin/ffmpeg"
model_set="mapped"
mapped_model_set="nano"
active_model="nano"
model_root="$repo_root/data/models"
nano_sha256=""
model_2b_sha256=""
skip_model_bootstrap="false"
openshell_pid_file="$repo_root/data/work/cohear-mail-openshell.pid"
openshell_log_file="$repo_root/data/work/cohear-mail-openshell.log"
openshell_dll_path="$repo_root/publish/linux-x64/CohearBotTranscribe.dll"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --command) command_name="${2:-}"; shift 2 ;;
    --runtime) runtime="${2:-}"; shift 2 ;;
    --profile) profile="${2:-}"; shift 2 ;;
    --env-template) env_template="${2:-}"; shift 2 ;;
    --output-env) output_env="${2:-}"; shift 2 ;;
    --security-env) security_env="${2:-}"; shift 2 ;;
    --security-key) security_key="${2:-}"; shift 2 ;;
    --work-dir) work_dir="${2:-}"; shift 2 ;;
    --state-file) state_file="${2:-}"; shift 2 ;;
    --cohear-binary) cohear_binary="${2:-}"; shift 2 ;;
    --ffmpeg-binary) ffmpeg_binary="${2:-}"; shift 2 ;;
    --model-set) model_set="${2:-}"; shift 2 ;;
    --mapped-model-set) mapped_model_set="${2:-}"; shift 2 ;;
    --active-model) active_model="${2:-}"; shift 2 ;;
    --model-root) model_root="${2:-}"; shift 2 ;;
    --nano-sha256) nano_sha256="${2:-}"; shift 2 ;;
    --model-2b-sha256) model_2b_sha256="${2:-}"; shift 2 ;;
    --skip-model-bootstrap) skip_model_bootstrap="true"; shift ;;
    --help|-h) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage; exit 2 ;;
  esac
done

prompt_if_missing() {
  if [[ -z "$command_name" ]]; then
    echo "Select command:"
    echo "  1) check"
    echo "  2) prepare"
    echo "  3) run"
    echo "  4) status"
    echo "  5) logs"
    echo "  6) stop"
    read -r -p "Choice [3]: " selected
    selected="${selected:-3}"
    case "$selected" in
      1|check) command_name="check" ;;
      2|prepare) command_name="prepare" ;;
      3|run) command_name="run" ;;
      4|status) command_name="status" ;;
      5|logs) command_name="logs" ;;
      6|stop) command_name="stop" ;;
      *) echo "Invalid command selection: $selected" >&2; exit 2 ;;
    esac
  fi

  if [[ -t 0 ]]; then
    read -r -p "Runtime [${runtime}]: " entered_runtime || true
    runtime="${entered_runtime:-$runtime}"
    read -r -p "Profile [${profile}]: " entered_profile || true
    profile="${entered_profile:-$profile}"
  fi
}

validate_inputs() {
  case "$command_name" in
    check|prepare|run|logs|stop|status) ;;
    *) echo "Invalid --command: $command_name" >&2; exit 2 ;;
  esac

  case "$runtime" in
    docker|docker-sbx|openshell|podman) ;;
    *) echo "Invalid --runtime: $runtime" >&2; exit 2 ;;
  esac

  case "$profile" in
    dev|test|prod) ;;
    *) echo "Invalid --profile: $profile" >&2; exit 2 ;;
  esac

  case "$model_set" in
    mapped|nano|2b|both) ;;
    *) echo "Invalid --model-set: $model_set" >&2; exit 2 ;;
  esac

  case "$mapped_model_set" in
    nano|2b|both) ;;
    *) echo "Invalid --mapped-model-set: $mapped_model_set" >&2; exit 2 ;;
  esac

  case "$active_model" in
    nano|2b) ;;
    *) echo "Invalid --active-model: $active_model" >&2; exit 2 ;;
  esac

  if [[ ! -f "$env_template" ]]; then
    echo "ENV template not found: $env_template" >&2
    exit 2
  fi
}

profile_file() {
  echo "$profiles_dir/$profile.env"
}

env_get() {
  local file="$1"
  local key="$2"
  local line
  line="$(grep -E "^${key}=" "$file" | tail -n 1 || true)"
  if [[ -z "$line" ]]; then
    echo ""
  else
    local value="${line#*=}"
    value="${value%$'\r'}"
    echo "$value"
  fi
}

env_upsert() {
  local file="$1"
  local key="$2"
  local value="$3"
  local tmp
  tmp="$(mktemp)"
  awk -v key="$key" -v value="$value" '
    BEGIN { done = 0 }
    index($0, key "=") == 1 { print key "=" value; done = 1; next }
    { print }
    END { if (!done) print key "=" value }
  ' "$file" > "$tmp"
  mv "$tmp" "$file"
}

resolve_model_path() {
  local model_name="$1"
  if [[ "$model_name" == "nano" ]]; then
    echo "$model_root/cohere-transcribe-2.0-nano"
  else
    echo "$model_root/cohere-transcribe-2.0"
  fi
}

model_is_complete() {
  local dir="$1"
  [[ -f "$dir/config.json" ]] && [[ -f "$dir/model.safetensors" || -f "$dir/model.safetensors.index.json" ]]
}

sha256_file() {
  local target_file="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$target_file" | awk '{print tolower($1)}'
  else
    shasum -a 256 "$target_file" | awk '{print tolower($1)}'
  fi
}

verify_model_checksum() {
  local model_dir="$1"
  local expected="$2"
  local display_name="$3"
  local model_file="$model_dir/model.safetensors"
  if [[ -z "$expected" ]]; then
    return 0
  fi
  if [[ ! -f "$model_file" ]]; then
    echo "Cannot verify checksum for $display_name: missing $model_file" >&2
    exit 1
  fi
  local actual
  actual="$(sha256_file "$model_file")"
  if [[ "${actual,,}" != "${expected,,}" ]]; then
    echo "Checksum mismatch for $display_name model." >&2
    echo "Expected: $expected" >&2
    echo "Actual:   $actual" >&2
    exit 1
  fi
}

prepare_env() {
  local profile_path
  profile_path="$(profile_file)"
  if [[ ! -f "$profile_path" ]]; then
    echo "Profile file not found: $profile_path" >&2
    exit 1
  fi

  mkdir -p "$(dirname "$output_env")"
  cp "$env_template" "$output_env"

  while IFS= read -r line; do
    line="${line%"${line##*[![:space:]]}"}"
    if [[ -z "$line" || "${line:0:1}" == "#" ]]; then
      continue
    fi
    if [[ "$line" != *=* ]]; then
      continue
    fi
    local key="${line%%=*}"
    local value="${line#*=}"
    env_upsert "$output_env" "$key" "$value"
  done < "$profile_path"

  env_upsert "$output_env" "WORK_DIR_LINUX" "$work_dir"
  env_upsert "$output_env" "STATE_FILE_LINUX" "$state_file"
  env_upsert "$output_env" "COHEAR_BINARY_LINUX" "$cohear_binary"
  env_upsert "$output_env" "FFMPEG_BINARY_LINUX" "$ffmpeg_binary"

  local active_model_path
  active_model_path="$(resolve_model_path "$active_model")"
  if [[ "$model_set" == "mapped" ]]; then
    env_upsert "$output_env" "COHEAR_MODEL_PATH_LINUX" "$active_model_path"
  fi

  validate_env "$output_env"
}

validate_env() {
  local file="$1"
  local required_keys=(
    COHEAR_BINARY_LINUX
    COHEAR_MODEL_PATH_LINUX
    FFMPEG_BINARY_LINUX
    WORK_DIR_LINUX
    STATE_FILE_LINUX
  )

  for key in "${required_keys[@]}"; do
    local value
    value="$(env_get "$file" "$key")"
    if [[ -z "$value" ]]; then
      echo "Missing required ENV key in $file: $key" >&2
      exit 1
    fi
  done

  local channel_flags=(WHATSAPP_ENABLED THREEMA_ENABLED DISCORD_ENABLED)
  local enabled_count=0
  for key in "${channel_flags[@]}"; do
    local value
    value="$(env_get "$file" "$key")"
    if is_true "$value"; then
      enabled_count=$((enabled_count + 1))
    fi
  done
  if [[ "$enabled_count" -eq 0 ]]; then
    echo "At least one channel must be enabled (WHATSAPP_ENABLED, THREEMA_ENABLED, DISCORD_ENABLED)." >&2
    exit 1
  fi
}

ensure_mapped_models() {
  if [[ "$skip_model_bootstrap" == "true" || "$model_set" != "mapped" ]]; then
    return 0
  fi

  local download_script="$workspace_root/VoiceContainer/cohear-visual-studio/scripts/download-model.sh"
  if [[ ! -x "$download_script" ]]; then
    echo "Model download helper is missing or not executable: $download_script" >&2
    exit 1
  fi

  mkdir -p "$model_root"

  if [[ "$mapped_model_set" == "nano" || "$mapped_model_set" == "both" ]]; then
    local nano_dir
    nano_dir="$(resolve_model_path "nano")"
    if ! model_is_complete "$nano_dir"; then
      "$download_script" "nano" "$nano_dir"
    fi
    verify_model_checksum "$nano_dir" "$nano_sha256" "nano"
  fi

  if [[ "$mapped_model_set" == "2b" || "$mapped_model_set" == "both" ]]; then
    local model_2b_dir
    model_2b_dir="$(resolve_model_path "2b")"
    if ! model_is_complete "$model_2b_dir"; then
      "$download_script" "2b" "$model_2b_dir"
    fi
    verify_model_checksum "$model_2b_dir" "$model_2b_sha256" "2b"
  fi
}

is_true() {
  local value="${1:-}"
  local lowered="${value,,}"
  [[ "$lowered" == "1" || "$lowered" == "true" || "$lowered" == "yes" || "$lowered" == "y" || "$lowered" == "on" ]]
}

sbx_context_from_env() {
  local context
  context="${DOCKER_SBX_CONTEXT:-}"
  if [[ -z "$context" && -f "$output_env" ]]; then
    context="$(env_get "$output_env" "DOCKER_SBX_CONTEXT")"
  fi
  echo "$context"
}

sbx_host_from_env() {
  local host
  host="${DOCKER_SBX_HOST:-}"
  if [[ -z "$host" && -f "$output_env" ]]; then
    host="$(env_get "$output_env" "DOCKER_SBX_HOST")"
  fi
  echo "$host"
}

compose_with_runtime() {
  local sbx_context=""
  local sbx_host=""

  if [[ "$runtime" == "podman" ]]; then
    if podman compose version >/dev/null 2>&1; then
      podman compose "$@"
      return
    fi
    if command -v podman-compose >/dev/null 2>&1; then
      podman-compose "$@"
      return
    fi
    echo "Podman compose is not available (need 'podman compose' or 'podman-compose')." >&2
    exit 1
  fi

  if [[ "$runtime" == "docker-sbx" ]]; then
    sbx_context="$(sbx_context_from_env)"
    sbx_host="$(sbx_host_from_env)"
    if [[ -n "$sbx_context" ]]; then
      docker --context "$sbx_context" compose "$@"
      return
    fi
    if [[ -n "$sbx_host" ]]; then
      DOCKER_HOST="$sbx_host" docker compose "$@"
      return
    fi
    echo "docker-sbx requires DOCKER_SBX_CONTEXT or DOCKER_SBX_HOST (ENV/profile/shell)." >&2
    exit 1
  fi

  docker compose "$@"
}

compose_files_from_env() {
  local file="$1"
  local files=("-f" "compose.yaml")
  local use_cuda
  use_cuda="$(env_get "$file" "COHEAR_CUDA")"
  if is_true "$use_cuda"; then
    files+=("-f" "compose.gpu.yaml")
  fi
  printf '%s\n' "${files[@]}"
}

compose_files_for_status() {
  if [[ -f "$output_env" ]]; then
    compose_files_from_env "$output_env"
    return
  fi
  printf '%s\n' "-f" "compose.yaml"
}

run_compose() {
  local file="$1"
  local security_file="$2"
  local security_key_file="$3"
  local cohear_host_binary
  local cohear_host_models
  local cohear_host_ffmpeg
  local compose_files

  cohear_host_binary="$(env_get "$file" "COHEAR_BINARY_LINUX")"
  cohear_host_models="$(env_get "$file" "COHEAR_MODEL_PATH_LINUX")"
  cohear_host_ffmpeg="$(env_get "$file" "FFMPEG_BINARY_LINUX")"
  mapfile -t compose_files < <(compose_files_from_env "$file")

  if [[ -z "$security_file" ]]; then
    security_file="/dev/null"
  fi
  if [[ -z "$security_key_file" ]]; then
    security_key_file="/dev/null"
  fi

  (
    cd "$repo_root"
    COHEAR_HOST_MAIN_ENV="$file" \
    COHEAR_HOST_SECURITY_ENV="$security_file" \
    COHEAR_HOST_SECURITY_KEY="$security_key_file" \
    COHEAR_HOST_BINARY="$cohear_host_binary" \
    COHEAR_HOST_MODELS="$cohear_host_models" \
    COHEAR_HOST_FFMPEG="$cohear_host_ffmpeg" \
    compose_with_runtime "${compose_files[@]}" up -d --build
  )
}

run_logs() {
  local file="$1"
  if [[ "$runtime" == "openshell" ]]; then
    mkdir -p "$(dirname "$openshell_log_file")"
    touch "$openshell_log_file"
    tail -f "$openshell_log_file"
    return
  fi

  mapfile -t compose_files < <(compose_files_from_env "$file")
  (
    cd "$repo_root"
    compose_with_runtime "${compose_files[@]}" logs -f cohear-mail
  )
}

show_status() {
  local file="$1"
  if [[ "$runtime" == "openshell" ]]; then
    echo "runtime=openshell"
    echo "pid_file=$openshell_pid_file"
    echo "log_file=$openshell_log_file"
    if [[ -f "$openshell_pid_file" ]]; then
      local pid
      pid="$(cat "$openshell_pid_file" 2>/dev/null || true)"
      if [[ -n "$pid" ]] && kill -0 "$pid" >/dev/null 2>&1; then
        echo "status=running"
        echo "pid=$pid"
      else
        echo "status=stopped"
        echo "stale_pid_file=true"
      fi
    else
      echo "status=stopped"
    fi
    return
  fi

  local compose_files
  mapfile -t compose_files < <(compose_files_for_status)
  (
    cd "$repo_root"
    compose_with_runtime "${compose_files[@]}" ps
  )
}

stop_runtime() {
  local file="$1"
  if [[ "$runtime" == "openshell" ]]; then
    if [[ ! -f "$openshell_pid_file" ]]; then
      echo "No openshell PID file found: $openshell_pid_file"
      return 0
    fi
    local pid
    pid="$(cat "$openshell_pid_file")"
    if [[ -n "$pid" ]] && kill -0 "$pid" >/dev/null 2>&1; then
      kill "$pid"
      sleep 1
      if kill -0 "$pid" >/dev/null 2>&1; then
        kill -9 "$pid"
      fi
    fi
    rm -f "$openshell_pid_file"
    return 0
  fi

  mapfile -t compose_files < <(compose_files_from_env "$file")
  (
    cd "$repo_root"
    compose_with_runtime "${compose_files[@]}" down
  )
}

check_runtime() {
  local sbx_context=""
  local sbx_host=""

  if [[ "$runtime" == "docker" || "$runtime" == "docker-sbx" ]]; then
    command -v docker >/dev/null 2>&1 || { echo "docker is required for runtime '$runtime'." >&2; exit 1; }
    if [[ "$runtime" == "docker-sbx" ]]; then
      sbx_context="$(sbx_context_from_env)"
      sbx_host="$(sbx_host_from_env)"
      if [[ -n "$sbx_context" ]]; then
        docker --context "$sbx_context" info >/dev/null 2>&1 || {
          echo "docker-sbx context is not reachable: $sbx_context" >&2
          exit 1
        }
        docker --context "$sbx_context" compose version >/dev/null 2>&1 || {
          echo "docker compose is unavailable in context: $sbx_context" >&2
          exit 1
        }
      elif [[ -n "$sbx_host" ]]; then
        DOCKER_HOST="$sbx_host" docker info >/dev/null 2>&1 || {
          echo "docker-sbx host is not reachable: $sbx_host" >&2
          exit 1
        }
        DOCKER_HOST="$sbx_host" docker compose version >/dev/null 2>&1 || {
          echo "docker compose is unavailable for docker-sbx host." >&2
          exit 1
        }
      else
        echo "docker-sbx requires DOCKER_SBX_CONTEXT or DOCKER_SBX_HOST (ENV/profile/shell)." >&2
        exit 1
      fi
    else
      docker info >/dev/null 2>&1 || {
        echo "docker daemon is not reachable." >&2
        exit 1
      }
      docker compose version >/dev/null 2>&1 || { echo "docker compose is unavailable." >&2; exit 1; }
    fi
  elif [[ "$runtime" == "podman" ]]; then
    command -v podman >/dev/null 2>&1 || { echo "podman is required for runtime 'podman'." >&2; exit 1; }
    podman info >/dev/null 2>&1 || { echo "podman service is not reachable." >&2; exit 1; }
    if ! podman compose version >/dev/null 2>&1 && ! command -v podman-compose >/dev/null 2>&1; then
      echo "No compose frontend for podman found ('podman compose' or 'podman-compose')." >&2
      exit 1
    fi
  else
    command -v dotnet >/dev/null 2>&1 || { echo "dotnet is required for runtime 'openshell'." >&2; exit 1; }
    if [[ ! -f "$openshell_dll_path" ]]; then
      echo "Missing published app for openshell runtime: $openshell_dll_path" >&2
      echo "Run scripts/publish-linux-x64.sh first." >&2
      exit 1
    fi
  fi

  if [[ ! -f "$output_env" ]]; then
    return 0
  fi

  local env_work_dir
  env_work_dir="$(env_get "$output_env" "WORK_DIR_LINUX")"
  if [[ -n "$env_work_dir" ]]; then
    mkdir -p "$env_work_dir"
    [[ -w "$env_work_dir" ]] || { echo "Work directory is not writable: $env_work_dir" >&2; exit 1; }
  fi
}

check_runtime_assets_for_run() {
  if [[ ! -f "$output_env" ]]; then
    echo "Missing generated ENV file. Run --command prepare first." >&2
    exit 1
  fi

  local env_cohear_binary
  local env_ffmpeg_binary
  env_cohear_binary="$(env_get "$output_env" "COHEAR_BINARY_LINUX")"
  env_ffmpeg_binary="$(env_get "$output_env" "FFMPEG_BINARY_LINUX")"
  if [[ -n "$env_cohear_binary" && ! -f "$env_cohear_binary" ]]; then
    echo "Configured COHEAR_BINARY_LINUX does not exist: $env_cohear_binary" >&2
    exit 1
  fi
  if [[ -n "$env_ffmpeg_binary" && ! -f "$env_ffmpeg_binary" ]]; then
    echo "Configured FFMPEG_BINARY_LINUX does not exist: $env_ffmpeg_binary" >&2
    exit 1
  fi
}

run_openshell() {
  if [[ -f "$openshell_pid_file" ]]; then
    local existing_pid
    existing_pid="$(cat "$openshell_pid_file" 2>/dev/null || true)"
    if [[ -n "$existing_pid" ]] && kill -0 "$existing_pid" >/dev/null 2>&1; then
      echo "openshell runtime is already running (PID $existing_pid)." >&2
      exit 1
    fi
  fi

  mkdir -p "$(dirname "$openshell_log_file")"
  set -a
  source "$output_env"
  if [[ -n "$security_env" && -f "$security_env" ]]; then
    source "$security_env"
  fi
  set +a

  nohup dotnet "$openshell_dll_path" --mode daemon >> "$openshell_log_file" 2>&1 &
  echo "$!" > "$openshell_pid_file"
}

prepare_all() {
  mkdir -p "$work_dir" "$(dirname "$state_file")"
  prepare_env
  ensure_mapped_models
}

main() {
  prompt_if_missing
  validate_inputs

  case "$command_name" in
    check)
      check_runtime
      echo "Runtime checks passed for '$runtime'."
      ;;
    prepare)
      prepare_all
      echo "Prepared one-stop runtime assets."
      echo "ENV: $output_env"
      ;;
    run)
      prepare_all
      check_runtime
      check_runtime_assets_for_run
      if [[ "$runtime" == "openshell" ]]; then
        run_openshell
      else
        run_compose "$output_env" "$security_env" "$security_key"
      fi
      echo "Runtime started: $runtime"
      ;;
    logs)
      if [[ ! -f "$output_env" ]]; then
        echo "Missing generated ENV file. Run --command prepare first." >&2
        exit 1
      fi
      check_runtime
      run_logs "$output_env"
      ;;
    status)
      check_runtime
      show_status "$output_env"
      ;;
    stop)
      if [[ ! -f "$output_env" ]]; then
        echo "Missing generated ENV file. Run --command prepare first." >&2
        exit 1
      fi
      check_runtime
      stop_runtime "$output_env"
      echo "Runtime stopped: $runtime"
      ;;
  esac
}

main

