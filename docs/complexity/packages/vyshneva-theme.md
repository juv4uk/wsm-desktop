<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->
# Вишнева тема

**Колір пакета:** `#C45D9B`

**Показник:** кількість активних налаштувань у `theme.conf`.

**Методика:** рахуються активні рядки `key=value`; коментарі й порожні рядки не враховуються. Це вимірює декларативну поверхню теми, а не її візуальну якість.

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#C45D9B"
---
xychart-beta
    title "Вишнева тема"
    x-axis ["22.12 03:37 UTC"]
    y-axis "Налаштування" 0 --> 5
    line [1]
```

Точний знімок: [CSV-історія](../package-history/vyshneva-theme.csv).
