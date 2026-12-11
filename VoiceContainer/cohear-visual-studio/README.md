# cohear Visual Studio / CMake Buildprojekt

Dieses Projekt bindet den Fork **lhol/cohear** als Unterprojekt ein und ist das einzige Build-Projekt für CMake/Visual Studio. Visual Studio 2022/2026 kann den Ordner direkt als CMake-Projekt öffnen. Es werden CPU-Builds sowie CUDA-13-Builds vorbereitet.

## Was bereits als Release verfügbar ist

Upstream stellt fertige CPU-Archive für Windows x64, Linux x64 und macOS ARM64 bereit. CUDA-Binaries werden derzeit nicht als Release-Asset angeboten und müssen mit dem CUDA-Preset selbst gebaut werden. Die Release-Binaries enthalten `cohear`, `cohear_server` und einen leeren Modellordner.

## Voraussetzungen

- Git
- CMake 3.25 oder neuer
- Windows: Visual Studio mit C++ Desktop Workload
- Linux: Ninja
- Linux: GCC 13 oder kompatibler Compiler
- CUDA-Build: CUDA Toolkit 13.x und ein kompatibler NVIDIA-Treiber
- x86-64 CPU: AVX2 und FMA
- Hugging Face CLI (`hf`) für den Modelldownload

## Quellcode holen

PowerShell:

```powershell
.\scripts\fetch-cohear.ps1
```

Linux:

```bash
./scripts/fetch-cohear.sh
```

Standardmäßig wird der Branch `master` des Forks `lhol/cohear` ausgecheckt. Ein anderer Ref und ein anderes Repository können als Parameter übergeben werden.

## Visual Studio

1. `Datei > Öffnen > Ordner` und diesen Projektordner auswählen.
2. Visual Studio erkennt `CMakePresets.json`.
3. Gewünschtes Preset auswählen, zum Beispiel `windows-x64-cpu` oder `windows-x64-cuda13`.
4. `Projekt > Cache konfigurieren` und danach `Erstellen > Alle erstellen`.

Die Programme liegen anschließend unter `out/build/<preset>/bin` oder in einem vom Upstream gesetzten Binärordner.

## Commandline-Builds

Windows CPU x64:

```powershell
cmake --preset windows-x64-cpu
cmake --build --preset windows-x64-cpu
```

Windows CUDA 13 x64:

```powershell
cmake --preset windows-x64-cuda13
cmake --build --preset windows-x64-cuda13
```

Linux CPU x64:

```bash
cmake --preset linux-x64-cpu
cmake --build --preset linux-x64-cpu
```

Linux CUDA 13 x64:

```bash
cmake --preset linux-x64-cuda13
cmake --build --preset linux-x64-cuda13
```

## Architekturen

Vorbereitet sind Windows x64/ARM64 und Linux x64/ARM64 für CPU. CUDA-Presets sind für Windows x64 und Linux x64 enthalten. Ein Build muss auf einer passenden nativen Toolchain oder in einer geeigneten Cross-Compile-Umgebung ausgeführt werden. Nicht jede Kombination ist vom Upstream als getestet ausgewiesen.

Die Vorgabe `CMAKE_CUDA_ARCHITECTURES` enthält mehrere NVIDIA-Generationen. Für kleinere Binaries und kürzere Builds sollte sie auf die Ziel-GPU begrenzt werden, beispielsweise `75` für eine RTX 2060:

```powershell
cmake --preset windows-x64-cuda13 -DCMAKE_CUDA_ARCHITECTURES=75
```

## Modelle herunterladen

Nano:

```powershell
.\scripts\download-model.ps1 nano
```

2B:

```powershell
.\scripts\download-model.ps1 2b
```

Linux entsprechend:

```bash
./scripts/download-model.sh nano
./scripts/download-model.sh 2b
```

Direkt mit `hf`:

```bash
hf download CohereLabs/cohere-transcribe-2.0-nano --local-dir models/cohere-transcribe-2.0-nano
hf download CohereLabs/cohere-transcribe-2.0 --local-dir models/cohere-transcribe-2.0
```

## CLI

```text
cohear [Optionen] audio.wav [weitere.wav ...]
```

Wichtige Parameter:

- `--model <Verzeichnis>`: Modellordner; Standard ist Nano
- `--language <Code>`: `ar de el en es fr it ja ko nl pl pt vi zh`; ohne Angabe automatische Erkennung
- `--clean`: bereinigtes statt wörtlichem Transkript
- `--int8`: 8-Bit-Gewichte für weniger Speicherbedarf
- `--cuda`: GPU verwenden; erfordert CUDA-Build
- `--threads <Anzahl>`: CPU-Workerthreads
- `--no-dither`: Dither deaktivieren
- `--tokens`: Token-IDs ausgeben
- `--words`: Wortzeitstempel ausgeben
- `--srt`: SRT-Untertitel ausgeben
- `--vtt`: WebVTT-Untertitel ausgeben
- `--timing`: Ladezeit, Laufzeit und Peak-Speicher auf stderr ausgeben

Beispiele:

```bash
cohear --model models/cohere-transcribe-2.0-nano --language de --clean --timing audio.wav
cohear --model models/cohere-transcribe-2.0 --language de --int8 --threads 8 audio.wav
cohear --model models/cohere-transcribe-2.0-nano --cuda --language de --words audio.wav
cohear --model models/cohere-transcribe-2.0 --cuda --int8 --srt audio.wav > audio.srt
```

Das CLI akzeptiert WAV-Dateien mit 8/16/24/32-Bit PCM sowie 32/64-Bit Float, unterschiedlichen Sample-Raten und mehreren Kanälen. Es mischt intern auf Mono und resampelt auf 16 kHz.

## Server

```bash
cohear_server --cuda --port 8080
```

Für alle Serverparameter:

```bash
cohear_server --help
```

## Hinweis zur Reproduzierbarkeit

Für reproduzierbare Produktionsbuilds sollte beim Fetch ein fixer Ref (Tag oder Commit) verwendet werden, statt `master`.

## GitHub Actions

`.github/workflows/build.yml` baut bei Push auf `main`/`master`, bei Pull Requests und manuell per `workflow_dispatch` folgende Artefakte:

- Windows x64 CPU
- Windows ARM64 CPU
- Linux x64 CPU
- Linux ARM64 CPU
- Windows x64 CUDA 13
- Linux x64 CUDA 13

Die CPU-Jobs verwenden GitHub-hosted x64- bzw. ARM64-Runner. Die CUDA-Jobs **kompilieren** gegen CUDA 13; sie führen keinen GPU-Inferenztest aus, weil dafür ein GPU-fähiger Runner nötig wäre. Die erzeugten `cohear`- und `cohear_server`-Binaries werden über `actions/upload-artifact` als Workflow-Artefakte bereitgestellt.

Hinweis: Upstream dokumentiert Windows x86-64, Linux x86-64 und macOS Apple Silicon als unterstützte Plattformen und CUDA unter Windows als getestet. Die zusätzlichen ARM64/Linux-CUDA-Builds dieses Wrapperprojekts sind daher Build-Ziele, keine Zusage des Upstream-Projekts zur Laufzeitunterstützung.

### Release-Assets

Der Workflow erzeugt absichtlich zunächst nur Actions-Artefakte. Damit kann ein Build erst validiert werden, bevor Binaries automatisch an ein GitHub Release angehängt werden. Ein separater Release-Workflow kann später auf Tags eingeschaltet werden.
