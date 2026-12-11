# Container- und Modell-Benchmark

Das Skript startet nacheinander `fast-cohere-transcribe`, `cohear` auf CPU und `cohear` auf CUDA. Für jede Kombination aus Backend, Modell und Genauigkeit führt es Warm-up- und Messläufe aus. Ergebnisse werden als CSV und JSON unter `benchmark/results/` gespeichert.

## Voraussetzungen

- Docker Engine mit Compose-Plugin
- Für GPU: NVIDIA-Treiber und NVIDIA Container Toolkit
- Modelle wurden in den jeweiligen `models/`-Ordner geladen
- Testdatei ist WAV

## Vollständiger Lauf

```bash
./benchmark/benchmark.sh /pfad/test.wav
```

## Auf RTX 2060 sinnvoller Start

```bash
BACKENDS="cohear-cpu cohear-gpu" \
MODELS="nano" \
ACCURACIES="maximum fast" \
ITERATIONS=5 \
./benchmark/benchmark.sh /pfad/test.wav
```

Das 2B-Modell in BF16 benötigt laut cohear-Dokumentation mehr als 4 GB GPU-Speicher. Für Karten mit 6 GB kann es funktionieren; bei knappen Ressourcen zuerst `ACCURACIES=fast` testen.
