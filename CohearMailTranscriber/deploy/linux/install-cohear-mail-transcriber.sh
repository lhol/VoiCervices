#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
read_input() {
  local prompt="$1" default="$2" result
  read -r -p "$prompt [$default]: " result || true
  printf '%s' "${result:-$default}"
}
read_secret() {
  local prompt="$1" result
  read -r -s -p "$prompt: " result
  echo
  printf '%s' "$result"
}

if [[ $EUID -ne 0 ]]; then
  echo "Hinweis: Für systemd, Docker oder apt wird sudo benötigt."
fi

for cmd in openssl; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Fehlende Abhängigkeit: $cmd"
  fi
done

DOTNET_BIN="$(command -v dotnet 2>/dev/null || true)"
if [[ -n "$DOTNET_BIN" ]] && ! "$DOTNET_BIN" --list-runtimes 2>/dev/null | grep -q '^Microsoft\.NETCore\.App 8\.'; then
  DOTNET_BIN=""
fi

if command -v apt-get >/dev/null 2>&1; then
  sudo apt-get update
  sudo apt-get install -y ca-certificates curl git cmake ninja-build build-essential openssl python3 python3-pip
  if ! command -v ffmpeg >/dev/null 2>&1; then
    sudo apt-get install -y ffmpeg || true
  fi
  if [[ -z "$DOTNET_BIN" ]]; then
    curl -fsSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh
    bash /tmp/dotnet-install.sh --channel 8.0 --runtime dotnet --install-dir "$HOME/.dotnet"
    rm -f /tmp/dotnet-install.sh
    export DOTNET_ROOT="$HOME/.dotnet"
    export PATH="$DOTNET_ROOT:$PATH"
    DOTNET_BIN="$HOME/.dotnet/dotnet"
  fi
fi

if [[ -z "$DOTNET_BIN" || ! -x "$DOTNET_BIN" ]]; then
  echo "Die .NET 8 Runtime konnte nicht gefunden oder installiert werden." >&2
  exit 1
fi
if ! "$DOTNET_BIN" --list-runtimes | grep -q '^Microsoft\.NETCore\.App 8\.'; then
  echo "Die installierte dotnet-Installation enthält keine Microsoft.NETCore.App 8.x Runtime." >&2
  exit 1
fi

SETTINGS_DIR="$(read_input "Installationspfad für ENV und Key" "$HOME/.config/CohearMailTransfer")"
mkdir -p "$SETTINGS_DIR"
chmod 700 "$SETTINGS_DIR"
PRIVATE_KEY="$SETTINGS_DIR/private-key.pem"
PUBLIC_KEY="$SETTINGS_DIR/private-key-public.pem"
MAIN_ENV="$SETTINGS_DIR/CohearMailTranscriber.env"
SECURITY_ENV="$SETTINGS_DIR/CohearMailTransfer.security.env"

echo "Installationsart:"
echo "  1) Docker"
echo "  2) Systemd-Dienst"
echo "  3) Cron-Batchjob"
MODE="$(read_input "Auswahl (1-3)" "2")"

IMAP_HOST="$(read_input "IMAP Host" "imap.example.org")"
IMAP_PORT="$(read_input "IMAP Port" "993")"
SMTP_HOST="$(read_input "SMTP Host" "$IMAP_HOST")"
SMTP_PORT="$(read_input "SMTP Port" "465")"
if [[ "$SMTP_PORT" == "587" ]]; then
  SMTP_SECURITY_DEFAULT="StartTls"
else
  SMTP_SECURITY_DEFAULT="SslOnConnect"
fi
SMTP_SECURITY="$(read_input "SMTP TLS-Modus (SslOnConnect, StartTls, StartTlsWhenAvailable, Auto, None)" "$SMTP_SECURITY_DEFAULT")"
case "$SMTP_SECURITY" in
  SslOnConnect|StartTls|StartTlsWhenAvailable|Auto|None|STARTTLS) ;;
  *) echo "Ungültiger SMTP TLS-Modus: $SMTP_SECURITY" >&2; exit 1 ;;
esac
[[ "$SMTP_SECURITY" == "STARTTLS" ]] && SMTP_SECURITY="StartTls"
MAIL_USERNAME="$(read_input "Mail Benutzername" "")"
MAIL_PASSWORD="$(read_secret "Mail Passwort")"
MAIL_FROM="$(read_input "MAIL_FROM" "$MAIL_USERNAME")"
ALLOWED_SENDER_LIST="$(read_input "Zulässige FROM-Absender (komma-/semikolon-getrennt, leer = alle)" "")"
KEYWORD="$(read_input "Erforderliches Keyword am Betreffanfang (leer = keines)" "")"
RETURN_TO="$(read_input "Rückantwort (From, ReplyTo, Address)" "ReplyTo")"
case "$RETURN_TO" in From|ReplyTo|Address|Static) ;; *) echo "Ungültiger RETURN_TO-Wert: $RETURN_TO" >&2; exit 1 ;; esac
RETURN_TO_ADDRESS=""
if [[ "$RETURN_TO" == "Address" || "$RETURN_TO" == "Static" ]]; then
  RETURN_TO_ADDRESS="$(read_input "Statische Rückantwortadresse" "")"
