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
    x-axis ["22.12 03:37 +00:00"]
    y-axis "кількість активних декларацій у `package.card`" 0 --> 27
    line [22]
```

Точні дата, час, UTC-зсув, повний SHA коміту та значення — у [CSV](../package-history/hodynnyk.csv).
