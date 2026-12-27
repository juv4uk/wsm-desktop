# Bazar як пакетний менеджер системи (модель Guix)

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> Стан 2026-12-27. Це опис напряму й чесний зліпок того, що вже працює, а
> що ще ні. Старий Guix-канал (`docs/GUIX-CHANNEL.md`) - архів, не інструкція.

## Мета

Bazar стає менеджером системи за моделлю Guix: система описана декларативно
(перелік пакетів і налаштувань), Bazar сам збирає її з джерел, кладе в
сховище, перемикає покоління й уміє відкотитись. Один бекенд збірки -
Кісточка (власний компілятор FPC-підмножини), запасний - FPC.

## Що вже працює

| Шар | Де | Стан |
|---|---|---|
| Сховище пакетів `ім'я-версія-хеш` | `tools/pascal/bazar_manager.pas` | install/remove/list/check/gc --dry-run |
| NAR, narinfo, підписи й довіра | `bazar_nar.pas`, `bazar_narinfo*.pas`, `bazar_trust*.pas` | працює, звіряється з guix |
| Збірка пакета з джерел | `bazar_build.pas`, `bazar_cpu_build.pas` | `bazar build ДЖЕРЕЛА ПРОЄКТ.pas` (FPC, кеш за вмістом) |
| Кісточка як бекенд збірки | `bazar_kistochka_build.pas` | `bazar build ... --fpc ПУТЬ/kistochka` (базова x86-64, v1) |
| Індекс bazar-cache | `bazar/index.txt` у гілці `bazar-cache` | `bazar install`, `bazar system manifest` |
| Маніфест покоління | `bazar_system_manifest.pas` | `bazar system manifest ІНДЕКС --generation N [--previous M]` |
| Покоління на диску | `bazar_system_generation.pas` | `bazar system switch/rollback/current КАТАЛОГ` |
| Збірка системи з декларації | `bazar_system_decl.pas`, `bazar_system_build.pas` | `bazar system build ДЕКЛАРАЦІЯ --root СХОВИЩЕ --out КЕШ` (усі пакети з джерел → nar/, narinfo, index.txt, system.manifest) |

### Покоління

```
КАТАЛОГ/generations/<N>   незмінний маніфест покоління N
КАТАЛОГ/current           номер активного покоління
```

```sh
bazar system manifest ../../bazar/index.txt --generation 1 --system-dir /var/lib/bazar/system
bazar system switch  /var/lib/bazar/system --generation 1
bazar system current /var/lib/bazar/system
bazar system manifest ../../bazar/index.txt --generation 2 --previous 1 --system-dir /var/lib/bazar/system
bazar system switch  /var/lib/bazar/system --generation 2
bazar system rollback /var/lib/bazar/system      # назад на previous= з маніфеста
```

Покоління незмінне: повторний запис номера - відмова. `current` пишеться
через тимчасовий файл і перейменування. Відкат веде на `previous=` з
маніфеста активного покоління; з першого покоління відкотитись нема куди -
відмова.

## Чого ще немає

1. **Активація покоління** - профіль із симлінками на пакети покоління
   (як `guix system switch` робить `/run/current-system`).
2. **Інсталятор** - `bazar_install_plan.pas` уже описує план установки з
   маніфеста, але до поколінь і CLI не під'єднаний.
3. **Налаштування** - декларативний опис (сервіси, користувачі, мова)
   у тому самому маніфесті покоління.
4. **Збірка з декларації до образу** - `bazar system build` уже пише кеш і
   `system.manifest`; лишається з'єднати його з `bazar system image` і
   поколіннями на диску.

## Порядок роботи

Кожен крок - окремий коміт у `main` зі своїм самотестом у
`tools/pascal/Makefile` і кроком у `.github/workflows/bazar.yml`; чуже
не ламати, ратчет покриття Кісточки (`tools/pascal/kistochka/tests/`)
не знижувати.
