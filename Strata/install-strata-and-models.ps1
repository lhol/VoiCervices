<#
.SYNOPSIS
    Installiert Strata unter Windows und lädt die optimalen Modell-Varianten
    von Qwen4-35B-A3B und Qwen3.8-Flash-Next für eine RTX 3090 (24 GB VRAM)
    mit 128 GB DDR5 System-RAM herunter.

.DESCRIPTION
    Hardware-Profil (Standardwerte):
      - GPU: NVIDIA RTX 3090 (24 GB VRAM)
      - RAM: 128 GB DDR5

    Ausgewählte Modelle & Parameter:
      1. Qwen4-35B-A3B (strata-engine/Qwen4-35B-A3B-Strata)
         - Tier: Balanced (~22,64 GB) -> exakt auf 24 GB VRAM abgestimmt (kein VRAM-Overflow)
         - PLE-Lookup: Q8_0 -> hohe Präzision im 128 GB DDR5 RAM
         - MTP: aktiviert -> Multi-Token Prediction für schnelleres Decoding
      2. Qwen3.8-Flash-Next (ISTA-DASLab/Qwen3.8-Flash-Next-GSQ-RCO-GGUF)
         - Quantisierung: IQ3_S (~83,6 GB, 3.50 bpw) -> höchste Standard-Qualitätsstufe,
           passt mit 24 GB VRAM + 128 GB RAM sauber inklusive Headroom für Windows & KV-Cache
         - Vision-Projector (mmproj): optional mit heruntergeladen

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Strata\install-strata-and-models.ps1

.EXAMPLE
    .\Strata\install-strata-and-models.ps1 -ModelsRoot "D:\AI\StrataModels"
#>

[CmdletBinding()]
param(
    # Zielverzeichnis für die heruntergeladenen Modelle (Standard-Strata-Pfad unter Windows)
    [string]$ModelsRoot = "$env:USERPROFILE\Documents\Strata\Models",

    # Qwen4-35B-A3B Tier: Compact (~11,5 GB), Balanced (~22,64 GB, optimal für 3090 24 GB), Ultra (~28,08 GB)
    [ValidateSet("Compact", "Balanced", "Ultra")]
    [string]$Qwen4Tier = "Balanced",

    # RAM-Lookup-Tabelle (PLE): Q8_0 (optimal bei 128 GB RAM) oder Q4
    [ValidateSet("Q4", "Q8_0")]
    [string]$Qwen4PleQuant = "Q8_0",

    # Qwen3.8-Flash-Next Quant: IQ3_S (~83,6 GB, optimal bei 128 GB RAM + 3090),
    # alternativ IQ3_XXS (~75,8 GB), IQ2_XS (~68 GB), Q2_0 (~66,4 GB)
    [ValidateSet("IQ3_S", "IQ3_XXS", "IQ2_XS", "Q2_0")]
    [string]$Qwen38Quant = "IQ3_S",

    # Multi-Token Prediction (MTP) Draft-Dateien für Qwen4 mitladen
    [bool]$IncludeMtp = $true,

    # Vision-Projector (mmproj) für Qwen3.8-Flash-Next mitladen
    [bool]$IncludeVision = $true,

    # Einzelne Schritte bei Bedarf überspringen
    [switch]$SkipStrataInstall,
    [switch]$SkipQwen4,
    [switch]$SkipQwen38
)

$ErrorActionPreference = "Stop"

function Refresh-SessionPath {
    $machinePath = [Environment]::GetEnvironmentVariable("Path", "Machine")
    $userPath    = [Environment]::GetEnvironmentVariable("Path", "User")
    $env:Path    = (($machinePath, $userPath) | Where-Object { $_ }) -join ";"
}

function Ensure-Command {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Hint
    )
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        throw "Kommando '$Name' nicht gefunden. $Hint"
    }
}

function Invoke-HfDownload {
    param(
        [Parameter(Mandatory)][string]$RepoId,
        [Parameter(Mandatory)][string]$LocalDir,
        [string[]]$IncludePatterns = @()
    )
    $hfArgs = @("download", $RepoId, "--local-dir", $LocalDir)
    foreach ($pattern in $IncludePatterns) {
        $hfArgs += @("--include", $pattern)
    }
    Write-Host "hf $($hfArgs -join ' ')" -ForegroundColor DarkGray
    & hf @hfArgs
    if ($LASTEXITCODE -ne 0) {
        throw "hf download für '$RepoId' ist mit Exit-Code $LASTEXITCODE fehlgeschlagen."
    }
}

Write-Host "=== Hardware-Profil: RTX 3090 (24 GB VRAM) + 128 GB DDR5 RAM ===" -ForegroundColor Green
Write-Host "Zielverzeichnis : $ModelsRoot"
Write-Host "Qwen4-35B-A3B   : Tier=$Qwen4Tier, PLE=$Qwen4PleQuant, MTP=$IncludeMtp"
Write-Host "Qwen3.8-Flash   : Quant=$Qwen38Quant, Vision=$IncludeVision`n"

