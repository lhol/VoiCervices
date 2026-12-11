#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
AUDIO_FILE="${1:-}"
ITERATIONS="${ITERATIONS:-3}"
WARMUP="${WARMUP:-1}"
LANGUAGE="${LANGUAGE:-de}"
MODELS="${MODELS:-nano 2b}"
ACCURACIES="${ACCURACIES:-maximum balanced fast}"
BACKENDS="${BACKENDS:-fast-cohere cohear-cpu cohear-gpu}"
STARTUP_TIMEOUT="${STARTUP_TIMEOUT:-600}"
GPU_SAMPLE_INTERVAL="${GPU_SAMPLE_INTERVAL:-0.2}"
GPU_INDEX="${GPU_INDEX:-0}"
RESULT_DIR="${RESULT_DIR:-$ROOT/benchmark/results}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
CSV="$RESULT_DIR/benchmark-$STAMP.csv"
JSON="$RESULT_DIR/benchmark-$STAMP.json"
GPU_MON_PID=""
GPU_LOG=""

usage() {
  echo "Usage: $0 /path/to/test.wav"
  echo "ENV: BACKENDS MODELS ACCURACIES ITERATIONS WARMUP LANGUAGE STARTUP_TIMEOUT GPU_INDEX GPU_SAMPLE_INTERVAL"
}

[[ -n "$AUDIO_FILE" && -f "$AUDIO_FILE" ]] || { usage >&2; exit 2; }
for cmd in docker curl python3; do command -v "$cmd" >/dev/null || { echo "Fehlt: $cmd" >&2; exit 2; }; done
mkdir -p "$RESULT_DIR"
AUDIO_FILE="$(realpath "$AUDIO_FILE")"
AUDIO_SECONDS="$(python3 - "$AUDIO_FILE" <<'PY'
import sys, wave
with wave.open(sys.argv[1], 'rb') as w:
    print(w.getnframes() / float(w.getframerate()))
PY
)"
printf '%s\n' 'timestamp,backend,model,accuracy,iteration,http_code,seconds,audio_seconds,realtime_factor,gpu_memory_peak_mib,gpu_memory_baseline_mib,gpu_memory_delta_mib,gpu_util_peak_pct,transcript' > "$CSV"

compose_stop() {
  case "$1" in
    fast-cohere) (cd "$ROOT/fast-cohere-transcribe" && docker compose down --remove-orphans) >/dev/null 2>&1 || true ;;
    cohear-cpu) (cd "$ROOT/cohear" && docker compose down --remove-orphans) >/dev/null 2>&1 || true ;;
    cohear-gpu) (cd "$ROOT/cohear" && docker compose -f docker-compose.gpu.yml down --remove-orphans) >/dev/null 2>&1 || true ;;
  esac
}

stop_gpu_monitor() {
  if [[ -n "$GPU_MON_PID" ]]; then
    kill "$GPU_MON_PID" >/dev/null 2>&1 || true
    wait "$GPU_MON_PID" 2>/dev/null || true
    GPU_MON_PID=""
  fi
}
trap 'stop_gpu_monitor; for b in $BACKENDS; do compose_stop "$b"; done' EXIT

start_backend() {
  local backend="$1" model="$2" accuracy="$3" port compose_dir compose_file service
  case "$backend" in
    fast-cohere) compose_dir="$ROOT/fast-cohere-transcribe"; compose_file="docker-compose.yml"; service="fast-cohere-transcribe"; port="${FAST_PORT:-8011}" ;;
    cohear-cpu) compose_dir="$ROOT/cohear"; compose_file="docker-compose.yml"; service="cohear"; port="${COHEAR_CPU_PORT:-8012}" ;;
    cohear-gpu) compose_dir="$ROOT/cohear"; compose_file="docker-compose.gpu.yml"; service="cohear-gpu"; port="${COHEAR_GPU_PORT:-8013}" ;;
    *) echo "Unbekanntes Backend: $backend" >&2; return 2 ;;
  esac
  compose_stop "$backend"
  (cd "$compose_dir" && MODEL_SIZE="$model" ACCURACY="$accuracy" LANGUAGE="$LANGUAGE" docker compose -f "$compose_file" up -d --build "$service")
  local deadline=$((SECONDS + STARTUP_TIMEOUT))
  until curl -fsS "http://127.0.0.1:$port/health" >/dev/null 2>&1; do
    if (( SECONDS >= deadline )); then
      echo "Timeout: $backend/$model/$accuracy" >&2
      (cd "$compose_dir" && docker compose -f "$compose_file" logs --tail=120 "$service") >&2 || true
      return 1
    fi
    sleep 2
  done
  printf '%s' "$port"
}

gpu_monitor_start() {
  GPU_LOG="$RESULT_DIR/.gpu-$STAMP-$$.csv"
  : > "$GPU_LOG"
  if ! command -v nvidia-smi >/dev/null; then return 1; fi
  (
    while :; do
      nvidia-smi -i "$GPU_INDEX" --query-gpu=memory.used,utilization.gpu --format=csv,noheader,nounits 2>/dev/null | head -n 1 >> "$GPU_LOG" || true
      sleep "$GPU_SAMPLE_INTERVAL"
    done
  ) &
  GPU_MON_PID=$!
}

