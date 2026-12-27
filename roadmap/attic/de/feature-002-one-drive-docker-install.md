# Feature 002 - One-Drive-Docker-Install (Multi-Image + Registry-ready)

## Ziel

Eine einheitliche Build/Release-Pipeline plus lokale Skripte bereitstellen, die Container-Images für alle geforderten Modell-/Compute-Kombinationen erzeugen und in ein offenes Registry publiziert werden können.

## Geforderte Ergebnisse

- GitHub-Actions-Job(s) für Matrix-Builds.
- Lokale Skripte für Linux/Windows/macOS mit identischen Optionen.
- Image-Varianten:
  - Modell-Set: `none(mapped)`, `nano`, `2b`, `both`
  - Compute-Set: `cpu`, `cpu-gpu`
- Eine autoritative ENV-Referenzdatei mit Beispielen.
- Eingebettete Lizenzinformationen in Images und Release-Artefakten.

## Umsetzungsplan

1. Einheitliche Namens-/Tagging-Konvention für Images definieren.
2. Build-Matrix-Schema festlegen (`model_set x compute_mode x platform`).
3. Lokale Paritätsskripte umsetzen:
   - `scripts/image-build-linux.sh`
   - `scripts/image-build-macos.sh`
   - `scripts/image-build-windows.ps1`
4. GitHub-Workflow-Matrix mit Caching + Provenance/SBOM-Metadaten umsetzen.
5. Lizenzpaket pro Image ergänzen:
   - App-Lizenz (MIT-Ziel)
   - Third-Party-NOTICE-Bundle
   - Model-Lizenzhinweise
6. Registry-Publish-Plan ergänzen:
   - öffentliche Registry-Ziele
   - Authentifizierung + Signierung
   - immutable Tags + Release-Tags

## Design-Hinweise

- `none(mapped)`-Images müssen ohne gebündelte Modellgewichte laufen und explizites Model-Volume-Mapping verlangen.
- `both`-Images dürfen beide Modellfamilien nur enthalten, wenn Redistribution-Bedingungen das erlauben; sonst Pull-on-first-run vorsehen.
- `cpu-gpu`-Varianten müssen Host-Anforderungen klar ausweisen (NVIDIA Runtime/Toolkit).

## Lieferobjekte

- CI-Workflow(s) für Matrix-Build + optionalen Publish.
- Cross-Platform-Lokalskripte mit identischen Flags.
- ENV-Referenzdokument mit vollständigen Keys und Beispielen.
- Lizenz-/Attributionsartefakte im Container-Dateisystem und in Release-Dokumentation.

## Abnahmekriterien

- Jeder unterstützte Host kann dieselben Image-Varianten lokal bauen.
- CI kann alle Varianten deterministisch reproduzieren.
- Images sind mit korrekten Lizenzmetadaten in ein öffentliches Registry veröffentlichbar.
