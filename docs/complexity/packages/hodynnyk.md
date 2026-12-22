<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->
# Годинник

**Колір пакета:** `#0F9D8A`

**Показник:** кількість активних декларацій у `package.card`.

**Методика:** рахуються активні рядки `key=value`; коментарі й порожні рядки не враховуються. Це вимірює поверхню опису пакета, а не складність ще не написаної програми.

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#0F9D8A"
---
xychart-beta
    title "Годинник"
    x-axis ["22.12 03:37 UTC"]
    y-axis "Декларації" 0 --> 28
    line [22]
```

Точний знімок: [CSV-історія](../package-history/hodynnyk.csv).
