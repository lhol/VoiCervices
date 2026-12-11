# cohear Transcription Service

Zentraler Gateway vor dem lokalen `cohear`-Binary. Er lädt das Modell einmal pro cohear-Aufruf, akzeptiert Dateien und gepufferte Streams und stellt zusätzlich Wyoming für Home Assistant bereit.

## Schnittstellen

- `POST /v1/audio/transcriptions`: WAV, MP3, M4A/AAC, FLAC, OGG/Opus, WebM und alle weiteren Formate, die FFmpeg dekodiert.
- `WS /v1/audio/stream`: Binäre Audio-Chunks senden, danach die Textnachricht `stop`. Containerformate müssen einen gültigen zusammenhängenden Stream bilden. Das Ergebnis kommt nach `stop`.
- Wyoming TCP auf Port `10300`: PCM-Audio-Chunks bis `audio-stop`, danach finales Transkript.
- `GET /health`: Readiness-Informationen.

Wichtig: WebSocket und Wyoming sind in dieser Version **Streaming-Transporte**, aber die Erkennung ist batchorientiert. Das Audio wird gesammelt und nach `stop` transkribiert. Echte laufende Teiltranskripte sollten später direkt über die Live-Stream-API von `cohear_server` angebunden werden.

## Installation im RZ

```bash
mkdir -p /opt/virtual-rz/stacks/ai/cohear-transcription
cd /opt/virtual-rz/stacks/ai/cohear-transcription
unzip cohear-transcription-service.zip
cp .env.example .env
mkdir -p bin models data
chmod +x scripts/download-model.sh
./scripts/download-model.sh nano
```

Das passende CPU- oder CUDA-Binary nach `bin/cohear` kopieren und ausführbar machen:

```bash
chmod 0755 bin/cohear
docker compose build
docker compose up -d
docker compose logs -f transcription
```

GPU-Variante:

```bash
docker compose --profile gpu up -d transcription-gpu
```

Nicht CPU- und GPU-Service auf denselben externen Ports veröffentlichen. Die Compose-Datei verwendet deshalb für GPU standardmäßig 8081 und 10301.

## Konfiguration

- `COHEAR_MODEL`: Modellpfad im Container.
- `COHEAR_LANGUAGE`: `de` oder `auto`.
- `COHEAR_THREADS`: CPU-Threads.
- `COHEAR_CUDA`: CUDA verwenden.
- `COHEAR_INT8`: INT8-Gewichte verwenden.
- `COHEAR_CLEAN`: bereinigtes statt wörtlichem Transkript.
- `AUDIO_FILTER`: `none`, `light`, `voice` oder `aggressive`.
- `API_TOKEN`: optionaler Bearer-Token für REST und Query-Token für WebSocket.
- `MAX_CONCURRENT`: parallele cohear-Prozesse. Bei einer GPU zunächst `1` lassen.

## REST-Test

```bash
curl -sS http://127.0.0.1:8080/v1/audio/transcriptions   -H "Authorization: Bearer $API_TOKEN"   -F "file=@audio.m4a"   -F "language=de"   -F "filter_profile=none"
```

## WebSocket

Binäre Bytes eines zusammenhängenden WebM-, OGG-, MP3- oder anderen FFmpeg-kompatiblen Streams senden. Anschließend als Text `stop` senden. Beispieladresse:

```text
ws://server:8080/v1/audio/stream?format=webm&language=de&filter=none&token=TOKEN
```

## Home Assistant / Wyoming

In Home Assistant eine Wyoming-Integration mit Host des RZ und Port `10300` hinzufügen. Wyoming liefert PCM-Chunks; der Gateway sammelt sie bis `audio-stop` und gibt danach `Transcript` zurück.

## Geräuschfilter

Standard ist `none`. Das ist absichtlich konservativ: aggressive Filter können Konsonanten und leise Sprache beschädigen und dadurch die Erkennung verschlechtern.

- `light`: Hochpass plus zurückhaltende FFmpeg-Rauschminderung.
- `voice`: Sprachbandbegrenzung plus stärkere Rauschminderung.
- `aggressive`: nur für deutlich verrauschte Tests.

Empfehlung: Original und gefilterte Variante mit denselben Aufnahmen benchmarken. Für Live-Mikrofone sind VAD und Endpointing meist wertvoller als pauschale starke Rauschunterdrückung. RNNoise oder DeepFilterNet sollten als eigener optionaler Vorprozessor ergänzt werden, nicht gleichzeitig mit bereits aktiver Client-Rauschunterdrückung.

## Sicherheit

REST standardmäßig nur an `127.0.0.1` binden oder über Traefik mit TLS und Auth veröffentlichen. Wyoming besitzt selbst keine Authentifizierung; Port 10300 nur im vertrauenswürdigen RZ-/Home-Assistant-Netz verfügbar machen. Modelle und Binary werden read-only eingebunden, der Container läuft ohne Root und mit `no-new-privileges`.