fi
MODEL_NAME="$(read_input "Cohear Modell (nano oder 2b)" "nano")"
case "$MODEL_NAME" in nano) COHEAR_MODEL_PATH="$SETTINGS_DIR/run/models/cohere-transcribe-2.0-nano" ;; 2b) COHEAR_MODEL_PATH="$SETTINGS_DIR/run/models/cohere-transcribe-2.0" ;; *) echo "Ungültiges Modell: $MODEL_NAME" >&2; exit 2 ;; esac
MODEL_FOLDER="${MODEL_NAME/nano/cohere-transcribe-2.0-nano}"
[[ "$MODEL_NAME" == "2b" ]] && MODEL_FOLDER="cohere-transcribe-2.0"

model_is_complete() {
  local dir="$1"
  [[ -f "$dir/config.json" ]] && [[ -f "$dir/model.safetensors" || -f "$dir/model.safetensors.index.json" ]]
}

find_existing_model() {
  local name="$1" candidate
  case "$name" in
    nano)
      candidates=(
        "$SETTINGS_DIR/models/cohere-transcribe-2.0-nano"
        "$HOME/.cache/huggingface/hub/models--CohereLabs--cohere-transcribe-2.0-nano"
        "${HF_HUB_CACHE:-}/models--CohereLabs--cohere-transcribe-2.0-nano"
        "/opt/cohear/models/cohere-transcribe-2.0-nano"
        "/var/lib/cohear/models/cohere-transcribe-2.0-nano"
        "/mnt/b/dev/Cohere-models/nano"
      )
      ;;
    2b)
      candidates=(
        "$SETTINGS_DIR/models/cohere-transcribe-2.0"
        "$HOME/.cache/huggingface/hub/models--CohereLabs--cohere-transcribe-2.0"
        "${HF_HUB_CACHE:-}/models--CohereLabs--cohere-transcribe-2.0"
        "/opt/cohear/models/cohere-transcribe-2.0"
        "/var/lib/cohear/models/cohere-transcribe-2.0"
        "/mnt/b/dev/Cohere-models/2b"
      )
      ;;
  esac
  for candidate in "${candidates[@]}"; do
    [[ -z "$candidate" || "$candidate" == "/models--" ]] && continue
    if model_is_complete "$candidate"; then
      printf '%s' "$candidate"
      return 0
    fi
    if [[ -d "$candidate/snapshots" ]]; then
      if [[ -f "$candidate/refs/main" ]]; then
        revision="$(cat "$candidate/refs/main")"
        if model_is_complete "$candidate/snapshots/$revision"; then
          printf '%s' "$candidate/snapshots/$revision"
          return 0
        fi
      fi
      for snapshot in "$candidate"/snapshots/*; do
        [[ -d "$snapshot" ]] && model_is_complete "$snapshot" && { printf '%s' "$snapshot"; return 0; }
      done
    fi
  done
  return 1
}

MODEL_SOURCE=""
if MODEL_SOURCE="$(find_existing_model "$MODEL_NAME")"; then
  echo "Vorhandene Modelldaten gefunden: $MODEL_SOURCE"
  MODEL_ACTION="$(read_input "Vorhandene Daten verlinken oder kopieren? (link/copy)" "link")"
  mkdir -p "$(dirname "$COHEAR_MODEL_PATH")"
  if [[ "$MODEL_ACTION" == "copy" ]]; then
    mkdir -p "$COHEAR_MODEL_PATH"
    cp -a "$MODEL_SOURCE"/. "$COHEAR_MODEL_PATH"/
  else
    ln -sfn "$MODEL_SOURCE" "$COHEAR_MODEL_PATH"
  fi
else
  CENTRAL_MODELS="$(read_input "Keine Modelldaten gefunden. Zentral speichern und verlinken? (yes/no)" "yes")"
  if [[ "$CENTRAL_MODELS" == "yes" || "$CENTRAL_MODELS" == "y" ]]; then
    CENTRAL_MODEL_ROOT="$(read_input "Zentraler Modellordner" "$SETTINGS_DIR/models")"
    mkdir -p "$CENTRAL_MODEL_ROOT"
    COHEAR_MODEL_SOURCE="$CENTRAL_MODEL_ROOT/$MODEL_FOLDER"
    mkdir -p "$(dirname "$COHEAR_MODEL_PATH")"
    ln -sfn "$COHEAR_MODEL_SOURCE" "$COHEAR_MODEL_PATH"
    COHEAR_MODEL_PATH="$COHEAR_MODEL_SOURCE"
  fi
fi
ARCH="$(uname -m)"
case "$ARCH" in x86_64|amd64) ARCH=x64 ;; aarch64|arm64) ARCH=arm64 ;; esac
COHEAR_BINARY="$SETTINGS_DIR/run/cohear/$ARCH-cpu/cohear"
FFMPEG_BINARY="$SETTINGS_DIR/run/ffmpeg/ffmpeg"
WORK_DIR="$(read_input "Arbeitsverzeichnis" "$SETTINGS_DIR/work")"
STATE_FILE="$(read_input "State-Datei" "$SETTINGS_DIR/state.json")"
POLL_MINUTES="$(read_input "Abfrageintervall in Minuten" "23")"
ORIGINAL_ACTION="$(read_input "Nach Versand Originalmail: read oder delete" "read")"
SCHEDULE_DAYS="$(read_input "Tage (Mon-Fri,Sat; Batch-Hilfe: 1-5=Werktage, 6=Samstag)" "Mon-Fri,Sat")"
WEEKDAY_START="$(read_input "Werktagsfenster von" "05:00")"
WEEKDAY_END="$(read_input "Werktagsfenster bis" "22:00")"
SATURDAY_START="$(read_input "Samstagsfenster von" "05:00")"
SATURDAY_END="$(read_input "Samstagsfenster bis" "17:00")"

if [[ ! -f "$PRIVATE_KEY" ]]; then
  openssl genpkey -algorithm RSA -out "$PRIVATE_KEY" -pkeyopt rsa_keygen_bits:4096 >/dev/null 2>&1
fi
openssl rsa -in "$PRIVATE_KEY" -pubout -out "$PUBLIC_KEY" >/dev/null 2>&1
chmod 600 "$PRIVATE_KEY" "$SECURITY_ENV" 2>/dev/null || true
chmod 644 "$PUBLIC_KEY"

encrypt_secret() {
  local value="$1"
  printf '%s' "$value" | openssl pkeyutl -encrypt -pubin -inkey "$PUBLIC_KEY" -pkeyopt rsa_padding_mode:oaep -pkeyopt rsa_oaep_md:sha256 | openssl base64 -A
}

cat > "$SECURITY_ENV" <<EOF
MAIL_USERNAME=$MAIL_USERNAME
MAIL_PASSWORD=RSA4096:$(encrypt_secret "$MAIL_PASSWORD")
EOF
chmod 600 "$SECURITY_ENV"

cat > "$MAIN_ENV" <<EOF
BASEDIR=$SETTINGS_DIR
REPO_BASEDIR=$ROOT
COHEAR_SECURITY_PRIVATE_KEY_PATH=$PRIVATE_KEY
COHEAR_SECURITY_ENV_FILE=$SECURITY_ENV
IMAP_HOST=$IMAP_HOST
IMAP_PORT=$IMAP_PORT
IMAP_SECURITY=SslOnConnect
IMAP_FOLDER=INBOX
SMTP_HOST=$SMTP_HOST
SMTP_PORT=$SMTP_PORT
SMTP_SECURITY=$SMTP_SECURITY
MAIL_FROM=$MAIL_FROM
MAIL_FROM_NAME=Audio-Transkription
ALLOWED_SENDER_LIST=$ALLOWED_SENDER_LIST
KEYWORD=$KEYWORD
RETURN_TO=$RETURN_TO
RETURN_TO_ADDRESS=$RETURN_TO_ADDRESS
COHEAR_BINARY_LINUX=$COHEAR_BINARY
COHEAR_MODEL_PATH_LINUX=$COHEAR_MODEL_PATH
FFMPEG_BINARY_LINUX=$FFMPEG_BINARY
WORK_DIR_LINUX=$WORK_DIR
STATE_FILE_LINUX=$STATE_FILE
POLL_MINUTES=$POLL_MINUTES
ORIGINAL_MAIL_ACTION=$ORIGINAL_ACTION
SCHEDULE_DAYS=$SCHEDULE_DAYS
SCHEDULE_WEEKDAY_START=$WEEKDAY_START
SCHEDULE_WEEKDAY_END=$WEEKDAY_END
SCHEDULE_SATURDAY_START=$SATURDAY_START
SCHEDULE_SATURDAY_END=$SATURDAY_END
ONLY_UNREAD=true
EOF
chmod 600 "$MAIN_ENV"

"$ROOT/scripts/setup-ffmpeg-linux.sh" "$SETTINGS_DIR/run/ffmpeg"
"$(dirname "$ROOT")/VoiceContainer/cohear-visual-studio/scripts/build-and-stage.sh" "cpu" "$ARCH" "$SETTINGS_DIR/run/cohear/$ARCH-cpu"
if [[ -z "$MODEL_SOURCE" ]]; then
  "$(dirname "$ROOT")/VoiceContainer/cohear-visual-studio/scripts/download-model.sh" "$MODEL_NAME" "$COHEAR_MODEL_PATH"
else
  echo "Lokaler Modellordner verwendet vorhandene Daten: $COHEAR_MODEL_PATH"
fi
cp "$ROOT/scripts/setup-ffmpeg-linux.sh" "$SETTINGS_DIR/setup-ffmpeg-linux.sh"
chmod 0755 "$SETTINGS_DIR/setup-ffmpeg-linux.sh"
cat > "$SETTINGS_DIR/update-dependencies.sh" <<EOF
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="\$(cd "\$(dirname "\${BASH_SOURCE[0]}")" && pwd)"
MAIN_ENV="\$SCRIPT_DIR/CohearMailTranscriber.env"
if [[ -f "\$MAIN_ENV" ]]; then
  set -a
  source "\$MAIN_ENV"
  set +a
fi
BASE_DIR="\${BASEDIR:-\$SCRIPT_DIR}"
component="\${1:-all}"
repo_base="\${REPO_BASEDIR:-}"
case "\$component" in all|cohear|ffmpeg|nvvm|dotnet|model) ;; *) echo "Usage: \$0 all|cohear|ffmpeg|nvvm|dotnet|model" >&2; exit 2 ;; esac
if [[ "\$component" == "all" || "\$component" == "ffmpeg" ]]; then
  "\$SCRIPT_DIR/setup-ffmpeg-linux.sh" "\$SCRIPT_DIR/run/ffmpeg"
fi
if [[ "\$component" == "all" || "\$component" == "dotnet" ]]; then
  curl -fsSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh
  bash /tmp/dotnet-install.sh --channel 8.0 --runtime dotnet --install-dir "\$HOME/.dotnet"
  rm -f /tmp/dotnet-install.sh
fi
if [[ "\$component" == "all" || "\$component" == "cohear" || "\$component" == "model" || "\$component" == "nvvm" ]]; then
  if [[ -n "\$repo_base" && -x "\$repo_base/scripts/update-dependencies.sh" ]]; then
    "\$repo_base/scripts/update-dependencies.sh" "\$component" "\${2:-nano}" "\${3:-cpu}" "\$SCRIPT_DIR"
  else
    echo "Komponente '\$component' benötigt die Build-Sourcen (REPO_BASEDIR)." >&2
    exit 3
  fi
fi
EOF
chmod 0755 "$SETTINGS_DIR/update-dependencies.sh"
cp "$ROOT/scripts/rotate-secrets.sh" "$SETTINGS_DIR/rotate-secrets-core.sh"
chmod 0755 "$SETTINGS_DIR/rotate-secrets-core.sh"
cat > "$SETTINGS_DIR/rotate-secrets.sh" <<EOF
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="\$(cd "\$(dirname "\${BASH_SOURCE[0]}")" && pwd)"
MAIN_ENV="\$SCRIPT_DIR/CohearMailTranscriber.env"
set -a
source "\$MAIN_ENV"
set +a
BASE_DIR="\${BASEDIR:-\$SCRIPT_DIR}"
resolve_path() {
  local p="\$1"
  if [[ -z "\$p" ]]; then return 0; fi
  if [[ "\$p" = /* ]]; then printf '%s' "\$p"; else printf '%s' "\$BASE_DIR/\$p"; fi
}
SECURITY_ENV_LOCAL_RAW="\${COHEAR_SECURITY_ENV_FILE:-\$SCRIPT_DIR/CohearMailTransfer.security.env}"
PRIVATE_KEY_LOCAL_RAW="\${COHEAR_SECURITY_PRIVATE_KEY_PATH:-\$SCRIPT_DIR/private-key.pem}"
SECURITY_ENV_LOCAL="\$(resolve_path "\$SECURITY_ENV_LOCAL_RAW")"
PRIVATE_KEY_LOCAL="\$(resolve_path "\$PRIVATE_KEY_LOCAL_RAW")"
PUBLIC_KEY_LOCAL="\$SCRIPT_DIR/private-key-public.pem"
exec "\$SCRIPT_DIR/rotate-secrets-core.sh" "\$SCRIPT_DIR" "\$SECURITY_ENV_LOCAL" "\$PRIVATE_KEY_LOCAL" "\$PUBLIC_KEY_LOCAL"
EOF
chmod 0755 "$SETTINGS_DIR/rotate-secrets.sh"
cat > "$SETTINGS_DIR/PreparePortable.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

INSTALL_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
echo "Portable-Ordner erkannt: $INSTALL_DIR"

MAIN_ENV="$INSTALL_DIR/CohearMailTranscriber.env"
SECURITY_ENV="$INSTALL_DIR/CohearMailTransfer.security.env"
PRIVATE_KEY="$INSTALL_DIR/private-key.pem"
PUBLIC_KEY="$INSTALL_DIR/private-key-public.pem"
ROTATE_CORE="$INSTALL_DIR/rotate-secrets-core.sh"

get_env() {
  local file="$1" key="$2"
  [[ -f "$file" ]] || return 1
  grep -E "^${key}=" "$file" | tail -n 1 | cut -d'=' -f2-
}

upsert_env() {
  local file="$1" key="$2" value="$3"
  touch "$file"
  if grep -qE "^${key}=" "$file"; then
    sed -i "s|^${key}=.*|${key}=${value}|" "$file"
  else
    printf '%s=%s\n' "$key" "$value" >> "$file"
  fi
}

[[ -f "$MAIN_ENV" ]] || { echo "Fehlt: $MAIN_ENV" >&2; exit 1; }
[[ -x "$ROTATE_CORE" ]] || { echo "Fehlt: $ROTATE_CORE" >&2; exit 1; }

ARCH="$(uname -m)"
case "$ARCH" in x86_64|amd64) ARCH=x64 ;; aarch64|arm64) ARCH=arm64 ;; esac

COHEAR_BINARY_LOCAL="$INSTALL_DIR/run/cohear/$ARCH-cpu/cohear"
MODEL_CURRENT="$(get_env "$MAIN_ENV" "COHEAR_MODEL_PATH_LINUX" || true)"
MODEL_FOLDER="cohere-transcribe-2.0"
if [[ "$MODEL_CURRENT" == *"cohere-transcribe-2.0-nano"* ]]; then MODEL_FOLDER="cohere-transcribe-2.0-nano"; fi
MODEL_LOCAL="$INSTALL_DIR/run/models/$MODEL_FOLDER"
FFMPEG_LOCAL="$INSTALL_DIR/run/ffmpeg/ffmpeg"
WORK_LOCAL="$INSTALL_DIR/work"
STATE_LOCAL="$INSTALL_DIR/state.json"

upsert_env "$MAIN_ENV" "COHEAR_SECURITY_PRIVATE_KEY_PATH" "$PRIVATE_KEY"
upsert_env "$MAIN_ENV" "COHEAR_SECURITY_ENV_FILE" "$SECURITY_ENV"
upsert_env "$MAIN_ENV" "BASEDIR" "$INSTALL_DIR"
upsert_env "$MAIN_ENV" "COHEAR_BINARY_LINUX" "$COHEAR_BINARY_LOCAL"
upsert_env "$MAIN_ENV" "COHEAR_MODEL_PATH_LINUX" "$MODEL_LOCAL"
upsert_env "$MAIN_ENV" "FFMPEG_BINARY_LINUX" "$FFMPEG_LOCAL"
upsert_env "$MAIN_ENV" "WORK_DIR_LINUX" "$WORK_LOCAL"
upsert_env "$MAIN_ENV" "STATE_FILE_LINUX" "$STATE_LOCAL"
mkdir -p "$WORK_LOCAL"

if [[ ! -f "$SECURITY_ENV" ]]; then
  printf 'MAIL_USERNAME=\nMAIL_PASSWORD=\n' > "$SECURITY_ENV"
  chmod 600 "$SECURITY_ENV"
fi

MAIL_PASSWORD_VALUE="$(get_env "$SECURITY_ENV" "MAIL_PASSWORD" || true)"
if [[ -z "$MAIL_PASSWORD_VALUE" ]]; then
  echo "MAIL-Secrets fehlen oder sind leer. Starte Secret-Rotation..."
  "$ROTATE_CORE" "$INSTALL_DIR" "$SECURITY_ENV" "$PRIVATE_KEY" "$PUBLIC_KEY"
fi

check_dotnet8() {
  if command -v dotnet >/dev/null 2>&1 && dotnet --list-runtimes 2>/dev/null | grep -q '^Microsoft\.NETCore\.App 8\.'; then
    return 0
  fi
  return 1
}

MISSING=()
check_dotnet8 || MISSING+=("dotnet8-runtime")
command -v docker >/dev/null 2>&1 || MISSING+=("docker")
if [[ ! -x "$FFMPEG_LOCAL" ]] && ! command -v ffmpeg >/dev/null 2>&1; then MISSING+=("ffmpeg"); fi
command -v openssl >/dev/null 2>&1 || MISSING+=("openssl")

for dep in dotnet8-runtime docker ffmpeg openssl; do
  if printf '%s\n' "${MISSING[@]}" | grep -qx "$dep"; then
    echo "Abhängigkeit $dep: FEHLT"
  else
    echo "Abhängigkeit $dep: OK"
  fi
done

if [[ ${#MISSING[@]} -gt 0 ]]; then
  read -r -p "Fehlende Runtime-Abhängigkeiten installieren? (yes/no) [no]: " install_missing
  install_missing="${install_missing:-no}"
  if [[ "$install_missing" == "yes" || "$install_missing" == "y" ]]; then
    if command -v apt-get >/dev/null 2>&1; then
      sudo apt-get update
      for dep in "${MISSING[@]}"; do
        case "$dep" in
          docker) sudo apt-get install -y docker.io ;;
          ffmpeg) sudo apt-get install -y ffmpeg ;;
          openssl) sudo apt-get install -y openssl ;;
          dotnet8-runtime)
            curl -fsSL https://dot.net/v1/dotnet-install.sh -o /tmp/dotnet-install.sh
            bash /tmp/dotnet-install.sh --channel 8.0 --runtime dotnet --install-dir "$HOME/.dotnet"
            rm -f /tmp/dotnet-install.sh
            export DOTNET_ROOT="$HOME/.dotnet"
            export PATH="$DOTNET_ROOT:$PATH"
            ;;
        esac
      done
    else
      echo "Keine automatische Installation verfügbar (apt-get fehlt)." >&2
    fi
  fi
fi

echo "Portable-Setup abgeschlossen."
echo "Main ENV: $MAIN_ENV"
echo "Security ENV: $SECURITY_ENV"
EOF
chmod 0755 "$SETTINGS_DIR/PreparePortable.sh"

"$ROOT/scripts/publish-linux-x64.sh"
mkdir -p "$SETTINGS_DIR/run/app" "$SETTINGS_DIR/src"
rm -rf "$SETTINGS_DIR/run/app/linux-x64" "$SETTINGS_DIR/src/CohearMailTranscriber"
cp -f "$ROOT/compose.yaml" "$SETTINGS_DIR/compose.yaml"
cp -f "$ROOT/compose.gpu.yaml" "$SETTINGS_DIR/compose.gpu.yaml"
cp -f "$ROOT/Dockerfile" "$SETTINGS_DIR/Dockerfile"
cp -a "$ROOT/src/CohearMailTranscriber" "$SETTINGS_DIR/src/CohearMailTranscriber"
cp -a "$ROOT/publish/linux-x64" "$SETTINGS_DIR/run/app/linux-x64"

RUN_SCRIPT="$SETTINGS_DIR/Run.sh"
STOP_SCRIPT="$SETTINGS_DIR/Stop.sh"

cat > "$RUN_SCRIPT" <<EOF
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="\$(cd "\$(dirname "\${BASH_SOURCE[0]}")" && pwd)"
MAIN_ENV="\$SCRIPT_DIR/CohearMailTranscriber.env"
SECURITY_ENV="\$SCRIPT_DIR/CohearMailTransfer.security.env"
set -a
source "\$MAIN_ENV"
source "\$SECURITY_ENV"
set +a
BASE_DIR="\${BASEDIR:-\$SCRIPT_DIR}"
WORK_LOCAL="\${WORK_DIR_LINUX:-\$SCRIPT_DIR/work}"
DOTNET_LOCAL="\$(command -v dotnet 2>/dev/null || true)"
if [[ -z "\$DOTNET_LOCAL" && -x "\$HOME/.dotnet/dotnet" ]]; then DOTNET_LOCAL="\$HOME/.dotnet/dotnet"; fi
mkdir -p "\$WORK_LOCAL"
nohup "\$DOTNET_LOCAL" "\$SCRIPT_DIR/run/app/linux-x64/CohearMailTranscriber.dll" --mode daemon >>"\$WORK_LOCAL/cohear-mail.log" 2>&1 &
echo \$! > "\$SCRIPT_DIR/cohear-mail.pid"
EOF

cat > "$STOP_SCRIPT" <<EOF
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="\$(cd "\$(dirname "\${BASH_SOURCE[0]}")" && pwd)"
MAIN_ENV="\$SCRIPT_DIR/CohearMailTranscriber.env"
set -a
source "\$MAIN_ENV"
set +a
BASE_DIR="\${BASEDIR:-\$SCRIPT_DIR}"
WORK_LOCAL="\${WORK_DIR_LINUX:-\$SCRIPT_DIR/work}"
sudo systemctl stop cohear-mail-transcriber.service 2>/dev/null || true
cd "\$BASE_DIR"
docker compose stop 2>/dev/null || true
if [[ -f "\$WORK_LOCAL/cohear-mail-docker-logger.pid" ]]; then
  logger_pid="\$(cat "\$WORK_LOCAL/cohear-mail-docker-logger.pid" 2>/dev/null || true)"
  if [[ -n "\$logger_pid" ]] && kill -0 "\$logger_pid" 2>/dev/null; then
    kill "\$logger_pid" 2>/dev/null || true
  fi
  rm -f "\$WORK_LOCAL/cohear-mail-docker-logger.pid"
fi
if [[ -f "\$SCRIPT_DIR/cohear-mail.pid" ]]; then
  kill "\$(cat "\$SCRIPT_DIR/cohear-mail.pid")" 2>/dev/null || true
  rm -f "\$SCRIPT_DIR/cohear-mail.pid"
fi
EOF

cat > "$SETTINGS_DIR/RunOneTime.sh" <<EOF
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="\$(cd "\$(dirname "\${BASH_SOURCE[0]}")" && pwd)"
MAIN_ENV="\$SCRIPT_DIR/CohearMailTranscriber.env"
SECURITY_ENV="\$SCRIPT_DIR/CohearMailTransfer.security.env"
set -a
source "\$MAIN_ENV"
source "\$SECURITY_ENV"
set +a
BASE_DIR="\${BASEDIR:-\$SCRIPT_DIR}"
DOTNET_LOCAL="\$(command -v dotnet 2>/dev/null || true)"
if [[ -z "\$DOTNET_LOCAL" && -x "\$HOME/.dotnet/dotnet" ]]; then DOTNET_LOCAL="\$HOME/.dotnet/dotnet"; fi
"\$DOTNET_LOCAL" "\$SCRIPT_DIR/run/app/linux-x64/CohearMailTranscriber.dll" --mode once
EOF

cat > "$SETTINGS_DIR/RunDocker.sh" <<EOF
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="\$(cd "\$(dirname "\${BASH_SOURCE[0]}")" && pwd)"
MAIN_ENV="\$SCRIPT_DIR/CohearMailTranscriber.env"
SECURITY_ENV="\$SCRIPT_DIR/CohearMailTransfer.security.env"
set -a
source "\$MAIN_ENV"
source "\$SECURITY_ENV"
set +a
BASE_DIR="\${BASEDIR:-\$SCRIPT_DIR}"
WORK_LOCAL="\${WORK_DIR_LINUX:-\$SCRIPT_DIR/work}"
cd "\$BASE_DIR"
docker_env="\$SCRIPT_DIR/CohearMailTranscriber.docker.env"
docker_log_file="\$WORK_LOCAL/cohear-mail-docker.log"
docker_log_pid="\$WORK_LOCAL/cohear-mail-docker-logger.pid"
sed -e 's|^COHEAR_SECURITY_PRIVATE_KEY_PATH=.*|COHEAR_SECURITY_PRIVATE_KEY_PATH=/run/secrets/cohear-mail-key.pem|' \
    -e 's|^COHEAR_SECURITY_ENV_FILE=.*|COHEAR_SECURITY_ENV_FILE=/run/secrets/cohear-mail-security.env|' \
    "\$MAIN_ENV" > "\$docker_env"
chmod 600 "\$docker_env"
mkdir -p "\$WORK_LOCAL"
compose_files=(-f compose.yaml)
gpu_value="\$(grep '^COHEAR_CUDA=' "\$docker_env" | tail -n 1 | cut -d'=' -f2- | tr '[:upper:]' '[:lower:]' || true)"
if [[ "\$gpu_value" == "1" || "\$gpu_value" == "true" || "\$gpu_value" == "yes" || "\$gpu_value" == "y" || "\$gpu_value" == "on" ]]; then
  compose_files+=(-f compose.gpu.yaml)
fi
if [[ -f "\$docker_log_pid" ]]; then
  old_pid="\$(cat "\$docker_log_pid" 2>/dev/null || true)"
  if [[ -n "\$old_pid" ]] && kill -0 "\$old_pid" 2>/dev/null; then
    kill "\$old_pid" 2>/dev/null || true
  fi
  rm -f "\$docker_log_pid"
fi
COHEAR_HOST_MAIN_ENV="\$docker_env" COHEAR_HOST_SECURITY_ENV="\$SECURITY_ENV" COHEAR_HOST_SECURITY_KEY="\$COHEAR_SECURITY_PRIVATE_KEY_PATH" COHEAR_HOST_BINARY="\$COHEAR_BINARY_LINUX" COHEAR_HOST_MODELS="\$COHEAR_MODEL_PATH_LINUX" COHEAR_HOST_FFMPEG="\$FFMPEG_BINARY_LINUX" docker compose "\${compose_files[@]}" up -d --build
nohup docker compose "\${compose_files[@]}" logs -f cohear-mail >>"\$docker_log_file" 2>&1 &
echo \$! > "\$docker_log_pid"
EOF

cat > "$SETTINGS_DIR/RemoveDocker.sh" <<EOF
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="\$(cd "\$(dirname "\${BASH_SOURCE[0]}")" && pwd)"
MAIN_ENV="\$SCRIPT_DIR/CohearMailTranscriber.env"
set -a
source "\$MAIN_ENV"
set +a
BASE_DIR="\${BASEDIR:-\$SCRIPT_DIR}"
WORK_LOCAL="\${WORK_DIR_LINUX:-\$SCRIPT_DIR/work}"
cd "\$BASE_DIR"
docker_log_pid="\$WORK_LOCAL/cohear-mail-docker-logger.pid"
if [[ -f "\$docker_log_pid" ]]; then
  logger_pid="\$(cat "\$docker_log_pid" 2>/dev/null || true)"
  if [[ -n "\$logger_pid" ]] && kill -0 "\$logger_pid" 2>/dev/null; then
    kill "\$logger_pid" 2>/dev/null || true
  fi
  rm -f "\$docker_log_pid"
fi
docker compose -f compose.yaml -f compose.gpu.yaml down || true
docker compose -f compose.yaml down
EOF

SERVICE_USER="$(read_input "Systemd-Benutzer" "$(whoami)")"
cat > "$SETTINGS_DIR/InstallSystemD.sh" <<EOF
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="\$(cd "\$(dirname "\${BASH_SOURCE[0]}")" && pwd)"
MAIN_ENV="\$SCRIPT_DIR/CohearMailTranscriber.env"
SECURITY_ENV="\$SCRIPT_DIR/CohearMailTransfer.security.env"
set -a
source "\$MAIN_ENV"
source "\$SECURITY_ENV"
set +a
BASE_DIR="\${BASEDIR:-\$SCRIPT_DIR}"
DOTNET_LOCAL="\$(command -v dotnet 2>/dev/null || true)"
if [[ -z "\$DOTNET_LOCAL" && -x "\$HOME/.dotnet/dotnet" ]]; then DOTNET_LOCAL="\$HOME/.dotnet/dotnet"; fi
sudo tee /etc/systemd/system/cohear-mail-transcriber.service >/dev/null <<UNIT
[Unit]
Description=Cohear Mail Transcriber
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=$SERVICE_USER
WorkingDirectory=\$BASE_DIR
EnvironmentFile=\$MAIN_ENV
EnvironmentFile=\$SECURITY_ENV
ExecStart=\$DOTNET_LOCAL \$SCRIPT_DIR/run/app/linux-x64/CohearMailTranscriber.dll --mode daemon
Restart=on-failure
RestartSec=10
NoNewPrivileges=true

[Install]
WantedBy=multi-user.target
UNIT
sudo systemctl daemon-reload
sudo systemctl enable --now cohear-mail-transcriber.service
EOF

cat > "$SETTINGS_DIR/RemoveSystemD.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
sudo systemctl disable --now cohear-mail-transcriber.service 2>/dev/null || true
sudo rm -f /etc/systemd/system/cohear-mail-transcriber.service
sudo systemctl daemon-reload
EOF

cat > "$SETTINGS_DIR/CreateBatchJobs.sh" <<EOF
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="\$(cd "\$(dirname "\${BASH_SOURCE[0]}")" && pwd)"
MAIN_ENV="\$SCRIPT_DIR/CohearMailTranscriber.env"
set -a
source "\$MAIN_ENV"
set +a
POLL="\${POLL_MINUTES:-$POLL_MINUTES}"
WEEKDAY_START_LOCAL="\${SCHEDULE_WEEKDAY_START:-$WEEKDAY_START}"
WEEKDAY_END_LOCAL="\${SCHEDULE_WEEKDAY_END:-$WEEKDAY_END}"
SATURDAY_START_LOCAL="\${SCHEDULE_SATURDAY_START:-$SATURDAY_START}"
SATURDAY_END_LOCAL="\${SCHEDULE_SATURDAY_END:-$SATURDAY_END}"
HOURS_WEEKDAYS="\${WEEKDAY_START_LOCAL:0:2}-\${WEEKDAY_END_LOCAL:0:2}"
HOURS_SATURDAY="\${SATURDAY_START_LOCAL:0:2}-\${SATURDAY_END_LOCAL:0:2}"
(crontab -l 2>/dev/null | grep -v 'CohearMailTranscriber' || true
  echo "*/\$POLL \$HOURS_WEEKDAYS * * 1-5 \$SCRIPT_DIR/RunOneTime.sh # CohearMailTranscriber"
  echo "*/\$POLL \$HOURS_SATURDAY * * 6 \$SCRIPT_DIR/RunOneTime.sh # CohearMailTranscriber") | crontab -
