<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->
# Ядро

**Колір пакета:** `#8064C2`

**Показник:** кількість Pascal-модулів ядра.

**Методика:** рахуються `.pas` у `kernel/`, крім `*_selftest.pas`. Це індикатор модульної структури, а не міра надійності, апаратної підтримки чи когнітивної складності.

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#8064C2"
---
xychart-beta
    title "Ядро"
    x-axis ["22.12 03:37 +00:00", "21.12 21:33 -08:00"]
    y-axis "кількість Pascal-модулів ядра" 0 --> 51
    line [45, 46]
```

Точні дата, час, UTC-зсув, повний SHA коміту та значення — у [CSV](../package-history/kernel.csv).
