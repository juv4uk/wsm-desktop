# Єдина UI-система WSM: ядро (M0)

Проєкт описано в [docs/UI-SYSTEM.md](../docs/UI-SYSTEM.md), рішення в
[ADR 0011](../docs/decisions/0011-unified-ui-system.md), завдання #948.

Це перша віха: кадровий буфер 1 біт на піксель, прості малювальні операції,
еталонна сцена (стіл, стрічка меню, три вікна з кнопками справа) і порівняння
з еталонними файлами. Без LCL, без залежностей від віконної системи.

## Як запустити

Потрібен лише Free Pascal 3.2 або новіший.

```
cd ui
make            # збирає build/vyshnia-m0
make run        # показує сцену в терміналі
make selftest   # перевірки формату й відсікання
```

Без `make` (наприклад, у PowerShell): з теки `ui/src`

```
fpc -Mobjfpc -Sh -O2 -FU../build -o../build/vyshnia-m0.exe vyshnia_m0.lpr
../build/vyshnia-m0.exe
```

Параметри: `--scene desktop|rect|empty`, `--pbm ФАЙЛ` (записати кадр, існуючий
файл не перезаписується), `--ascii` (без Unicode-блоків), `--invert` (для
світлого фону термінала), `--selftest`.

## Як перевіряється

`python tests/test_ui_m0.py` (або `make check-ui-m0` у корені): збирає програму,
порівнює кадри побайтово з `expected/*.pbm`, а `empty` і `rect` ще й з еталоном,
відтвореним на Python за описом формату. Без Free Pascal збирання пропускається.

Еталони `.pbm` можна відкрити будь-яким переглядачем зображень.

## Власна система в QEMU (Guix)

Те саме ядро можна запустити як мінімальну систему Guix у віртуальній машині:
ядро `linux-libre`, без X11, без прошивок nonfree. При старті служба малює
еталонну сцену на системну консоль. Це перевірка ланцюга, а не завершена система.

Файли: `guix/vyshnia.scm` (пакет) і `guix/vyshnia-os.scm` (система). Збирати
треба там, де є Guix на ревізії з `channels.lock.scm` (у нас це WSL):

```
guix build -f ui/guix/vyshnia.scm
guix system image --image-type=qcow2 ui/guix/vyshnia-os.scm
```

Запуск образа (Windows, QEMU з прискоренням `whpx`; `-accel tcg` без нього):

```
qemu-system-x86_64 -accel whpx -machine q35 -m 1024 -smp 2 \
  -drive file=vyshnia.qcow2,if=virtio,format=qcow2 -nographic
```

Очікувано: після повідомлень завантаження на консолі з'являється сцена, далі
`This is the GNU system.  Welcome.` Вихід з `-nographic`: Ctrl-A, потім X.

Перевірено (2026-12-13): пакет збирається Guix на ревізії `4e5195be`, його
кадр побайтово збігається з `expected/m0-desktop.pbm`, образ завантажується в
QEMU 11.1 з `whpx`. Не перевірено: UEFI, справжнє залізо, графічний вивід
(зараз лише текстовий вигляд кадру на консолі).
