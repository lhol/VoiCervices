#!/usr/bin/env bash
set -euo pipefail
cd /opt/fast
export OMP_NUM_THREADS="${CPU_THREADS:-8}"
export COHERE_2B_MODELS=/opt/fast/models
# Bootstrap erzeugt die vom Upstream benötigten Laufzeit-/Modellartefakte im Volume.
if [ "${MODEL_SIZE:-nano}" = "2b" ]; then
  case "${ACCURACY:-balanced}" in
    maximum|balanced) python3.12 tools/bootstrap.py tuned ;;
    fast) python3.12 tools/bootstrap.py fast ;;
    *) echo "ACCURACY muss maximum, balanced oder fast sein" >&2; exit 2 ;;
  esac
else
  # Nano besitzt im Upstream einen eigenen Bootstrap. Falls dessen CLI sich ändert,
  # liefert die Prüfung eine klare Fehlermeldung statt stillschweigend 2B zu laden.
  if [ -f nano/tools/bootstrap.py ]; then python3.12 nano/tools/bootstrap.py; 
  elif [ -f nano/bootstrap.py ]; then python3.12 nano/bootstrap.py;
  else echo "Nano-Bootstrap im Upstream nicht gefunden. Bitte FAST_COHERE_REF prüfen." >&2; exit 3; fi
fi
exec venv/bin/uvicorn api:app --host 0.0.0.0 --port 8080
