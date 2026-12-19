<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->
# K3: залежност╕ `ui/src` в╕д SysUtils ╕ Classes

╤нвентар для задач╕ #1326. Числа знято з `main`, файли `ui/src/vy_*.pas`.

## Головне

**System-вбудован╕ ╕мена не потребують шару.** `Length` (294), `Copy` (160),
`Pos` (116), `SetLength` (82), `Ord` (79), `Chr` (20) - усе це `System`,
доступне в ядр╕ FPC без SysUtils. Якщо рахувати ╖х разом ╕з SysUtils, обсяг
роботи вигляда╓ втрич╕ б╕льшим, н╕ж ╓.

Поза `System` лиша╓ться **16 ╕мен**, ╕ два з них - `IntToStr` (125) ╕
`Trim` (66) - це 191 ╕з 318 входжень, тобто 60%.

## Що вжива╓ться

| ╤м'я | Входжень | Файл╕в | Зв╕дки |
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

## Юн╕ти

| Юн╕т | Файл╕в |
|---|---:|
| `SysUtils` | 19 |
| `BaseUnix` | 5 |
| `Classes` | 3 |
| `fpjson` + `jsonparser` | 1 |
| `Math` | 1 |

`BaseUnix` - окрема ╕стор╕я: це не SysUtils, ╕ в ядр╕ його теж нема. П'ять
файл╕в уживають його для `fpRead`/`fpWrite`/`fpOpen`/`fpLstat`. Це належить
до шару так само, але не до ц╕╓╖ задач╕ - тут в╕н названий, щоб не здавалося,
н╕би вистачить одного SysUtils.

## Що з цього виплива╓ для `vy_os`

Три групи, за зростанням складност╕:

**1. Чист╕ перетворення - трив╕ально, обидв╕ реал╕зац╕╖ ╕дентичн╕.**
`IntToStr`, `Trim`, `LowerCase`, `UpperCase`, `Format`.

`Format` виявився простим: у всьому `ui/src` вживаються **лише `%d` (16) ╕
`%s` (3)** - жодного `%f`, жодно╖ ширини чи вир╕внювання. Ядрова реал╕зац╕я
`Format` це два випадки в цикл╕, не повноц╕нний форматер.

**2. Стан ╕ час.** `GetTickCount64`, `Sleep`, `Now`. У ядр╕ це PIT/TSC
(K1, #1324). До того - заглушка, яка явно каже ~не реал╕зовано~, а не
поверта╓ нуль, щоб не вийшло тихо неправильного часу.

**3. Ресурси.** `TFileStream`, `TStringList`, `FileExists`, `DirectoryExists`,
`DeleteFile`, `ForceDirectories`, `Exception`.

`TStringList` (23 входження в 4 файлах) - найб╕льша робота, але поверхня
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

`Sorted` разом ╕з `Duplicates` означа╓, що список уживають як **множину для
дедупл╕кац╕╖**. Отже зам╕нник у ядр╕ - не ~масив рядк╕в~, а впорядкований
масив ╕з б╕нарним пошуком; ╕накше `IndexOf` стане л╕н╕йним на кожен додаток.
`LoadFromFile` (1) - ╓дине м╕сце, якому потр╕бн╕ файли; це до групи ресурс╕в.

`Exception` (6 у 5 файлах) - **вир╕шено: у шар не входить.**

Подивився, як саме вжива╓ться: ус╕ ш╕сть - це `try..except` навколо
читання, щоб програма не впала:

```
vy_audit.pas:164      on E: Exception do
vy_hw_profile.pas:156 on Exception do
vy_hw_report.pas:84   on Exception do
vy_settings.pas:294   on E: Exception do
vy_settings.pas:342   on E: Exception do
vy_sysinfo.pas:234    on E: Exception do
```

Тобто це не обробка помилок, а запоб╕жник. У ядр╕ винятк╕в нема╓ й кидати
н╕чого, тому `try..except` там просто зника╓ - ╕ н╕чого не втрача╓ться,
бо функц╕╖ шару вже повертають `TOsResult`.

Що втрачалося б: текст `E.Message`. Тому додано `OsResultText(R)`, ╕
зам╕на ста╓ механ╕чною: `except` -> перев╕рка коду, `E.Message` -> `OsResultText`.

Отже шар не ~прибира╓~ винятки й не ~лиша╓~ ╖х - ╖х у ньому просто нема╓,
а м╕сце пов╕домлення займа╓ код.

## Чого тут нема╓

- `kernel/` ще не ╕сну╓ - K0 (#1323) не взято, тож ядрову реал╕зац╕ю нема
  куди п╕дключати. Шар про╓ктую так, щоб K0 його п╕дхопив, але сам каркас
  не пишу.
- Числа знято з `main` на 2026-12-16; п╕сля зм╕н в `ui/src` ╖х треба
  перерахувати, а не цитувати з цього файлу.
