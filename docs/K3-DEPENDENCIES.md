<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->
# K3: залежності `ui/src` від SysUtils і Classes

Інвентар для задачі #1326. Числа знято з `main`, файли `ui/src/vy_*.pas`.

## Головне

**System-вбудовані імена не потребують шару.** `Length` (294), `Copy` (160),
`Pos` (116), `SetLength` (82), `Ord` (79), `Chr` (20) - усе це `System`,
доступне в ядрі FPC без SysUtils. Якщо рахувати їх разом із SysUtils, обсяг
роботи виглядає втричі більшим, ніж є.

Поза `System` лишається **16 імен**, і два з них - `IntToStr` (125) і
`Trim` (66) - це 191 із 318 входжень, тобто 60%.

## Що вживається

| Ім'я | Входжень | Файлів | Звідки |
|---|---:|---:|---|
| `IntToStr` | 125 | 20 | SysUtils |
| `Trim` | 66 | 11 | SysUtils |
| `Format` | 12 | 3 | SysUtils |
| `GetTickCount64` | 11 | 2 | SysUtils |
| `LowerCase` | 10 | 5 | SysUtils |
| `FileExists` | 10 | 8 | SysUtils |
| `TFileStream` | 10 | 5 | Classes |
| `DirectoryExists` | 8 | 3 | SysUtils |
| `Exception` | 6 | 5 | SysUtils |
| `TRect` | 42 | 2 | Types/SysUtils |
| `TStringList` | 23 | 4 | Classes |
| `Sleep` | 3 | 3 | SysUtils |
| `UpperCase` | 3 | 1 | SysUtils |
| `DeleteFile` | 3 | 1 | SysUtils |
| `Now` | 2 | 2 | SysUtils |
| `ForceDirectories` | 1 | 1 | SysUtils |

## Юніти

| Юніт | Файлів |
|---|---:|
| `SysUtils` | 19 |
| `BaseUnix` | 5 |
| `Classes` | 3 |
| `fpjson` + `jsonparser` | 1 |
| `Math` | 1 |

`BaseUnix` - окрема історія: це не SysUtils, і в ядрі його теж нема. П'ять
файлів уживають його для `fpRead`/`fpWrite`/`fpOpen`/`fpLstat`. Це належить
до шару так само, але не до цієї задачі - тут він названий, щоб не здавалося,
ніби вистачить одного SysUtils.

## Що з цього випливає для `vy_os`

Три групи, за зростанням складності:

**1. Чисті перетворення - тривіально, обидві реалізації ідентичні.**
`IntToStr`, `Trim`, `LowerCase`, `UpperCase`, `Format`.

`Format` виявився простим: у всьому `ui/src` вживаються **лише `%d` (16) і
`%s` (3)** - жодного `%f`, жодної ширини чи вирівнювання. Ядрова реалізація
`Format` це два випадки в циклі, не повноцінний форматер.

**2. Стан і час.** `GetTickCount64`, `Sleep`, `Now`. У ядрі це PIT/TSC
(K1, #1324). До того - заглушка, яка явно каже "не реалізовано", а не
повертає нуль, щоб не вийшло тихо неправильного часу.

**3. Ресурси.** `TFileStream`, `TStringList`, `FileExists`, `DirectoryExists`,
`DeleteFile`, `ForceDirectories`, `Exception`.

`TStringList` (23 входження в 4 файлах) - найбільша робота, але поверхня
вузька. Порахував методи:

| Метод | Входжень |
|---|---:|
| `Count` | 22 |
| `Create` | 17 |
| `Free` | 16 |
| `Sorted` | 7 |
| `Add` | 7 |
| `Text` | 6 |
| `Duplicates` | 4 |
| `LoadFromFile` | 1 |
| `IndexOf` | 1 |
| `Clear` | 1 |

`Sorted` разом із `Duplicates` означає, що список уживають як **множину для
дедуплікації**. Отже замінник у ядрі - не "масив рядків", а впорядкований
масив із бінарним пошуком; інакше `IndexOf` стане лінійним на кожен додаток.
`LoadFromFile` (1) - єдине місце, якому потрібні файли; це до групи ресурсів.

`Exception` (6 у 5 файлах) - **вирішено: у шар не входить.**

Подивився, як саме вживається: усі шість - це `try..except` навколо
читання, щоб програма не впала:

```
vy_audit.pas:164      on E: Exception do
vy_hw_profile.pas:156 on Exception do
vy_hw_report.pas:84   on Exception do
vy_settings.pas:294   on E: Exception do
vy_settings.pas:342   on E: Exception do
vy_sysinfo.pas:234    on E: Exception do
```

Тобто це не обробка помилок, а запобіжник. У ядрі винятків немає й кидати
нічого, тому `try..except` там просто зникає - і нічого не втрачається,
бо функції шару вже повертають `TOsResult`.

Що втрачалося б: текст `E.Message`. Тому додано `OsResultText(R)`, і
заміна стає механічною: `except` -> перевірка коду, `E.Message` -> `OsResultText`.

Отже шар не "прибирає" винятки й не "лишає" їх - їх у ньому просто немає,
а місце повідомлення займає код.

## Чого тут немає

- `kernel/` ще не існує - K0 (#1323) не взято, тож ядрову реалізацію нема
  куди підключати. Шар проєктую так, щоб K0 його підхопив, але сам каркас
  не пишу.
- Числа знято з `main` на 2026-12-16; після змін в `ui/src` їх треба
  перерахувати, а не цитувати з цього файлу.
