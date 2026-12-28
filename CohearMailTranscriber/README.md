# Cohear Mail Transcriber

Kleiner .NET-8-Dienst für den Ablauf:

1. E-Mails per IMAP abrufen.
2. Audioanhänge sicher in ein Arbeitsverzeichnis schreiben.
3. Audioanhänge (`.wav`, `.mp3`, `.m4a`, `.flac`, `.ogg`, `.opus`, `.aac`, `.wma`) per `ffmpeg` auf WAV (16-bit mono, 16 kHz) normalisieren.
4. Jeden normalisierten Anhang mit dem lokalen `cohear`-Binary transkribieren.
5. Eine echte Antwortmail mit `In-Reply-To` und `References` erzeugen.
6. Transkripte in den Nachrichtentext und die Original-Audiodateien erneut als Anhänge aufnehmen.
7. Die Antwort über denselben Account per SMTP senden.

## Warum C#?

Das Projekt ist plattformübergreifend, lässt sich in Visual Studio öffnen und verwendet MailKit/MimeKit für IMAP, SMTP und MIME. Das cohear-Binary bleibt ein separater Prozess und kann unabhängig als CPU- oder CUDA-Version aktualisiert werden.

## Voraussetzungen

- .NET 8 Runtime oder Docker
- ein abrufbares IMAP-/SMTP-Konto
- `cohear` CPU- oder CUDA-Binary
- `ffmpeg` Binary für Audio-Normalisierung
- Cohere-Transcribe-Modell, zum Beispiel `models/cohere-transcribe-2.0-nano`
- Für CUDA: NVIDIA-Treiber und ein mit CUDA gebautes cohear-Binary

## Konfiguration

```bash
cp .env.example .env
chmod 600 .env
```

Wichtige Variablen:

- `IMAP_*`, `SMTP_*`: Server, Ports und TLS-Modus (`SslOnConnect`, `StartTls`, `Auto`)
- `MAIL_USERNAME`, `MAIL_PASSWORD`: derselbe Account für Abruf und Versand
- `MAIL_FROM`: muss beim Provider als erlaubte Absenderadresse gelten
- `ALLOWED_SENDER_LIST`: optionales Komma-/Semikolon-getrenntes Whitelist für die FROM-Adresse
- `KEYWORD`: optionales Prefix für den Betreff
- `RETURN_TO`: `From`, `ReplyTo` oder `Address`/`Static`
- `RETURN_TO_ADDRESS`: statische Zieladresse, wenn `RETURN_TO=Address` verwendet wird
- `COHEAR_BINARY_WINDOWS`, `COHEAR_BINARY_LINUX`: OS-spezifische Binary-Pfade
- `COHEAR_MODEL_PATH_WINDOWS`, `COHEAR_MODEL_PATH_LINUX`: OS-spezifische Modellpfade
- `FFMPEG_BINARY_WINDOWS`, `FFMPEG_BINARY_LINUX`: OS-spezifische ffmpeg-Pfade
- `WORK_DIR_WINDOWS`, `WORK_DIR_LINUX`: OS-spezifische Arbeitsverzeichnisse
- `STATE_FILE_WINDOWS`, `STATE_FILE_LINUX`: OS-spezifische State-Dateien
- `BASEDIR`: Basisverzeichnis für Publish/Compose/Skripte (wird von den Install-Skripten und `PreparePortable` gesetzt)
- `COHEAR_LANGUAGE`: `de`, eine andere unterstützte Sprache oder `auto`
- `COHEAR_CLEAN`: bereinigtes statt wörtlichem Transkript
- `COHEAR_INT8`: INT8 aktivieren
- `COHEAR_CUDA`: GPU verwenden
- `COHEAR_THREADS`: CPU-Threads, `0` nutzt den cohear-Standard
- `NORMALIZE_SAMPLE_RATE`: Zielrate für ffmpeg-Normalisierung (Default `16000`)
- `NORMALIZE_EXTENSIONS`: Dateiendungen, die vor cohear normalisiert werden (Default `.wav,.mp3,.m4a,.flac,.ogg,.opus,.aac,.wma`)
- Laufmodus wird als Kommandozeilenargument gesteuert: `--mode daemon` (Default), `--mode once` oder `--mode admin`
- `ONLY_UNREAD`: nur ungelesene Nachrichten untersuchen
- `AUDIO_EXTENSIONS`: erlaubte Dateiendungen
- `MAX_ATTACHMENT_MIB`: Größenlimit je Anhang

