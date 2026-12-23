<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->
# Складність наших програм

Стан на 2026-12-22 (за Києвом). Менша програма за тих самих можливостей краща.

| Програма | Рядків коду | Модулів | Пакет у Bazar, КіБ |
| --- | ---: | ---: | ---: |
| Вишня | 43312 | 113 | 4425 |
| Кісточка | 13479 | 9 | — |
| Bazar | 11882 | 24 | 2676 |
| Джерела Bazar | 7314 | 14 | — |
| Ядро | 6562 | 31 | 4382 |
| Комора | 5318 | 14 | — |
| wsm-wasi-run | 2893 | 5 | — |
| Листочок | 2791 | 6 | — |
| Майстерня | 2065 | 2 | — |
| Крона | 1318 | 3 | — |
| wsm-partition | 615 | 2 | — |
| wsm-preflight | 490 | 1 | — |
| wsm-install | 365 | 2 | — |
| wsm-classify | 319 | 2 | — |
| wsm-hwcheck | 285 | 1 | — |
| wsm-profile | 250 | 2 | — |
| FPC 3.3.1 | — | — | 435042 |
| Вишнева тема | — | — | 21 |
| Годинник | — | — | 5 |

- **Рядки коду**: Pascal без порожніх рядків, коментарів і самотестів. Пояснення не додає складності.
- **Пакет у Bazar**: розмір розпакованого пакета з `bazar/`; «—» означає, що він ще не опублікований. Пакети джерел і бінарні пакети прямо не порівнюються.
- **Модулі** лише довідка: поділ модуля не ускладнює програму.
- Спільний модуль рахується в кожній програмі, яка його несе, тому суми стовпців не мають сенсу.
- Граматика Кісточки: [окремий графік](../../README.md#складність-кісточки).

## Як росли

Лише програми, у яких за показаний час було щонайменше три різні значення.

### Bazar

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#3685D6"
---
xychart-beta
    title "Bazar, рядків коду"
    x-axis ["15.12","16.12","17.12","18.12","19.12","20.12","21.12","22.12"]
    y-axis "рядки" 0 --> 13071
    line [1228,7045,11356,11853,11853,11882,11882,11882]
```

### Ядро

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#8064C2"
---
xychart-beta
    title "Ядро, рядків коду"
    x-axis ["16.12","17.12","18.12","19.12","20.12","21.12","22.12"]
    y-axis "рядки" 0 --> 7219
    line [3420,4853,5726,5875,6071,6292,6562]
```

### Вишня

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#C94B5B"
---
xychart-beta
    title "Вишня, рядків коду"
    x-axis ["13.12","14.12","15.12","16.12","17.12","18.12","19.12","20.12","21.12","22.12"]
    y-axis "рядки" 0 --> 47644
    line [3607,17365,25758,34267,37661,40479,40479,41505,42390,43312]
```

### Кісточка

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#2E8B57"
---
xychart-beta
    title "Кісточка, рядків коду"
    x-axis ["16.12","17.12","18.12","19.12","20.12","21.12","22.12"]
    y-axis "рядки" 0 --> 15245
    line [3135,9086,12154,13012,13399,13859,13479]
```

### Крона

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#B8860B"
---
xychart-beta
    title "Крона, рядків коду"
    x-axis ["16.12","17.12","18.12","19.12","20.12","21.12","22.12"]
    y-axis "рядки" 0 --> 1450
    line [355,367,1286,1286,1286,1318,1318]
```

### Листочок

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#6B8E23"
---
xychart-beta
    title "Листочок, рядків коду"
    x-axis ["16.12","17.12","18.12","19.12","20.12","21.12","22.12"]
    y-axis "рядки" 0 --> 3071
    line [2364,2478,2761,2761,2732,2791,2791]
```

### Комора

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#8B4513"
---
xychart-beta
    title "Комора, рядків коду"
    x-axis ["17.12","18.12","19.12","20.12","21.12","22.12"]
    y-axis "рядки" 0 --> 5850
    line [2077,5254,5254,5318,5318,5318]
```

### Майстерня

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#C71585"
---
xychart-beta
    title "Майстерня, рядків коду"
    x-axis ["15.12","16.12","17.12","18.12","19.12","20.12","21.12","22.12"]
    y-axis "рядки" 0 --> 2272
    line [61,2052,2053,2053,2053,2063,2065,2065]
```

### Джерела Bazar

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#4682B4"
---
xychart-beta
    title "Джерела Bazar, рядків коду"
    x-axis ["15.12","16.12","17.12","18.12","19.12","20.12","21.12","22.12"]
    y-axis "рядки" 0 --> 8057
    line [1013,4770,7324,7324,7324,7314,7314,7314]
```

### wsm-hwcheck

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#708090"
---
xychart-beta
    title "wsm-hwcheck, рядків коду"
    x-axis ["28.11","29.11","30.11","02.12","12.12","13.12","14.12","15.12","16.12","17.12","18.12","19.12","20.12","21.12","22.12"]
    y-axis "рядки" 0 --> 314
    line [195,195,195,195,195,195,195,237,285,285,285,285,285,285,285]
```

### wsm-preflight

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#556B2F"
---
xychart-beta
    title "wsm-preflight, рядків коду"
    x-axis ["28.11","29.11","30.11","02.12","12.12","13.12","14.12","15.12","16.12","17.12","18.12","19.12","20.12","21.12","22.12"]
    y-axis "рядки" 0 --> 540
    line [247,247,435,435,435,435,435,435,490,490,490,490,490,490,490]
```

### wsm-profile

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#6A5ACD"
---
xychart-beta
    title "wsm-profile, рядків коду"
    x-axis ["28.11","29.11","30.11","02.12","12.12","13.12","14.12","15.12","16.12","17.12","18.12","19.12","20.12","21.12","22.12"]
    y-axis "рядки" 0 --> 276
    line [195,203,203,203,203,203,203,203,203,231,231,231,231,250,250]
```

### wsm-classify

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#A0522D"
---
xychart-beta
    title "wsm-classify, рядків коду"
    x-axis ["28.11","29.11","30.11","02.12","12.12","13.12","14.12","15.12","16.12","17.12","18.12","19.12","20.12","21.12","22.12"]
    y-axis "рядки" 0 --> 351
    line [221,227,227,227,227,227,227,227,254,254,279,279,279,298,319]
```

### wsm-partition

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#20B2AA"
---
xychart-beta
    title "wsm-partition, рядків коду"
    x-axis ["28.11","29.11","30.11","02.12","12.12","13.12","14.12","15.12","16.12","17.12","18.12","19.12","20.12","21.12","22.12"]
    y-axis "рядки" 0 --> 677
    line [238,318,318,318,318,318,318,318,349,349,358,358,358,377,615]
```

### wsm-install

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#B22222"
---
xychart-beta
    title "wsm-install, рядків коду"
    x-axis ["28.11","29.11","30.11","02.12","12.12","13.12","14.12","15.12","16.12","17.12","18.12","19.12","20.12","21.12","22.12"]
    y-axis "рядки" 0 --> 402
    line [175,175,306,306,306,306,306,306,306,349,349,349,349,365,365]
```

### wsm-wasi-run

```mermaid
---
config:
  theme: base
  themeVariables:
    xyChart:
      plotColorPalette: "#4B0082"
---
xychart-beta
    title "wsm-wasi-run, рядків коду"
    x-axis ["15.12","16.12","17.12","18.12","19.12","20.12","21.12","22.12"]
    y-axis "рядки" 0 --> 3183
    line [1759,2190,2510,2572,2572,2572,2893,2893]
```