# Zielordner anlegen und freien Speicherplatz prüfen (~115+ GB für beide Modelle empfohlen)
New-Item -ItemType Directory -Force -Path $ModelsRoot | Out-Null
$resolvedRoot = (Resolve-Path $ModelsRoot).Path
$driveRoot = [System.IO.Path]::GetPathRoot($resolvedRoot).TrimEnd("\", ":")
$driveInfo = Get-PSDrive -Name $driveRoot -ErrorAction SilentlyContinue
if ($driveInfo -and $null -ne $driveInfo.Free) {
    $freeGb = [math]::Round($driveInfo.Free / 1GB, 1)
    Write-Host "Freier Speicherplatz auf Laufwerk ${driveRoot}: ${freeGb} GB" -ForegroundColor Gray
    if ($freeGb -lt 120) {
        Write-Warning "Auf Laufwerk ${driveRoot}: sind nur ${freeGb} GB frei. Für Balanced (~23 GB) + IQ3_S (~84 GB) werden mindestens ~120 GB freier Speicher empfohlen."
    }
}

# 1. Strata unter Windows installieren / aktualisieren
if (-not $SkipStrataInstall) {
    Write-Host "`n=== [1/4] Strata installieren / aktualisieren ===" -ForegroundColor Cyan
    irm -TimeoutSec 120 https://github.com/Niko1221/Strata/releases/latest/download/install.ps1 | iex
    Refresh-SessionPath
}

Ensure-Command -Name "strata" -Hint "Bitte ein neues PowerShell-Fenster öffnen oder den Installationspfad im PATH prüfen."
Write-Host "Installierte Strata-Version:" -ForegroundColor Gray
strata --version

# 2. Hugging Face CLI (hf) prüfen / installieren
Write-Host "`n=== [2/4] Hugging Face CLI (hf) prüfen ===" -ForegroundColor Cyan
if (-not (Get-Command hf -ErrorAction SilentlyContinue)) {
    Write-Host "Hugging Face CLI nicht gefunden – installiere..." -ForegroundColor Yellow
    powershell -ExecutionPolicy ByPass -c "irm https://hf.co/cli/install.ps1 | iex"
    Refresh-SessionPath
}
Ensure-Command -Name "hf" -Hint "Alternativ via Python installieren: pip install -U 'huggingface_hub[cli]'"

# 3. Qwen4-35B-A3B (Balanced + PLE Q8_0 + optional MTP)
$qwen4Dir = Join-Path $resolvedRoot "Qwen4-35B-A3B-Strata"
if (-not $SkipQwen4) {
    Write-Host "`n=== [3/4] Lade Qwen4-35B-A3B ($Qwen4Tier, PLE-$Qwen4PleQuant) ===" -ForegroundColor Cyan
    New-Item -ItemType Directory -Force -Path $qwen4Dir | Out-Null

    $qwen4Includes = @(
        "*$Qwen4Tier*",
        "*PLE-$Qwen4PleQuant*",
        "*.json",
        "README.md"
    )
    if ($IncludeMtp) {
        $qwen4Includes += "*MTP*"
    }

    Invoke-HfDownload -RepoId "strata-engine/Qwen4-35B-A3B-Strata" -LocalDir $qwen4Dir -IncludePatterns $qwen4Includes
}

# 4. Qwen3.8-Flash-Next (ISTA-DASLab GSQ-RCO GGUF IQ3_S + optional mmproj)
$qwen38Dir = Join-Path $resolvedRoot "Qwen3.8-Flash-Next-GSQ-RCO-GGUF"
if (-not $SkipQwen38) {
    Write-Host "`n=== [4/4] Lade Qwen3.8-Flash-Next ($Qwen38Quant) ===" -ForegroundColor Cyan
    New-Item -ItemType Directory -Force -Path $qwen38Dir | Out-Null

    $qwen38Includes = @(
        "$Qwen38Quant/*",
        "*.json",
        "README.md"
    )
    if ($IncludeVision) {
        $qwen38Includes += "*mmproj*"
    }

    Invoke-HfDownload -RepoId "ISTA-DASLab/Qwen3.8-Flash-Next-GSQ-RCO-GGUF" -LocalDir $qwen38Dir -IncludePatterns $qwen38Includes
}

# Import-Plans in Strata anzeigen
Write-Host "`n=== Strata-Prüfung & Nächste Schritte ===" -ForegroundColor Cyan
Write-Host "Verfügbare integrierte Strata-Modelle:" -ForegroundColor Gray
strata models list

if (-not $SkipQwen4 -and (Test-Path $qwen4Dir)) {
    Write-Host "`nImport-Plan für Qwen4-35B-A3B:" -ForegroundColor Gray
    strata models import $qwen4Dir --plan
}

$qwen38QuantDir = Join-Path $qwen38Dir $Qwen38Quant
if (-not $SkipQwen38 -and (Test-Path $qwen38QuantDir)) {
    Write-Host "`nImport-Plan für Qwen3.8-Flash-Next ($Qwen38Quant):" -ForegroundColor Gray
    strata models import $qwen38QuantDir --plan
}

Write-Host "`nFertig!" -ForegroundColor Green
Write-Host "Starten:"
Write-Host "  1) Neues Terminal öffnen (damit PATH sicher aktiv ist)"
Write-Host "  2) 'strata launch' ausführen -> beim ersten Start lädt Strata automatisch die CUDA-Engine für deine RTX 3090"
Write-Host "  3) Im Setup 'Use model files I already have' wählen oder 'strata models import <Ordner>' nutzen."
