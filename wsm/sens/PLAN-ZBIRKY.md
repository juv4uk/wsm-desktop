# Чернетка плану збірки дистрибутива — NOT_VERIFIED

**Статус:** BLOCKED для справжньої збірки. SENS-рантайм не запускався.
Наведений нижче історичний порядок був отриманий окремою Python reference
моделлю, а не виконанням `paketnyi-menedzher.lisp`; після видалення цієї
reference-реалізації числа не є доказом семантики SENS.

## Чому збірка не запущена

| Перевірка | Результат |
| :--- | :--- |
| `command -v guix` | **НЕМАЄ** |
| `command -v sens` | **НЕМАЄ** |
| `command -v cargo` | **НЕМАЄ** |

`guix system build systems/desktop.scm` у цьому середовищі виконати неможливо:
Guix не встановлений. Модель SENS теж не виконується: Rust-компілятора немає.

## Що репозиторій реально оголошує

`systems/desktop.scm:83`:

```scheme
(packages
 (append (list font-dejavu font-liberation font-google-noto font-google-noto-sans-cjk)
         %base-packages))
```

Тобто **явно названих пакетів — чотири**, усі шрифти. Решта приходить із
`%base-packages` (набір Guix) і `plasma-desktop-service-type`.

**Граф залежностей цих пакетів лежить усередині Guix, не в цьому репозиторії.**
Вигадати його означало б порушити правило «не вигадувати доказів».

## Історичний довідковий вивід (NOT_VERIFIED)

Нижче збережено старий вивід Python reference для огляду. Він не доводить,
що SENS виконав модель, і не повинен використовуватися як release evidence.
Фактичне джерело `systems/desktop.scm` явно називає лише чотири шрифти;
замикання `%base-packages` та Plasma тут відсутнє.

```
каталог: font-dejavu, font-google-noto, font-google-noto-sans-cjk, font-liberation
оголошених залежностей: 0

порядок для font-dejavu              → ['font-dejavu']
порядок для font-google-noto         → ['font-google-noto']
порядок для font-google-noto-sans-cjk→ ['font-google-noto-sans-cjk']
порядок для font-liberation          → ['font-liberation']
```

План плоский лише в історичному Python reference output. **Це не доведений
результат виконання SENS**; трактувати його слід як `NOT_VERIFIED`.

## Що потрібно, щоб збірка стала справжньою

1. **Машина з Guix.** Без нього `guix system build` не існує як дія.
2. **Граф залежностей у формі, яку модель читає.** Джерело — `guix graph`
   або експорт із `%base-packages`; зараз його в репозиторії немає.
3. **SENS-рантайм і власний SENS self-test**, щоб `.lisp` виконувався сам.
   Python reference видалено: друга реалізація іншою мовою не доводить SENS.

Крок 2 — найцінніший і найдешевший: `guix graph --type=references` дає
машинозчитуваний граф, який модель уже вміє обробляти.

## Чого цей файл НЕ доводить

Що SENS виконав модель або що дистрибутив збирається. Потрібні власний
SENS runtime, виконуваний self-test і повний dependency graph.
