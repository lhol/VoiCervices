# Cohear Mail Transcriber

Kleiner .NET-8-Dienst für den Ablauf:

1. E-Mails per IMAP abrufen.
2. Audioanhänge sicher in ein Arbeitsverzeichnis schreiben.
3. Jeden Anhang mit dem lokalen `cohear`-Binary transkribieren.
4. Eine echte Antwortmail mit `In-Reply-To` und `References` erzeugen.
5. Transkripte in den Nachrichtentext und die Original-Audiodateien erneut als Anhänge aufnehmen.
6. Die Antwort über denselben Account per SMTP senden.

## Warum C#?

Das Projekt ist plattformübergreifend, lässt sich in Visual Studio öffnen und verwendet MailKit/MimeKit für IMAP, SMTP und MIME. Das cohear-Binary bleibt ein separater Prozess und kann unabhängig als CPU- oder CUDA-Version aktualisiert werden.

## Voraussetzungen

- .NET 8 Runtime oder Docker
- ein abrufbares IMAP-/SMTP-Konto
- `cohear` CPU- oder CUDA-Binary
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
- `COHEAR_BINARY`: Pfad zum Binary
- `COHEAR_MODEL_PATH`: Pfad zum Nano- oder 2B-Modell (z. B. `B:\dev\Cohere-models\cohere-transcribe-2.0-nano`)
- `COHEAR_LANGUAGE`: `de`, eine andere unterstützte Sprache oder `auto`
- `COHEAR_CLEAN`: bereinigtes statt wörtlichem Transkript
- `COHEAR_INT8`: INT8 aktivieren
- `COHEAR_CUDA`: GPU verwenden
- `COHEAR_THREADS`: CPU-Threads, `0` nutzt den cohear-Standard
- `RUN_ONCE`: einen einzigen Poll ausführen und beenden (wichtig für Windows Scheduled Task)
- `ONLY_UNREAD`: nur ungelesene Nachrichten untersuchen
- `AUDIO_EXTENSIONS`: erlaubte Dateiendungen
- `MAX_ATTACHMENT_MIB`: Größenlimit je Anhang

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

2. In `.env` lokale Pfade setzen, z. B.:

```text
COHEAR_BINARY=B:\dev\VoiceServer\VoiceContainer\cohear-visual-studio\out\build\windows-x64-cpu\bin\cohear.exe
COHEAR_MODEL_PATH=B:\dev\Cohere-models\cohere-transcribe-2.0-nano
WORK_DIR=B:\dev\VoiceServer\CohearMailTranscriber\data\work
STATE_FILE=B:\dev\VoiceServer\CohearMailTranscriber\data\state.json
```

3. Binary publishen:

```powershell
.\scripts\publish-windows-x64.ps1
```

4. Scheduled Task installieren:

```powershell
.\deploy\windows\install-scheduled-task.ps1 -EveryMinutes 20
```

Der Task ruft intern `scripts/run-transcriber.ps1` mit `RUN_ONCE=true` auf, damit jeder Lauf genau einen Poll ausführt.

Task entfernen:

```powershell
.\deploy\windows\remove-scheduled-task.ps1
```

Autostart-Doku (An/Aus, Test, Intervall): [deploy/windows/AUTOSTART.md](./deploy/windows/AUTOSTART.md)

## Docker im RZ

Die Compose-Datei bindet Binary und Modelle read-only ein. Passe in `.env` zusätzlich die Hostpfade an:

```bash
COHEAR_HOST_BINARY=/opt/virtual-rz/data/cohear/bin/cohear
COHEAR_HOST_MODELS=/opt/virtual-rz/data/cohear/models
```

Für CPU:

```bash
docker compose build
docker compose up -d
docker compose logs -f cohear-mail
```

Für GPU:

1. In `compose.yaml` `gpus: all` aktivieren.
2. `COHEAR_CUDA=true` setzen.
3. Ein CUDA-Binary nach `/opt/cohear/cohear` mounten.
4. Mit `docker compose up -d --build` neu starten.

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

## Antwort- und Zustandslogik

- Empfänger ist zuerst `Reply-To`, sonst `From`.
- Die Antwort erhält `In-Reply-To` und `References`.
- Nach erfolgreichem Versand setzt der Dienst `Answered` und `Seen`.
- `data/state.json` speichert `UIDVALIDITY:UID`, um doppelte Antworten nach Neustarts zu vermeiden.
- Der Header `X-Cohear-Transcriber: true` verhindert Schleifen.
- Nachrichten ohne passenden Audioanhang bleiben standardmäßig unberührt.

## Unterstützte Audioformate

cohear selbst liest WAV. Andere Erweiterungen sind zunächst in der Liste enthalten, funktionieren aber nur, wenn das verwendete cohear-Binary sie tatsächlich unterstützt oder vorgeschaltet konvertiert wird. Für einen garantiert funktionierenden Grundbetrieb setze:

```bash
AUDIO_EXTENSIONS=.wav
```

Eine spätere Erweiterung kann FFmpeg verwenden, um MP3, M4A, OGG und Opus vor cohear nach WAV zu konvertieren.

## Sicherheitshinweise

- Kein `ServerCertificateValidationCallback` und keine Abschaltung der TLS-Prüfung.
- Anhänge werden per Dateiname bereinigt und auf Größe sowie Endung geprüft.
- Der Container läuft ohne Root, ohne Linux-Capabilities und mit read-only Modell-/Binary-Mounts.
- Beginne mit einem eigenen Funktionspostfach und `MAX_MESSAGES_PER_RUN=1`.
- Prüfe beim Provider, ob SMTP-Absender, Benutzername und `MAIL_FROM` identisch sein müssen.

## Funktionstest

1. Dienst mit `ONLY_UNREAD=true` und `MAX_MESSAGES_PER_RUN=1` starten.
2. Von einem zweiten Konto eine Mail mit kleiner WAV-Datei senden.
3. Log beobachten.
4. Prüfen, ob die Antwort im selben Thread eintrifft, Transkript enthält und die Originaldatei angehängt ist.
5. Dienst neu starten und sicherstellen, dass keine zweite Antwort versendet wird.
