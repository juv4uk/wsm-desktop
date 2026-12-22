<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->
# Bazar

**Колір пакета:** `#3685D6`

**Показник:** кількість власних Pascal-модулів.

**Методика:** рахуються файли `tools/pascal/bazar*.pas`, крім `*_selftest.pas`. Це індикатор модульної структури Bazar, а не загальний бал складності чи функціональності.

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#3685D6"
---
xychart-beta
    title "Bazar"
    x-axis ["22.12 03:37 +00:00"]
    y-axis "кількість власних Pascal-модулів" 0 --> 29
    line [24]
```

Точні дата, час, UTC-зсув, повний SHA коміту та значення — у [CSV](../package-history/bazar.csv).
