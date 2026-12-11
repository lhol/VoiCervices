# fast-cohere-transcribe Container

CPU-Container mit kleinem OpenAI-kompatiblen REST-Wrapper.

## Auswahl

- `MODEL_SIZE=nano`: Nano-Runner des Upstream-Projekts.
- `MODEL_SIZE=2b`: voller 2B-Runner.
- `ACCURACY=maximum`: 2B-Baseline/BF16; höchste Referenznähe, langsamste Variante.
- `ACCURACY=balanced`: optimiertes, getuntes 2B-Profil.
- `ACCURACY=fast`: natives GGUF-Profil mit geringerem RAM-Bedarf und kleinen möglichen Textabweichungen.

Bei Nano entscheidet der aktuelle Upstream-Runner über die verfügbare Genauigkeitsstufe; `ACCURACY` wird dennoch in Health/API ausgegeben.

## Modell laden

```bash
cp .env.example .env
./scripts/download-model.sh
```

Der Upstream-Bootstrap lädt die benötigten Dateien samt Prüfsummen in `./models`. Das ist für dieses Projekt zuverlässiger als einzelne bekannte Dateinamen per curl herunterzuladen, da das schnelle Profil zusätzliche Runtime-Artefakte benötigt.

## Direkter Hugging-Face-Download per curl

Die folgenden Befehle laden das jeweilige Original-Repository vollständig. Für zugriffsbeschränkte Repositories `HF_TOKEN` setzen.

```bash
export MODEL_REPO=CohereLabs/cohere-transcribe-2.0-nano
export TARGET=models/cohere-transcribe-2.0-nano
mkdir -p "$TARGET"
curl -fsSL -H "Authorization: Bearer ${HF_TOKEN:-}" "https://huggingface.co/api/models/${MODEL_REPO}" \
 | python3 -c 'import json,sys; [print(x["rfilename"]) for x in json.load(sys.stdin)["siblings"]]' \
 | while IFS= read -r f; do mkdir -p "$TARGET/$(dirname "$f")"; curl -fL -H "Authorization: Bearer ${HF_TOKEN:-}" -o "$TARGET/$f" "https://huggingface.co/${MODEL_REPO}/resolve/main/$f"; done
```

Für 2B nur `MODEL_REPO=CohereLabs/cohere-transcribe-2.0` und `TARGET=models/cohere-transcribe-2.0` setzen.

## Start und Test

```bash
./scripts/start.sh
./scripts/test.sh /pfad/audio.wav
```