## Lokale Administration

Die Windows-Installation erzeugt zusätzlich `RunAdmin.ps1`. Starten Sie die Datei oder führen Sie aus:

```powershell
CohearMailTranscriber.exe --mode admin --admin-port 5080
```

Dann ist das Frontend unter `http://127.0.0.1:5080/` erreichbar. Der Verwaltungsserver bindet ausschließlich auf localhost. Dort können Haupt- und Sicherheitsparameter bearbeitet, das entschlüsselte Mail-Passwort eingesehen und ein neuer RSA-Schlüssel erzeugt werden.

Das Programm erkennt automatisch, ob es auf Windows oder Linux läuft, und verwendet dann die passenden `*_WINDOWS` bzw. `*_LINUX` Werte.

Das Passwort sollte im RZ nicht eingecheckt werden. Setze die `.env` auf Modus 600 oder erzeuge sie aus deinem bestehenden SOPS/OpenBao-Workflow.

## Lokal starten

```bash
dotnet restore src/CohearMailTranscriber/CohearMailTranscriber.csproj
dotnet run --project src/CohearMailTranscriber/CohearMailTranscriber.csproj
```

Standardmäßig pollt der Dienst alle 20 Minuten (`POLL_SECONDS=1200`).

## Windows lokal mit Task Scheduler (alle 20 Minuten)

1. Konfiguration vorbereiten:

```powershell
Copy-Item .env.example .env
```

2. In `.env` lokale Windows-Pfade setzen, z. B.:

```text
COHEAR_BINARY_WINDOWS=B:\dev\VoiceServer\VoiceContainer\cohear-visual-studio\out\build\windows-x64-cpu\bin\cohear.exe
COHEAR_MODEL_PATH_WINDOWS=B:\dev\Cohere-models\cohere-transcribe-2.0-nano
FFMPEG_BINARY_WINDOWS=B:\dev\VoiceServer\CohearMailTranscriber\tools\ffmpeg\win-x64\ffmpeg.exe
WORK_DIR_WINDOWS=B:\dev\VoiceServer\CohearMailTranscriber\data\work
STATE_FILE_WINDOWS=B:\dev\VoiceServer\CohearMailTranscriber\data\state.json
```

3. Binary publishen:

```powershell
.\scripts\publish-windows-x64.ps1
```

4. Scheduled Task installieren:

```powershell
.\deploy\windows\install-scheduled-task.ps1 -EveryMinutes 20
```

Der Task ruft intern `scripts/run-transcriber.ps1` mit `-Mode once` auf, damit jeder Lauf genau einen Poll ausführt.

Task entfernen:

```powershell
.\deploy\windows\remove-scheduled-task.ps1
```

Autostart-Doku (An/Aus, Test, Intervall): [deploy/windows/AUTOSTART.md](./deploy/windows/AUTOSTART.md)

Optional ffmpeg lokal ablegen:

```powershell
.\scripts\setup-ffmpeg-windows.ps1
```

## Docker im RZ

Die Compose-Datei bindet Binary und Modelle read-only ein. Passe in `.env` zusätzlich die Hostpfade an:

```bash
COHEAR_HOST_BINARY=/opt/virtual-rz/data/cohear/bin/cohear
COHEAR_HOST_MODELS=/opt/virtual-rz/data/cohear/models
```

Für manuelle Release-Image-Builds (lokale Skripte + GitHub Actions) siehe
[BUILDING-IMAGES.md](./BUILDING-IMAGES.md).

Für CPU:

```bash
docker compose build
docker compose up -d
docker compose logs -f cohear-mail
```

Für GPU:

1. `COHEAR_CUDA=true` setzen.
2. Ein CUDA-Binary nach `/opt/cohear/cohear` mounten.
3. Mit `docker compose -f compose.yaml -f compose.gpu.yaml up -d --build` neu starten.

Die Installer-Skripte `RunDocker.ps1` und `RunDocker.sh` lesen `COHEAR_CUDA` aus der ENV und wählen automatisch:

- CPU: `compose.yaml`
- GPU: `compose.yaml + compose.gpu.yaml`

Zusätzlich wird ein Docker-Log-Stream im Work-Verzeichnis geschrieben:

- Windows: `%LOCALAPPDATA%\CohearMailTransfer\work\cohear-mail-docker.log`
- Linux: `~/.config/CohearMailTransfer/work/cohear-mail-docker.log`