EOF

cat > "$SETTINGS_DIR/DeleteBatchJobs.sh" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
(crontab -l 2>/dev/null | grep -v 'CohearMailTranscriber' || true) | crontab -
EOF

chmod 0755 "$SETTINGS_DIR"/{Run.sh,Stop.sh,RunOneTime.sh,RunDocker.sh,RemoveDocker.sh,InstallSystemD.sh,RemoveSystemD.sh,CreateBatchJobs.sh,DeleteBatchJobs.sh}

case "$MODE" in
  1) "$SETTINGS_DIR/RunDocker.sh" ;;
  2) "$SETTINGS_DIR/InstallSystemD.sh" ;;
  3) "$SETTINGS_DIR/CreateBatchJobs.sh" ;;
esac

echo "Installation abgeschlossen."
echo "Einstellungen: $MAIN_ENV"
echo "Sicherheits-ENV: $SECURITY_ENV"
echo "Public Key: $PUBLIC_KEY"
echo "Run: $SETTINGS_DIR/Run.sh"
echo "Stop: $SETTINGS_DIR/Stop.sh"
echo "RunOneTime: $SETTINGS_DIR/RunOneTime.sh"
echo "InstallSystemD: $SETTINGS_DIR/InstallSystemD.sh"
echo "RemoveSystemD: $SETTINGS_DIR/RemoveSystemD.sh"
echo "RunDocker: $SETTINGS_DIR/RunDocker.sh"
echo "RemoveDocker: $SETTINGS_DIR/RemoveDocker.sh"
echo "CreateBatchJobs: $SETTINGS_DIR/CreateBatchJobs.sh"
echo "DeleteBatchJobs: $SETTINGS_DIR/DeleteBatchJobs.sh"
echo "PreparePortable: $SETTINGS_DIR/PreparePortable.sh"
echo "Rotate-Secrets: $SETTINGS_DIR/rotate-secrets.sh"