gpu_monitor_result() {
  stop_gpu_monitor
  python3 - "$GPU_LOG" <<'PY'
import sys
p=sys.argv[1]
mem=[]; util=[]
try:
    for line in open(p, encoding='utf-8'):
        parts=[x.strip() for x in line.split(',')]
        if len(parts)>=2:
            try: mem.append(float(parts[0]))
            except ValueError: pass
            try: util.append(float(parts[1]))
            except ValueError: pass
except OSError: pass
if mem:
    baseline=mem[0]; peak=max(mem); delta=max(0.0, peak-baseline)
    print(f"{peak:.0f},{baseline:.0f},{delta:.0f},{max(util) if util else 0:.0f}")
else:
    print(",,,")
PY
  rm -f "$GPU_LOG"
}

run_one() {
  local backend="$1" model="$2" accuracy="$3" iteration="$4" port="$5"
  local body tmp code timing seconds rtf gpu_stats peak baseline delta util
  tmp="$(mktemp)"
  peak=""; baseline=""; delta=""; util=""
  if [[ "$backend" == "cohear-gpu" ]]; then gpu_monitor_start || true; fi
  timing="$(curl -sS -o "$tmp" -w '%{http_code},%{time_total}' -X POST "http://127.0.0.1:$port/v1/audio/transcriptions" -F "file=@$AUDIO_FILE" -F "language=$LANGUAGE" || printf '000,0')"
  if [[ "$backend" == "cohear-gpu" ]]; then
    gpu_stats="$(gpu_monitor_result)"
    IFS=',' read -r peak baseline delta util <<< "$gpu_stats"
  fi
  IFS=',' read -r code seconds <<< "$timing"
  body="$(cat "$tmp")"; rm -f "$tmp"
  rtf="$(python3 - "$AUDIO_SECONDS" "$seconds" <<'PY'
import sys
length=float(sys.argv[1]); elapsed=float(sys.argv[2] or 0)
print(f"{length/elapsed:.4f}" if elapsed > 0 else "0")
PY
)"
  python3 - "$CSV" "$backend" "$model" "$accuracy" "$iteration" "$code" "$seconds" "$AUDIO_SECONDS" "$rtf" "$peak" "$baseline" "$delta" "$util" "$body" <<'PY'
import csv,sys,datetime
with open(sys.argv[1],'a',newline='',encoding='utf-8') as f:
    csv.writer(f).writerow([datetime.datetime.now(datetime.timezone.utc).isoformat(),*sys.argv[2:]])
PY
  printf '  run=%s http=%s time=%ss rtf=%sx' "$iteration" "$code" "$seconds" "$rtf"
  if [[ -n "$peak" ]]; then printf ' GPU_peak=%sMiB delta=%sMiB util_peak=%s%%' "$peak" "$delta" "$util"; fi
  printf '\n'
}

for backend in $BACKENDS; do
  for model in $MODELS; do
    for accuracy in $ACCURACIES; do
      echo "== $backend / $model / $accuracy =="
      if ! port="$(start_backend "$backend" "$model" "$accuracy")"; then continue; fi
      for ((i=1; i<=WARMUP; i++)); do
        curl -fsS -o /dev/null -X POST "http://127.0.0.1:$port/v1/audio/transcriptions" -F "file=@$AUDIO_FILE" -F "language=$LANGUAGE" || true
      done
      for ((i=1; i<=ITERATIONS; i++)); do run_one "$backend" "$model" "$accuracy" "$i" "$port"; done
      compose_stop "$backend"
    done
  done
done

python3 - "$CSV" "$JSON" <<'PY'
import csv,json,statistics,sys
rows=list(csv.DictReader(open(sys.argv[1],encoding='utf-8')))
groups={}
for r in rows: groups.setdefault((r['backend'],r['model'],r['accuracy']),[]).append(r)
summary=[]
for key,rs in groups.items():
    ok=[r for r in rs if r['http_code'].startswith('2')]
    def nums(field):
        out=[]
        for r in ok:
            try:
                if r[field] != '': out.append(float(r[field]))
            except (ValueError,KeyError): pass
        return out
    times=nums('seconds'); rtfs=nums('realtime_factor'); peaks=nums('gpu_memory_peak_mib'); deltas=nums('gpu_memory_delta_mib'); utils=nums('gpu_util_peak_pct')
    summary.append({'backend':key[0],'model':key[1],'accuracy':key[2],'runs':len(rs),'successful_runs':len(ok),
      'median_seconds':statistics.median(times) if times else None,
      'median_realtime_factor':statistics.median(rtfs) if rtfs else None,
      'max_gpu_memory_peak_mib':max(peaks) if peaks else None,
      'max_gpu_memory_delta_mib':max(deltas) if deltas else None,
      'max_gpu_util_peak_pct':max(utils) if utils else None})
json.dump({'runs':rows,'summary':summary},open(sys.argv[2],'w',encoding='utf-8'),ensure_ascii=False,indent=2)
print('\nErgebnisübersicht:')
for s in summary:
    gpu='' if s['max_gpu_memory_peak_mib'] is None else f" gpu_peak={s['max_gpu_memory_peak_mib']:.0f}MiB gpu_delta={s['max_gpu_memory_delta_mib']:.0f}MiB util={s['max_gpu_util_peak_pct']:.0f}%"
    print(f"{s['backend']:12} {s['model']:4} {s['accuracy']:8} ok={s['successful_runs']}/{s['runs']} median={s['median_seconds']}s rtf={s['median_realtime_factor']}x{gpu}")
PY

echo "CSV:  $CSV"
echo "JSON: $JSON"
