# Cohere Transcribe 2.0: zwei Docker-Backends

Dieses Paket enthält getrennte Compose-Projekte für:

1. `fast-cohere-transcribe`: CPU-optimiertes Upstream-Projekt mit REST-Wrapper.
2. `cohear`: C++-Backend für CPU oder NVIDIA-GPU mit REST-Wrapper.

Die Modellgewichte sind nicht enthalten. Jedes Projekt besitzt `scripts/download-model.sh` und dokumentiert zusätzlich direkte curl-Befehle.

## ENV-Konzept

- `MODEL_SIZE=nano|2b`
- `ACCURACY=balanced|maximum|fast`
- `LANGUAGE=de` (leer = automatische Erkennung, soweit das Backend sie unterstützt)
- `CPU_THREADS=8`

Die Bedeutung von `ACCURACY` ist backendabhängig und wird in der jeweiligen README erklärt. `maximum` bevorzugt die Referenz-/BF16-Variante, `balanced` die optimierte Standardvariante, `fast` die speichersparende bzw. INT8-Variante.

## Start

```bash
cd fast-cohere-transcribe
cp .env.example .env
./scripts/download-model.sh
./scripts/start.sh
```

oder:

```bash
cd cohear
cp .env.example .env
./scripts/download-model.sh
./scripts/start.sh
```

Beide Wrapper stellen `POST /v1/audio/transcriptions` bereit.

## GPU und Benchmark

`cohear/Dockerfile.cuda` und `cohear/docker-compose.gpu.yml` ergänzen einen NVIDIA-CUDA-Container. `benchmark/benchmark.sh` vergleicht die beiden Backends, CPU/GPU, Nano/2B und die gewählten Genauigkeitsprofile. Details stehen in `benchmark/README.md`.

## Lokale Image-Build-Skripte (F002)

Unter `scripts/` liegen drei gleich aufgebaute Build-Skripte:

- `scripts/image-build-linux.sh`
- `scripts/image-build-macos.sh`
- `scripts/image-build-windows.ps1`

Gemeinsame Kernparameter:

- `image-kind`: `base|api` (default: `base`)
- `model-set`: `mapped|nano|2b|both`
- `compute-mode`: `cpu|cpu-gpu`
- `image-version`: SemVer (`major.minor.patch`)
- `image-repository`: Ziel-Repository

Die Skripte erzeugen zusätzlich ein Build-Metadaten-Artifact unter:

`dist/<model-set>-<compute-mode>-v<image-version>/build-metadata.json`

Beispiel (Linux/macOS):

```bash
./scripts/image-build-linux.sh \
  --image-kind base \
  --model-set mapped \
  --compute-mode cpu \
  --image-version 0.1.0 \
  --dry-run
```

Beispiel (Windows PowerShell):

```powershell
.\scripts\image-build-windows.ps1 `
  -ImageKind base `
  -ModelSet mapped `
  -ComputeMode cpu `
  -ImageVersion 0.1.0 `
  -DryRun
```

Vollständige Build-/Workflow-Nutzung steht in [BUILDING-IMAGES.md](./BUILDING-IMAGES.md).

## Virtual-RZ-Betrieb und GPU-Benchmark

Eine konkrete Installations- und Betriebsanleitung befindet sich in `RZ-BETRIEB.md`.
Der Benchmark erfasst bei `cohear-gpu` zusätzlich Peak-VRAM, VRAM-Baseline, Differenz und Peak-GPU-Auslastung über `nvidia-smi` auf dem Host.
