#!/usr/bin/env bash
set -euo pipefail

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

settings_dir="${1:-$HOME/.config/CohearMailTransfer}"
security_env="${2:-$settings_dir/CohearMailTransfer.security.env}"
private_key="${3:-$settings_dir/private-key.pem}"
public_key="${4:-$settings_dir/private-key-public.pem}"

[[ -f "$security_env" ]] || { echo "Security ENV nicht gefunden: $security_env" >&2; exit 1; }

declare -A values=()
while IFS= read -r line; do
  line="${line#"${line%%[![:space:]]*}"}"
  [[ -z "$line" || "${line:0:1}" == "#" ]] && continue
  [[ "$line" == *"="* ]] || continue
  key="${line%%=*}"
  value="${line#*=}"
  values["$key"]="$value"
done < "$security_env"

default_user="${values[MAIL_USERNAME]:-}"
mail_username="$(read_input "MAIL_USERNAME" "$default_user")"
mail_password="$(read_secret "Neues MAIL_PASSWORD")"
rotate_key="$(read_input "RSA-Key neu erzeugen? (yes/no)" "no")"

if [[ "$rotate_key" == "yes" || "$rotate_key" == "y" || ! -f "$private_key" ]]; then
  mkdir -p "$(dirname "$private_key")"
  openssl genpkey -algorithm RSA -out "$private_key" -pkeyopt rsa_keygen_bits:4096 >/dev/null 2>&1
  openssl rsa -in "$private_key" -pubout -out "$public_key" >/dev/null 2>&1
elif [[ ! -f "$public_key" ]]; then
  openssl rsa -in "$private_key" -pubout -out "$public_key" >/dev/null 2>&1
fi

encrypted_password="$(printf '%s' "$mail_password" | openssl pkeyutl -encrypt -pubin -inkey "$public_key" -pkeyopt rsa_padding_mode:oaep -pkeyopt rsa_oaep_md:sha256 | openssl base64 -A)"
values["MAIL_USERNAME"]="$mail_username"
values["MAIL_PASSWORD"]="RSA4096:$encrypted_password"

tmp_file="$security_env.tmp"
: > "$tmp_file"
for key in "${!values[@]}"; do
  printf '%s=%s\n' "$key" "${values[$key]}" >> "$tmp_file"
done
mv "$tmp_file" "$security_env"
chmod 600 "$security_env"
chmod 600 "$private_key"
chmod 644 "$public_key"

echo "Secrets wurden neu verschlüsselt: $security_env"
echo "Public Key: $public_key"
