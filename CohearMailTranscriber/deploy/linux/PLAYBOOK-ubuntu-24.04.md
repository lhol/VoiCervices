# Linux Deployment Playbook (Ubuntu 24.04)

Dieses Playbook beschreibt den Betrieb des gemeinsamen Projekts `CohearMailTranscriber` als systemd-Service auf Linux.

## 1) Voraussetzungen

- Ubuntu 24.04
- sudo-Rechte
- Netzwerkkonnektivität zu IMAP/SMTP
- Linux-`cohear`-Binary
- Modellordner, z. B. `/opt/cohear/models/cohere-transcribe-2.0-nano`
- .NET 8 Runtime (oder vollständiges SDK für Build auf Zielsystem)
- `ffmpeg` (für Audio-Normalisierung auf WAV 16-bit mono / 16 kHz)

## 2) Verzeichnislayout auf dem Zielhost

- App: `/opt/cohear-mail-transcriber`
- Daten/State/Work: `/var/lib/cohear-mail`
- Service-Env: `/etc/cohear-mail-transcriber.env`
- Cohear-Binary: `/opt/cohear/cohear`
- Modelle: `/opt/cohear/models`

## 3) Build und Publish

Im Projektordner:

```bash
cd CohearMailTranscriber
./scripts/publish-linux-x64.sh
```

## 4) Service-User und Ordner

```bash
sudo useradd --system --home /var/lib/cohear-mail --shell /usr/sbin/nologin cohear-mail || true
sudo install -d -o cohear-mail -g cohear-mail /opt/cohear-mail-transcriber /var/lib/cohear-mail
sudo cp -a publish/linux-x64/. /opt/cohear-mail-transcriber/
```

## 5) ffmpeg bereitstellen

Empfohlen per Paketmanager:

```bash
sudo apt-get update
sudo apt-get install -y ffmpeg
```

Alternative (lokal ins Projekt):

```bash
./scripts/setup-ffmpeg-linux.sh
```

## 6) Environment-Datei einrichten

```bash
sudo cp .env.example /etc/cohear-mail-transcriber.env
sudo chmod 600 /etc/cohear-mail-transcriber.env
sudo chown root:root /etc/cohear-mail-transcriber.env
```

Pflichtwerte in `/etc/cohear-mail-transcriber.env`:

- `IMAP_HOST`, `MAIL_USERNAME`, `MAIL_PASSWORD`
- `SMTP_HOST` (falls abweichend)
- `COHEAR_BINARY_LINUX=/opt/cohear/cohear`
- `COHEAR_MODEL_PATH_LINUX=/opt/cohear/models/cohere-transcribe-2.0-nano`
- `FFMPEG_BINARY_LINUX=/usr/bin/ffmpeg` (oder eigener Pfad)

Für den Zielbetrieb:

- `POLL_SECONDS=1200`
- `ONLY_UNREAD=true`
- optional zum Einfahren: `MAX_MESSAGES_PER_RUN=1`

## 7) systemd-Service installieren

```bash
sudo cp deploy/systemd/cohear-mail-transcriber.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now cohear-mail-transcriber
```

## 8) Health- und Betriebschecks

```bash
systemctl status cohear-mail-transcriber --no-pager
journalctl -u cohear-mail-transcriber -f
```

Neustart nach Konfigänderungen:

```bash
sudo systemctl restart cohear-mail-transcriber
```

Boot-Autostart prüfen:

```bash
systemctl is-enabled cohear-mail-transcriber
```

## 9) Betrieb stoppen / deaktivieren

```bash
sudo systemctl stop cohear-mail-transcriber
sudo systemctl disable cohear-mail-transcriber
```
