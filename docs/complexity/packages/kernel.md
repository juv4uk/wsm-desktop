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
    x-axis ["22.12 03:37 UTC"]
    y-axis "Pascal-модулі" 0 --> 55
    line [45]
```

Точний знімок: [CSV-історія](../package-history/kernel.csv).
