# cohear Container

C++-CPU-Container mit OpenAI-kompatiblem REST-Wrapper.

## ENV

- `MODEL_SIZE=nano|2b`
- `ACCURACY=maximum|balanced|fast`
- `DEVICE=cpu|cuda`
- `CPU_THREADS=8`

`maximum` und `balanced` verwenden BF16 und reproduzieren laut Upstream die Referenzausgabe. `fast` aktiviert `--int8`, reduziert den Speicherbedarf und kann geringfügige Abweichungen erzeugen. Diese CPU-Dockerfile baut derzeit bewusst nur das `release`-Preset. Für `DEVICE=cuda` muss das Dockerfile auf das CUDA-Preset und ein NVIDIA-CUDA-Build-Image umgestellt werden.

## Modell per Script laden

```bash
cp .env.example .env
./scripts/download-model.sh
```

## Direkte Befehle

Mit Hugging-Face-CLI:

```bash
hf download CohereLabs/cohere-transcribe-2.0-nano --local-dir models/cohere-transcribe-2.0-nano
hf download CohereLabs/cohere-transcribe-2.0 --local-dir models/cohere-transcribe-2.0
```

Per curl für Nano:

```bash
export MODEL_REPO=CohereLabs/cohere-transcribe-2.0-nano
export TARGET=models/cohere-transcribe-2.0-nano
mkdir -p "$TARGET"
curl -fsSL -H "Authorization: Bearer ${HF_TOKEN:-}" "https://huggingface.co/api/models/${MODEL_REPO}" \
 | python3 -c 'import json,sys; [print(x["rfilename"]) for x in json.load(sys.stdin)["siblings"]]' \
 | while IFS= read -r f; do mkdir -p "$TARGET/$(dirname "$f")"; curl -fL -H "Authorization: Bearer ${HF_TOKEN:-}" -o "$TARGET/$f" "https://huggingface.co/${MODEL_REPO}/resolve/main/$f"; done
```

Für 2B `MODEL_REPO=CohereLabs/cohere-transcribe-2.0` und `TARGET=models/cohere-transcribe-2.0` verwenden.

## Start

```bash
./scripts/start.sh
./scripts/test.sh /pfad/audio.wav
```

## NVIDIA-GPU-Container

Der CUDA-Build ist getrennt vom CPU-Image:

```bash
cp .env.example .env
./scripts/download-model.sh
./scripts/start-gpu.sh
```

Für eine RTX 2060 ist `CUDA_ARCHITECTURES=75` korrekt. Der Container wird mit dem Upstream-CMake-Preset `cuda` gebaut und startet den REST-Wrapper mit `DEVICE=cuda`. `ACCURACY=fast` aktiviert INT8, `maximum` und `balanced` verwenden BF16.

Direkter Start:

```bash
MODEL_SIZE=nano ACCURACY=fast GPU_PORT=8013 \
docker compose --env-file .env -f docker-compose.gpu.yml up -d --build
```