## One-stop Runtime Scripts (Feature 003 start)

Erste Umsetzung für die Feature-003-Laufzeitsteuerung:

- Linux: `scripts/run-one-stop-linux.sh`
- macOS: `scripts/run-one-stop-macos.sh`
- Windows: `scripts/run-one-stop-windows.ps1` (ruft die Bash-Variante auf)

Gemeinsamer Befehlsvertrag:

- `check`
- `prepare`
- `run`
- `status`
- `logs`
- `stop`

Unterstützte Backends:

- `docker`
- `docker-sbx`
- `openshell`
- `podman`

Hinweis zu `docker-sbx`:

- Setze `DOCKER_SBX_CONTEXT=<context-name>` oder `DOCKER_SBX_HOST=<docker-host-url>`
  in deiner Shell oder im Profil (`scripts/runtime/profiles/*.env`).
- Bei `docker-sbx` prüft `check` explizit die Erreichbarkeit des konfigurierten Contexts/Hosts.

Beispiele:

```bash
./scripts/run-one-stop-linux.sh --command prepare --runtime docker --profile dev
./scripts/run-one-stop-linux.sh --command run --runtime docker --profile dev
./scripts/run-one-stop-linux.sh --command status --runtime docker
./scripts/run-one-stop-linux.sh --command logs --runtime docker
./scripts/run-one-stop-linux.sh --command stop --runtime docker
```

Profile-Presets liegen unter `scripts/runtime/profiles/` (`dev`, `test`, `prod`).
Die Skripte generieren standardmäßig `.env.one-stop` aus `.env.example` und
überschreiben nur profil-/laufzeitspezifische Werte.

## Systemd-Betrieb ohne Docker

```bash
./scripts/publish-linux-x64.sh
sudo useradd --system --home /var/lib/cohear-mail --shell /usr/sbin/nologin cohear-mail
sudo install -d -o cohear-mail -g cohear-mail /opt/cohear-mail-transcriber /var/lib/cohear-mail
sudo cp -a publish/linux-x64/. /opt/cohear-mail-transcriber/
sudo cp .env.example /etc/cohear-mail-transcriber.env
sudo chmod 600 /etc/cohear-mail-transcriber.env
sudo cp deploy/systemd/cohear-mail-transcriber.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now cohear-mail-transcriber
journalctl -u cohear-mail-transcriber -f
```

Linux-Playbook (Ubuntu 24.04): [deploy/linux/PLAYBOOK-ubuntu-24.04.md](./deploy/linux/PLAYBOOK-ubuntu-24.04.md)

## Protokollierung

Alle Konsolen- und Fehlerausgaben werden zusätzlich timestampiert in `cohear-mail.log` unter `WORK_DIR_WINDOWS` beziehungsweise `WORK_DIR_LINUX` geschrieben.
Unter Windows ist die Datei damit beispielsweise unter `%LOCALAPPDATA%\CohearMailTransfer\work\cohear-mail.log` verfügbar.
Die Standardausgabe des Dienstes bleibt unverändert.

## Antwort- und Zustandslogik

- Empfänger ist zuerst `Reply-To`, sonst `From`.
- Die Antwort erhält `In-Reply-To` und `References`.
- Nach erfolgreichem Versand setzt `ORIGINAL_MAIL_ACTION=read` die Originalmail auf `Answered` und `Seen`.
- Mit `ORIGINAL_MAIL_ACTION=delete` wird die Originalmail erst nach erfolgreichem SMTP-Versand gelöscht und expungiert.
- `data/state.json` speichert `UIDVALIDITY:UID`, um doppelte Antworten nach Neustarts zu vermeiden.
- Der Header `X-Cohear-Transcriber: true` verhindert Schleifen.
- Nachrichten ohne passenden Audioanhang bleiben standardmäßig unberührt.

## Audio-Normalisierung (ffmpeg)

Laut `5z3f/cohear` akzeptiert cohear WAV in mehreren Encodings (PCM 8/16/24/32 Bit sowie Float 32/64) und mischt/resampelt intern auf mono 16 kHz. Damit Anhänge aus E-Mails stabil funktionieren, normalisiert dieser Dienst alle aktivierten Formate (`AUDIO_EXTENSIONS`, default `.wav,.mp3,.m4a,.flac,.ogg,.opus,.aac,.wma`) vor der Transkription auf:

- WAV (`pcm_s16le`)
- mono (`-ac 1`)
- 16 kHz (`-ar 16000`)

Damit entspricht das Eingangsformat stabil dem erwarteten WAV-Workflow.

## Sicherheitshinweise

- Kein `ServerCertificateValidationCallback` und keine Abschaltung der TLS-Prüfung.
- Anhänge werden per Dateiname bereinigt und auf Größe sowie Endung geprüft.
- Der Container läuft ohne Root, ohne Linux-Capabilities und mit read-only Modell-/Binary-Mounts.
- Beginne mit einem eigenen Funktionspostfach und `MAX_MESSAGES_PER_RUN=1`.
- Prüfe beim Provider, ob SMTP-Absender, Benutzername und `MAIL_FROM` identisch sein müssen.

## Laufmodus und Zeitsteuerung

- `--mode once`: genau einen Poll ausführen und beenden.
- `--mode daemon`: dauerhaft laufen und alle `POLL_MINUTES` (Default `23`) prüfen. Dies ist der Default.
- `SCHEDULE_DAYS=Mon-Fri,Sat`, `SCHEDULE_WEEKDAY_START=05:00`, `SCHEDULE_WEEKDAY_END=22:00`,
  `SCHEDULE_SATURDAY_START=05:00` und `SCHEDULE_SATURDAY_END=17:00` begrenzen Dauerläufe auf das konfigurierte Zeitfenster.

## Sicherheits-ENV und RSA-Entschlüsselung

Secrets werden optional in einer gesonderten, klar als sicherheitskritisch benannten Datei gehalten:

```bash
COHEAR_SECURITY_ENV_FILE=/home/user/.config/CohearMailTransfer/CohearMailTransfer.security.env
COHEAR_SECURITY_PRIVATE_KEY_PATH=/home/user/.config/CohearMailTransfer/private-key.pem
```

Die Datei darf Einträge wie `MAIL_PASSWORD=RSA4096:<Base64-Chiffretext>` enthalten. Der Dienst entschlüsselt sie mit RSA-OAEP/SHA-256.
Ist `COHEAR_SECURITY_PRIVATE_KEY_PATH` leer, werden die Werte in `COHEAR_SECURITY_ENV_FILE` unverändert gelesen.
Der Installer legt zusätzlich den Public Key (`private-key-public.pem`) im Installordner ab.

Secrets können später ohne Neuinstallation über Hilfsskripte rotiert werden:

```bash
~/.config/CohearMailTransfer/rotate-secrets.sh
```

```powershell
%LOCALAPPDATA%\CohearMailTransfer\rotate-secrets.ps1
```

## .NET-8-Runtime

- Der Windows-Installer prüft `Microsoft.NETCore.App 8.x` und installiert die .NET-8-Runtime über winget oder den offiziellen dotnet-Installer.
- Der Linux-Installer prüft die vorhandene dotnet-Installation und installiert bei Bedarf die .NET-8-Runtime unter `~/.dotnet`.
- Für Docker enthält das Container-Image bereits `mcr.microsoft.com/dotnet/runtime:8.0`; Docker-Betrieb benötigt keine separate Host-.NET-Runtime.
- Die Update-Skripte unterstützen `dotnet` als getrennte Komponente.

## Cohear, ffmpeg, CUDA/NVVM und Modelle

- Das Cohear-Projekt [cohear-visual-studio](/b/dev/VoiceServer/VoiceContainer/cohear-visual-studio) enthält wiederverwendbare Build-Skripte für CPU und CUDA.
- Die Installer prüfen bzw. bauen Cohear für die Zielarchitektur und legen `cohear` beziehungsweise `cohear.exe` in den Run-Ordner der Installation.
- ffmpeg wird zuerst lokal/systemweit gesucht, danach in den Run-Ordner heruntergeladen.
- Fehlende Modelle werden mit dem Hugging-Face-CLI in den exakt von Cohear verwendeten Modellordner geladen.
- Installer suchen bekannte lokale Ordner und den Hugging-Face-Cache. Bei Fund wird link/copy abgefragt.
- Wenn keine Daten gefunden werden, fragen die Installer nach einem optionalen zentralen Modellordner und verlinken den lokalen Modellordner darauf.
- Das generierte `update-dependencies`-Script aktualisiert wahlweise Cohear, ffmpeg, CUDA/NVVM oder das Modell:

