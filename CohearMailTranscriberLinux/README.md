# Cohear Mail Transcriber Linux

Eigenständiges Linux-Projekt für den Mail-Transcriber.

Ziel:
- Lokal unter Linux laufen
- Alle 20 Minuten Mails prüfen und Audio transkribieren
- Antwortmail im selben Thread mit Transkript versenden

## Projektstruktur

- `src/CohearMailTranscriberLinux`: .NET-8-Dienst
- `deploy/systemd`: systemd-Service
- `scripts`: Publish-Skript
- `compose.yaml` + `Dockerfile`: Container-Betrieb

## Voraussetzungen

- .NET 8 Runtime oder Docker
- IMAP-/SMTP-Konto
- `cohear`-Binary für Linux
- Modell unter z. B. `/opt/cohear/models/cohere-transcribe-2.0-nano`

## Konfiguration

```bash
cp .env.example .env
chmod 600 .env
```

Wichtige Defaults:
- `POLL_SECONDS=1200` (20 Minuten)
- `COHEAR_BINARY=/opt/cohear/cohear`
- `COHEAR_MODEL_PATH=/opt/cohear/models/cohere-transcribe-2.0-nano`

## Lokal starten

```bash
dotnet restore src/CohearMailTranscriberLinux/CohearMailTranscriberLinux.csproj
dotnet run --project src/CohearMailTranscriberLinux/CohearMailTranscriberLinux.csproj
```

## Publish (linux-x64)

```bash
./scripts/publish-linux-x64.sh
```

## systemd installieren

```bash
sudo useradd --system --home /var/lib/cohear-mail --shell /usr/sbin/nologin cohear-mail
sudo install -d -o cohear-mail -g cohear-mail /opt/cohear-mail-transcriber-linux /var/lib/cohear-mail
sudo cp -a publish/linux-x64/. /opt/cohear-mail-transcriber-linux/
sudo cp .env.example /etc/cohear-mail-transcriber-linux.env
sudo chmod 600 /etc/cohear-mail-transcriber-linux.env
sudo cp deploy/systemd/cohear-mail-transcriber-linux.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now cohear-mail-transcriber-linux
journalctl -u cohear-mail-transcriber-linux -f
```

Vollständiges Deployment-Playbook: [deploy/PLAYBOOK-ubuntu-24.04.md](./deploy/PLAYBOOK-ubuntu-24.04.md)

## Docker

In `.env` optional Hostpfade setzen:

```text
COHEAR_HOST_BINARY=/opt/cohear/cohear
COHEAR_HOST_MODELS=/opt/cohear/models
```

Dann:

```bash
docker compose build
docker compose up -d
docker compose logs -f cohear-mail-linux
```

Für CUDA:
1. `compose.yaml` → `gpus: all` aktivieren
2. `COHEAR_CUDA=true` setzen
3. CUDA-gebautes `cohear` mounten
