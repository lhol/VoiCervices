# cohear build matrix

Build-Orchestrierung für `..\cohear-visual-studio` mit folgenden Zielen:

- Windows x64 CPU (lokal)
- Windows x64 CUDA 13 (lokal)
- Linux x64 CPU (Docker oder lokal)
- Linux x64 CUDA 13 (Docker oder lokal)

## Voraussetzungen

- Basisprojekt: [VoiceContainer/cohear-visual-studio](../cohear-visual-studio)
- Für Windows-Builds lokal: Visual Studio C++ Build Tools, CMake, Ninja
- Für Linux-Builds in Docker: Docker Desktop
- Für Linux CUDA in Docker: CUDA-fähiges Docker-Setup (nur zum Kompilieren, kein Runtime-Test)

Vor dem ersten Build:

```powershell
cd ..\cohear-visual-studio
.\scripts\fetch-cohear.ps1
cd ..\cohear-build-matrix
```

## Nutzung

PowerShell aus diesem Ordner:

```powershell
.\scripts\build-cohear.ps1
```

Wichtige Optionen:

- `-SourceRoot` Pfad zu `cohear-visual-studio`
- `-OutputRoot` Ausgabeordner für verpackte Binaries
- `-BuildWindowsCpu $true/$false`
- `-BuildWindowsCuda $true/$false`
- `-BuildLinuxCpu $true/$false`
- `-BuildLinuxCuda $true/$false`
- `-LinuxBuildMode Docker|Local`

Beispiel nur Windows CPU + CUDA lokal:

```powershell
.\scripts\build-cohear.ps1 -BuildLinuxCpu $false -BuildLinuxCuda $false
```

Beispiel Linux-Builds per Docker:

```powershell
.\scripts\build-cohear.ps1 -BuildWindowsCpu $false -BuildWindowsCuda $false -LinuxBuildMode Docker
```

## Ausgabe

Artefakte liegen unter:

- `out/windows-x64-cpu`
- `out/windows-x64-cuda13`
- `out/linux-x64-cpu`
- `out/linux-x64-cuda13`

Je Ziel werden `cohear` und `cohear_server` kopiert.
