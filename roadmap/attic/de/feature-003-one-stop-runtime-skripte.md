# Feature 003 - One-Stop-Runtime-Skripte (ENV + Start + optionaler Model-Download)

## Ziel

One-Stop-Skripte bereitstellen, die ENV-Dateien erzeugen und das gewählte Image auf Docker, Docker SBX, OpenShell oder Podman starten, inklusive Model-Download bei gemappten Modellen.

## Umfang

- Interaktiver und nicht-interaktiver Skriptmodus.
- Runtime-Backends:
  - Docker
  - Docker SBX
  - OpenShell
  - Podman
- Automatische ENV-Erzeugung aus Templates/Profilen.
- Optionales Model-Bootstrapping, wenn das gewählte Image gemappte Modelle erwartet.

## Umsetzungsplan

1. Runtime-Abstraktionsvertrag definieren:
   - gemeinsame Kommandos: `check`, `prepare`, `run`, `logs`, `stop`
2. Gemeinsames Konfigurationsschema erstellen:
   - Profil-Datei (JSON/YAML/ENV-basiert)
   - `.env`-Erzeugung mit Validierung
3. Skripte umsetzen:
   - `scripts/run-one-stop-linux.sh`
   - `scripts/run-one-stop-macos.sh`
   - `scripts/run-one-stop-windows.ps1`
4. Model-Resolver/Downloader ergänzen:
   - `nano|2b|both` auflösen
   - Checksummen validieren
   - überspringen, wenn lokales Mapping bereits gültig
5. Startdiagnostik ergänzen:
   - Preflight-Prüfungen (Engine-Verfügbarkeit, GPU-Verfügbarkeit, Pfadrechte)
   - klare Fehlertexte und Abhilfehinweise

## Lieferobjekte

- One-Stop-Runtime-Skripte für alle drei OS-Familien.
- ENV-Generator mit Profil-Presets (dev/test/prod Beispiele).
- Model-Bootstrap-Helfer und Cache-Strategie.
- Operator-Quickstart.

## Abnahmekriterien

- Ein frisches System kann mit einem Kommando eine funktionierende `.env` erzeugen und die gewünschte Runtime starten.
- Gemappte-Model-Szenarien laden fehlende Modelle automatisch nach.
- Logs können über dieselbe Skriptfamilie gestreamt werden.
