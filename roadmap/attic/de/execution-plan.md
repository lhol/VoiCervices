# Ausführungsplan Übersicht

## Reihenfolge

1. **Feature 001 zuerst** (Dokumentation, Regeln, Security, Lizenz-Baseline).
2. **Feature 002 danach** (Image-Build/Publish-Fundament).
3. **Feature 003 danach** (One-Stop-Runtime-Skripte; nutzt Image-Varianten aus Feature 002).
4. **Feature 004 zuletzt** (Avalonia-UI auf Basis von Feature 003).

## Abhängigkeitsgraph (high-level)

- F001 -> F002
- F001 -> F003
- F002 -> F003
- F003 -> F004

## Aufwandsschätzung (Team-Tage)

- Feature 001: **8-12**
- Feature 002: **10-15**
- Feature 003: **8-12**
- Feature 004: **15-25**
- **Gesamt**: **41-64 Team-Tage** (ohne unbekannte Remediation aus Security-/Lizenz-Findings)

## Meilensteine

- **M1:** F001 abgeschlossen und freigegeben.
- **M2:** F002 abgeschlossen mit reproduzierbarer CI-Matrix und publish-fähigen Artefakten.
- **M3:** F003 abgeschlossen mit Cross-Platform-One-Stop-Skripten und Model-Bootstrap.
- **M4:** F004 abgeschlossen mit nutzbarem plattformübergreifendem Desktop-Control-Center.
