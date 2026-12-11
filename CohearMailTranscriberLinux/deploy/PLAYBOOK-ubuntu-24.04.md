# Linux Deployment Playbook (Ubuntu 24.04)

Dieses Playbook beschreibt einen reproduzierbaren lokalen Betrieb von `CohearMailTranscriberLinux` als systemd-Service.

## 1) Voraussetzungen

- Ubuntu 24.04
- sudo-Rechte
- Netzwerkkonnektivität zu IMAP/SMTP
- Linux-`cohear`-Binary
- Modellordner, z. B. `/opt/cohear/models/cohere-transcribe-2.0-nano`
- .NET 8 Runtime (oder vollständiges SDK für Build auf Zielsystem)

## 2) Verzeichnislayout auf dem Zielhost

- App: `/opt/cohear-mail-transcriber-linux`
- Daten/State/Work: `/var/lib/cohear-mail`
- Service-Env: `/etc/cohear-mail-transcriber-linux.env`
- Cohear-Binary: `/opt/cohear/cohear`
- Modelle: `/opt/cohear/models`

## 3) Build und Publish

Im Projektordner:

```bash
cd CohearMailTranscriberLinux
./scripts/publish-linux-x64.sh
```

## 4) Service-User und Ordner

```bash
sudo useradd --system --home /var/lib/cohear-mail --shell /usr/sbin/nologin cohear-mail || true
sudo install -d -o cohear-mail -g cohear-mail /opt/cohear-mail-transcriber-linux /var/lib/cohear-mail
sudo cp -a publish/linux-x64/. /opt/cohear-mail-transcriber-linux/
```

## 5) Environment-Datei einrichten

```bash
sudo cp .env.example /etc/cohear-mail-transcriber-linux.env
sudo chmod 600 /etc/cohear-mail-transcriber-linux.env
sudo chown root:root /etc/cohear-mail-transcriber-linux.env
```

Pflichtwerte in `/etc/cohear-mail-transcriber-linux.env`:

- `IMAP_HOST`, `MAIL_USERNAME`, `MAIL_PASSWORD`
- `SMTP_HOST` (falls abweichend)
- `COHEAR_BINARY=/opt/cohear/cohear`
- `COHEAR_MODEL_PATH=/opt/cohear/models/cohere-transcribe-2.0-nano`

Für den Zielbetrieb:

- `POLL_SECONDS=1200`
- `ONLY_UNREAD=true`
- optional zum Einfahren: `MAX_MESSAGES_PER_RUN=1`

## 6) systemd-Service installieren

```bash
sudo cp deploy/systemd/cohear-mail-transcriber-linux.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now cohear-mail-transcriber-linux
```

## 7) Health- und Betriebschecks

Status:

```bash
systemctl status cohear-mail-transcriber-linux --no-pager
```

Logs:

```bash
journalctl -u cohear-mail-transcriber-linux -f
```

Neustart nach Konfigänderungen:

```bash
sudo systemctl restart cohear-mail-transcriber-linux
```

Boot-Autostart prüfen:

```bash
systemctl is-enabled cohear-mail-transcriber-linux
```

## 8) Sicheres Einfahren / Rollout

1. Mit kleinem Testpostfach starten.
2. `MAX_MESSAGES_PER_RUN=1` und `ONLY_UNREAD=true` setzen.
3. Testmail mit kleiner WAV senden.
4. Eingang, Antwort-Thread und Transkript prüfen.
5. Danach ggf. `MAX_MESSAGES_PER_RUN` erhöhen.

## 9) Betrieb stoppen / deaktivieren

Stoppen:

```bash
sudo systemctl stop cohear-mail-transcriber-linux
```

Autostart deaktivieren:

```bash
sudo systemctl disable cohear-mail-transcriber-linux
```

Vollständige Entfernung:

```bash
sudo systemctl disable --now cohear-mail-transcriber-linux
sudo rm -f /etc/systemd/system/cohear-mail-transcriber-linux.service
sudo systemctl daemon-reload
```

## 10) Häufige Probleme

- `cohear konnte nicht gestartet werden`:
  - Pfad in `COHEAR_BINARY` prüfen
  - Ausführbar machen: `sudo chmod +x /opt/cohear/cohear`
- Keine Transkripte:
  - Modellpfad und Dateien prüfen (`COHEAR_MODEL_PATH`)
  - testweise `AUDIO_EXTENSIONS=.wav` setzen
- Wiederholte Antworten:
  - `STATE_FILE` auf persistentes Verzeichnis zeigen lassen (`/var/lib/cohear-mail/state.json`)