```bash
~/.config/CohearMailTransfer/update-dependencies.sh all
~/.config/CohearMailTransfer/update-dependencies.sh cohear cpu
~/.config/CohearMailTransfer/update-dependencies.sh ffmpeg
~/.config/CohearMailTransfer/update-dependencies.sh nvvm
~/.config/CohearMailTransfer/update-dependencies.sh model nano
```

Auf Windows:

```powershell
.\update-dependencies.ps1 -Component all
.\update-dependencies.ps1 -Component cohear -CohearVariant cpu
.\update-dependencies.ps1 -Component ffmpeg
.\update-dependencies.ps1 -Component nvvm
.\update-dependencies.ps1 -Component model -Model nano
.\update-dependencies.ps1 -Component nssm
```

Der Updater `nssm` prüft/installiert NSSM aus dem Installationsordner oder aktualisiert die lokale Kopie über den NSSM-Download.

## Linux-Installer

```bash
chmod +x deploy/linux/install-cohear-mail-transcriber.sh
./deploy/linux/install-cohear-mail-transcriber.sh
```

Der Installer fragt Secrets, Pfade, Intervall und Zeitfenster ab. Er erzeugt einen RSA-4096-Schlüssel, verschlüsselt `MAIL_PASSWORD`,
legt die minimal berechtigten ENV-Dateien unter `~/.config/CohearMailTransfer` ab und kann Docker, systemd oder Cron installieren.
Die erzeugten Skripte starten bzw. verwalten die gewählte Konfiguration.

## Windows-Installer

```powershell
powershell -ExecutionPolicy Bypass -File .\deploy\windows\install-cohear-mail-transcriber.ps1
```

Der Installer legt Dateien standardmäßig unter `%LOCALAPPDATA%\CohearMailTransfer` ab und unterstützt Windows Scheduled Task,
Windows Service über NSSM und einen Windows-Autostarteintrag. Anschließend werden die genannten `Run.ps1`-, `Stop.ps1`- und Verwaltungs-Skripte erzeugt.
Beim Windows-Service kann `current` (Standard, angemeldeter Benutzer), `local-system` oder `custom` gewählt werden.
Bei `current` beziehungsweise `custom` wird das Passwort einmalig abgefragt und nicht in einem Skript gespeichert.

Im Windows-Installationsordner werden immer zusätzlich erzeugt:

- `Run.ps1`, `Stop.ps1`: direkter Daemon-Lauf bzw. Stoppen aktiver Daemon-Varianten
- `RunOneTime.ps1`: genau einen Poll im Once-Modus
- `InstallService.ps1`, `RemoveService.ps1`: NSSM-Windows-Service
- `InstallTask.ps1`, `RemoveTask.ps1`: Scheduled Task im Daemon-Modus
- `InstallTasksTimed.ps1`, `RemoveTasksTimed.ps1`: zeitgesteuerte Scheduled Tasks im Once-Modus
- `RunDocker.ps1`, `RemoveDocker.ps1`: Docker starten/entfernen
- `PreparePortable.ps1`: nach Entpacken auf neuem Rechner Pfade/Secrets/Runtime prüfen und nachführen
- `rotate-secrets.ps1`: Secret-Rotation
- `update-dependencies.ps1`: Komponenten-Updates einschließlich `nssm`

Zur Portabilität werden die App-Binaries unter `run/app` im Installationsordner abgelegt (`windows-x64` und `linux-x64`) und die erzeugten Startskripte nutzen diese lokalen Pfade.

Für Linux werden erzeugt:

- `Run.sh`, `Stop.sh`, `RunOneTime.sh`
- `InstallSystemD.sh`, `RemoveSystemD.sh`
- `RunDocker.sh`, `RemoveDocker.sh`
- `CreateBatchJobs.sh`, `DeleteBatchJobs.sh`
- `PreparePortable.sh`

Für systemd fragt der Linux-Installer ebenfalls einen Benutzer ab (Standard: aktueller Benutzer); dieser wird als `User=` in der Unit gesetzt.

## Funktionstest

1. Dienst mit `ONLY_UNREAD=true` und `MAX_MESSAGES_PER_RUN=1` starten.
2. Von einem zweiten Konto eine Mail mit kleiner WAV-Datei senden.
3. Log beobachten.
4. Prüfen, ob die Antwort im selben Thread eintrifft, Transkript enthält und die Originaldatei angehängt ist.
5. Dienst neu starten und sicherstellen, dass keine zweite Antwort versendet wird.
