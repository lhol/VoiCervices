# Betrieb im Virtual RZ

## Zielbild

Für den Dauerbetrieb empfiehlt sich, nur den gewünschten Transkriptionsdienst zu starten. Das Benchmark-Verzeichnis dient der Evaluierung und startet die Varianten nacheinander. Die Modelle bleiben auf dem Host und werden read-only in die Container eingebunden.

Empfohlene Ablage im RZ:

    /opt/virtual-rz/stacks/ai/cohere-transcribe/

Wenn dein bestehendes Repository eine andere Stack-Struktur nutzt, kann das Verzeichnis entsprechend dort eingeordnet werden.

## 1. Voraussetzungen prüfen

Docker und Compose:

    docker --version
    docker compose version

CPU-Fähigkeiten für cohear prüfen:

    lscpu | grep -E 'Model name|avx2|fma'

cohear verlangt auf x86-64 AVX2 und FMA. Für den GPU-Betrieb muss der NVIDIA-Treiber auf dem Host funktionieren:

    nvidia-smi

Danach Docker-GPU-Zugriff prüfen:

    docker run --rm --gpus all nvidia/cuda:13.0.2-runtime-ubuntu24.04 nvidia-smi

## 2. Projekt installieren

Beispiel:

    sudo mkdir -p /opt/virtual-rz/stacks/ai
    sudo chown "$USER":"$USER" /opt/virtual-rz/stacks/ai
    cd /opt/virtual-rz/stacks/ai
    unzip cohere-transcribe-containers-rz.zip
    cd cohere-transcribe-containers

## 3. Konfiguration

Für cohear:

    cd cohear
    cp .env.example .env
    nano .env

Für die RTX 2060 ist CUDA Compute Capability 7.5 vorgesehen:

    CUDA_ARCHITECTURES=75

Beispiel für Nano in BF16:

    MODEL_SIZE=nano
    ACCURACY=maximum
    LANGUAGE=de
    GPU_PORT=8013
    CUDA_ARCHITECTURES=75

Für INT8:

    ACCURACY=fast

## 4. Modelle herunterladen

Das Download-Skript lädt die in MODEL_SIZE gewählte Variante:

    ./scripts/download-model.sh

Direkt mit Hugging Face CLI:

    hf download CohereLabs/cohere-transcribe-2.0-nano --local-dir models/cohere-transcribe-2.0-nano

oder:

    hf download CohereLabs/cohere-transcribe-2.0 --local-dir models/cohere-transcribe-2.0

Die Modelldaten gehören nicht ins Git-Repository.

## 5. cohear auf der GPU starten

    ./scripts/start-gpu.sh

Status prüfen:

    docker compose -f docker-compose.gpu.yml ps
    docker compose -f docker-compose.gpu.yml logs -f --tail=100 cohear-gpu

Healthcheck:

    curl --fail http://127.0.0.1:8013/health

Testtranskription:

    curl --fail --show-error -X POST http://127.0.0.1:8013/v1/audio/transcriptions -F "file=@/pfad/test.wav" -F "language=de"

## 6. CPU-Variante

    ./scripts/start.sh

Sie lauscht standardmäßig auf Port 8012. CPU und GPU sollten für einen normalen Produktivbetrieb nicht gleichzeitig gestartet werden, sofern beide nicht tatsächlich benötigt werden.

## 7. Benchmark

Der Benchmark benötigt eine WAV-Datei. Für einen gezielten CPU/GPU-Vergleich mit Nano:

    cd /opt/virtual-rz/stacks/ai/cohere-transcribe/cohere-transcribe-containers
    BACKENDS="cohear-cpu cohear-gpu" MODELS="nano" ACCURACIES="maximum fast" ITERATIONS=5 WARMUP=1 LANGUAGE=de ./benchmark/benchmark.sh /pfad/test.wav

Alle Varianten:

    BACKENDS="fast-cohere cohear-cpu cohear-gpu" MODELS="nano 2b" ACCURACIES="maximum balanced fast" ITERATIONS=5 WARMUP=1 LANGUAGE=de ./benchmark/benchmark.sh /pfad/test.wav

Ergebnisse landen unter benchmark/results als CSV und JSON.

### GPU-Messwerte

Während jedes cohear-gpu-Messlaufs fragt das Skript nvidia-smi auf dem Host periodisch ab. Einstellbar sind:

    GPU_INDEX=0
    GPU_SAMPLE_INTERVAL=0.2

Zusätzliche Ergebnisfelder:

- gpu_memory_peak_mib: höchste beobachtete gesamte GPU-Speicherbelegung während des Requests.
- gpu_memory_baseline_mib: erste Messung des Requests.
- gpu_memory_delta_mib: Peak minus Baseline. Das ist als Näherung für den zusätzlichen Speicher während der Transkription gedacht.
- gpu_util_peak_pct: höchste beobachtete GPU-Auslastung.

Wichtig: memory.used von nvidia-smi beschreibt die gesamte vom Gerät belegte Speichermenge durch aktive Kontexte. Bei anderer paralleler GPU-Nutzung ist das daher keine exakte, nur diesem Container zurechenbare VRAM-Messung. Für reproduzierbare Vergleiche sollte während des Benchmarks möglichst keine andere GPU-Last laufen.

## 8. Einbindung in das RZ

Für deinen Mail-zu-Transcription-Workflow würde ich den Dienst zunächst ausschließlich intern bereitstellen. Der Mail-Service kann direkt den internen HTTP-Endpunkt verwenden. Eine Veröffentlichung über Traefik ist für reine Backend-Kommunikation nicht nötig.

Wenn beide Services in demselben Docker-Netz betrieben werden, sollte später statt eines veröffentlichten Host-Ports der Compose-Service-Name verwendet werden. Das ist eine empfohlene RZ-Anpassung und nicht Voraussetzung des gelieferten Standalone-Pakets.

Für den Start nach einem Reboot ist in den Compose-Dateien restart: unless-stopped gesetzt. Docker selbst muss beim Boot aktiviert sein:

    systemctl is-enabled docker
    systemctl status docker --no-pager

## 9. Updates

Da die Images aus den Upstream-Repositories gebaut werden, sollte COHEAR_REF beziehungsweise FAST_COHERE_REF langfristig auf einen getesteten Commit oder Release festgesetzt werden, statt dauerhaft einem beweglichen Branch zu folgen. Nach einem bewusst geplanten Update:

    docker compose build --no-cache
    docker compose up -d

Danach den Benchmark erneut ausführen und Laufzeit, RTF, Transkript sowie Speicherwerte mit dem bisherigen Ergebnis vergleichen.

## 10. Empfohlener RZ-Ablauf

1. Nano BF16 auf CPU benchmarken.
2. Nano BF16 und INT8 auf RTX 2060 benchmarken.
3. 2B INT8 auf der RTX 2060 testen.
4. Qualität anhand mehrerer echter deutscher Sprachnachrichten vergleichen.
5. Danach das beste Profil als produktiven Mail-Transkriptionsdienst festlegen.
6. Den getesteten Upstream-Commit im Repo fixieren und die Benchmark-Ergebnisse als Entscheidungsnachweis archivieren.
