# Пол╕тика продуктивност╕ та CPU-оптим╕зац╕й WSM

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **початкова арх╕тектурна пол╕тика; реал╕зац╕я поетапна**
- Критичний шлях до Hardware Preview RC1: **н╕**
- Батьк╕вське завдання: [#147 - принципи Clear Linux у WSM](https://github.com/juv4uk/wsm-desktop/issues/147)
- CPU evidence/runtime dispatch: [#148](https://github.com/juv4uk/wsm-desktop/issues/148)
- Проф╕л╕ Guix: [#149](https://github.com/juv4uk/wsm-desktop/issues/149)
- Stateless-конф╕гурац╕я: [#150](https://github.com/juv4uk/wsm-desktop/issues/150)
- Performance baseline: [#151](https://github.com/juv4uk/wsm-desktop/issues/151)

## 1. Мета та джерело ╕дей

WSM запозичу╓ з Intel Clear Linux OS принцип holistic performance engineering: оц╕нювати продуктивн╕сть на р╕вн╕ системи, toolchain, б╕бл╕отек, runtime та порядку запуску служб, а не зводити ╖╖ до одного параметра ядра.

Clear Linux описував per-package compiler flags, виб╕р GCC або Clang за результатами вим╕рювань, к╕лька вар╕ант╕в б╕бл╕отек п╕д CPU ISA та runtime dispatch. Це ц╕нн╕ ╕нженерн╕ практики, але не готова база для WSM: Clear Linux був оптим╕зований передус╕м для платформ Intel ╕ б╕льше не ╓ п╕дтримуваним дистрибутивом. WSM використову╓ його документац╕ю як ╕сторичне джерело дизайну, а реал╕зац╕ю буду╓ на активному upstream та GNU Guix.

Джерела:
- [Clear Linux - Performance](https://clearlinux.github.io/clear-linux-documentation/guides/clear/performance.html)
- [Clear Linux - About](https://clearlinux.github.io/about.html)
- [GCC - Function Multiversioning](https://gcc.gnu.org/onlinedocs/gcc/Function-Multiversioning.html)
- [GNU Guix - Using the Configuration System](https://guix.gnu.org/manual/en/html_node/Using-the-Configuration-System.html)

## 2. Арх╕тектурн╕ ╕нвар╕анти

1. **Portable baseline завжди ╕сну╓.** Базова система та кожна критична б╕бл╕отека повинн╕ працювати на м╕н╕мальн╕й апаратн╕й платформ╕, явно визначен╕й WSM.
2. **Не використовувати глобальний `-march=native`.** В╕н прив'язу╓ артефакт до CPU машини-збирача ╕ може зробити систему незавантажуваною на ╕ншому ПК.
3. **Не робити Intel vendor check зам╕сть capability check.** Р╕шення ╜рунту╓ться на доступному набор╕ ISA features, а не на рядку vendor/model.
4. **Спец╕ал╕зована реал╕зац╕я - лише оптим╕зац╕я.** Вона не зм╕ню╓ семантику програми; portable implementation залиша╓ться fallback.
5. **Runtime-visible capabilities не ╓ гарант╕╓ю функц╕онально╖ сум╕сност╕ пристрою.** CPU ISA facts не зам╕нюють driver/firmware evidence ╕ не означають, що GPU чи ╕нший пристр╕й працю╓.
6. **Жодних автоматичних hardware mutations.** Preflight не зм╕ню╓ governor, частоти, power limits, MSR, firmware чи системн╕ налаштування.
7. **Вим╕рювання важлив╕ш╕ за припущення.** Compiler, flags, б╕бл╕отеку або boot sequence зм╕ню╓мо лише тод╕, коли повторюваний тест показу╓ виграш без регрес╕╖ сум╕сност╕.

## 3. CPU capability evidence

### Поточний стан

Hardware report v1.0.0 м╕стить CPU model/vendor як identity, але не ма╓ нормал╕зованого поля ISA capabilities. У v1.0.0 об'╓кти закрит╕ через `additionalProperties: false`; отже додавання нових пол╕в до наявного зв╕ту без зм╕ни верс╕╖ порушило б контракт.

**Не додавати CPU flags до v1.0.0.** Пропозиц╕я для v1.1.0 та сум╕сн╕сть producer/consumer ведуться окремо в #148 ╕ #5.

### Пропоноване джерело та семантика

Для першо╖ x86-реал╕зац╕╖ розглядати лише kernel-exposed feature flags з `/proc/cpuinfo`. Не читати дов╕льн╕ MSR ╕ не виконувати власн╕ прив╕лейован╕ CPUID-посл╕довност╕. Не записувати весь raw `cpuinfo` у зв╕т.

- Збирати intersection flags для вс╕х online logical CPUs, а не лише першого процесора. Це консервативна сп╕льна множина, без припущень про scheduler-aware dispatch на heterogeneous cores.
- Ф╕ксувати, що це можливост╕, видим╕ поточному Linux kernel/process environment. Hypervisor, kernel policy або container можуть приховувати частину features.
- В╕дсутн╓, неповне чи некоректне джерело да╓ `unknown`, а не `unsupported`.
- Не виводити ISA level з CPU model string.
- Для ARM та ╕нших арх╕тектур використовувати окрем╕ арх╕тектурн╕ vocabulary; не мапити ╖х на x86 labels.

Майбутн╕й report field ма╓ м╕стити нормал╕зован╕ feature identifiers, provenance, observation time та scope. Raw feature line не потр╕бний. Schema evolution повинна збер╕гати окремий validator для кожно╖ п╕дтримувано╖ верс╕╖.

## 4. Runtime dispatch та спец╕ал╕зован╕ б╕бл╕отеки

GCC п╕дтриму╓ function multiversioning: дек╕лька реал╕зац╕й функц╕╖ можуть бути скомп╕льован╕ для р╕зних ISA extensions, а resolver обира╓ сум╕сну реал╕зац╕ю п╕д час виконання. Це приклад для виб╕ркових CPU-intensive routines, а не дозв╕л збирати весь дистрибутив ╕з найнов╕шими прапорцями.

Правила WSM:

- Починати з portable implementation ╕ визначено╖ baseline ABI.
- Додавати спец╕ал╕зований вар╕ант лише до конкретно╖ б╕бл╕отеки/функц╕╖ з вим╕ряним workload.
- Використовувати перев╕рений runtime resolver ╕з upstream toolchain; не реал╕зовувати власний низькор╕вневий dispatcher без потреби.
- Resolver ма╓ перев╕ряти вс╕ необх╕дн╕ CPU та OS-enabled features. Для AVX-family не можна вважати одного hardware flag достатн╕м, якщо середовище не п╕дтвердило п╕дтримку в╕дпов╕дного extended state.
- При нев╕дом╕й capability, невдалому resolver або неп╕дтримуваному CPU обира╓ться portable fallback.
- Артефакти збираються з pinned Guix inputs ╕ в╕дтворюваними параметрами. Host CPU збирача не може непом╕тно визначати ABI рел╕зного артефакту.

Перший кандидат на optimization pilot ма╓ бути б╕бл╕отекою з обмеженим hot path ╕ хорошим тестовим набором. Жоден кандидат не вибира╓ться заздалег╕дь без benchmark.

## 5. Compiler та package policy

- GCC - початковий стандартний toolchain, якщо конкретний package не ма╓ доведеного виграшу в╕д ╕ншого комп╕лятора.
- Clang/LLVM дозволя╓ться на р╕вн╕ окремого package, коли upstream п╕дтримка, коректн╕сть та повторюван╕ benchmarks виправдовують його.
- Compiler flags ф╕ксуються per-package у Guix package definition/variant, а не глобально для вс╕╓╖ системи.
- Не переносити патч╕ Clear Linux автоматично. Спочатку шукати upstream-реал╕зац╕ю; локальний patch потребу╓ окремого owner, тест╕в ╕ плану видалення п╕сля upstream merge.
- Не зм╕нювати optimisation level, LTO, PGO або linker flags лише заради красиво╖ конф╕гурац╕╖. Для кожного р╕шення записати вим╕рюваний результат ╕ вплив на розм╕р/час зб╕рки.
- Розм╕р closure, час зб╕рки та час виконання - р╕зн╕ вим╕ри; не оптим╕зувати один, замовчуючи ╕нш╕.

## 6. Проф╕л╕ системи зам╕сть паралельного package manager

╤дею Clear Linux functional bundles реал╕зувати нативними Guix manifests та Guix System configuration. Кандидати: Desktop, Developer, Creator ╕ явно опц╕йний Compatibility. ╥хн╕й склад, залежност╕, л╕ценз╕╖ та pinned availability визнача╓ #149.

WSM не дода╓ `swupd`, RPM, окремий bundle database чи другий activation manager. Власником системних пакет╕в, служб, generations ╕ rollback залиша╓ться Guix System зг╕дно з ADR 0004.

## 7. Stateless та в╕дновлення

Stateless означа╓ ч╕тке розд╕лення власност╕, а не в╕дсутн╕сть стану:

- immutable package artifacts належать Guix store;
- системна декларац╕я та системн╕ служби належать Guix System generation;
- administrator overrides мають явний шлях, precedence та перев╕рку конфл╕кт╕в;
- користувацьк╕ налаштування й документи належать користувачев╕ та переживають reconfigure;
- кеш╕, тимчасов╕ файли та runtime state мають визначену пол╕тику очищення;
- secrets/credentials не вбудовуються в world-readable generation або зв╕ти.

Точн╕ шляхи, ownership, retention та rollback semantics визнача╓ #150. WSM не перепису╓ вручну файли, якими керу╓ Guix, ╕ не створю╓ власного system activation manager.

## 8. Performance measurement

Benchmarks не входять до звичайного hardware preflight.

Кожен вим╕р повинен ф╕ксувати: commit, Guix channel revision, kernel, toolchain, package flags, CPU architecture/visible feature set, RAM, storage class, virtualization mode, power/governor state, command, repetitions та exit status.

- QEMU/TCG результати в╕докремлювати в╕д ф╕зичного обладнання.
- Виконувати щонайменше п'ять повтор╕в; публ╕кувати median та MAD або p90.
- В╕дд╕ляти cold start в╕д warm start ╕ build time в╕д runtime.
- Boot analysis ма╓ визначати окрем╕ milestones ╕ critical path служб, а не лише один загальний час.
- Regression threshold вводити лише п╕сля накопичення стаб╕льно╖ baseline на конкретному runner/hardware class.
- В╕дсутн╕й або зашумлений результат ма╓ стан `unknown`; не п╕дм╕няти його нулем чи pass.

П╕лотний протокол та harness ведуться у #151.

## 9. Режими живлення

Performance governor не ╓ ун╕версальним desktop default. WSM не коп╕ю╓ глобальне правило Clear Linux про максимальну частоту CPU на кожн╕й машин╕.

Можлив╕ користувацьк╕ режими - Balanced, Performance та Power Saving - потребують окремого досл╕дження. Перемикання ма╓ бути явним, оборотним, видимим у UI та коректним для п╕дтримуваних драйвер╕в/CPU. Нев╕домий або недоступний power control не повинен блокувати завантаження. До завершення #151 жоден такий режим не заявля╓ться як реал╕зований.

## 10. Етапи впровадження

1. Заф╕ксувати цю policy та перев╕рити ╖╖ в╕дпов╕дн╕сть Guix-first ADR.
2. У #148 погодити report v1.1.0 CPU evidence contract без зм╕ни v1.0.0.
3. У #149 визначити перший м╕н╕мальний Guix Desktop profile та його package closure.
4. У #150 визначити stateless ownership/rollback contract до появи реального installer APPLY.
5. У #151 створити reproducible benchmark baseline.
6. Лише п╕сля цього вибрати одну б╕бл╕отеку для runtime-dispatch pilot ╕ вим╕ряти ╖╖ на щонайменше двох р╕зних hardware classes.

## 11. Що не переносимо

- Intel-only CPU assumptions або вимогу AVX2/AVX-512 для базового boot.
- Глобальний `-march=native`.
- Performance governor як обов'язкове налаштування.
- Арх╕вн╕ Clear Linux package manager/build tools як паралельну ╕нфраструктуру.
- Не перев╕рен╕ patches/compiler flags та performance claims без benchmark evidence.
- Stress tests або power/thermal tuning у read-only preflight.
