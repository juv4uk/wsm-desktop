# План: повторне використання Guix-артефакт╕в без втрати provenance

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Дата: 2026-11-26
- Статус: **proposed / design-only**; жодного нового cache, signing key або deployment path не вв╕мкнено
- База перев╕рки: `main@7edec7e2a7ce3a6664f55b1d8bfbe6b11822b9ad`
- Дотичн╕ р╕шення: [ADR 0001](../../decisions/0001-guix-as-system-foundation.md), [ADR 0004](../../decisions/0004-nix-guix-backend-strategy.md), [performance evidence](../../PERFORMANCE.md)
- Пов'язан╕ задач╕: [#1](https://github.com/juv4uk/wsm-desktop/issues/1), [#39](https://github.com/juv4uk/wsm-desktop/issues/39), [#151](https://github.com/juv4uk/wsm-desktop/issues/151)

## Нав╕що це досл╕дити

Omarchy 4.5 запровадила F1 installer, який розпакову╓ попередньо з╕браний root image ╕ дода╓ пакети конкретно╖ машини поверх нього; upstream пов╕домля╓ приблизно про дворазове скорочення часу ╕нсталяц╕╖ ([оф╕ц╕йний рел╕з](https://github.com/omacom/omarchy/releases/tag/v4.5.0), [пояснення F1](https://omarchy.org/news/2026/11/omarchy-4-5/)). Це корисний performance pattern, але його не можна механ╕чно перенести в WSM.

Для WSM екв╕валентом ма╓ бути не дов╕льний tar/rootfs ╕ не другий deployment engine, а **попередньо побудован╕ результати Guix derivations**, як╕ Guix може перев╕рено отримати як substitutes. Guix прив'язу╓ substitute до derivation output ╕ в╕дхиля╓ неавторизован╕ або некоректно п╕дписан╕ результати; дов╕ра визнача╓ться authorized-key ACL, а не самим URL сервера ([Guix Manual - substitutes and authentication](https://guix.gnu.org/manual/devel/en/html_node/Substitutes.html)). Для окремих derivations Guix також ма╓ `--rounds` для виявлення нев╕дтворюваних зб╕рок та `guix challenge` для з╕ставлення незалежних результат╕в ([Guix Manual - build options](https://guix.gnu.org/manual/devel/en/html_node/Invoking-guix-build.html)).

## Меж╕, як╕ не можна порушувати

1. **GNU Guix залиша╓ться ╓диним системним backend першого продуктового шляху.** Не створювати паралельний unpack/apply механ╕зм, який обходить майбутн╕й Guix deploy adapter.
2. **Free та Compatibility лишаються окремими продуктами й lock-файлами.** Не додавати Nonguix чи nonfree firmware до Free closure.
3. **Жодного неперев╕реного binary cache.** Не додавати substitute URL, публ╕чний ключ або автоматичний trust-on-first-use. Перед використанням заф╕ксувати effective substitute URLs ╕ fingerprints ключ╕в у disposable runner; зовн╕шн╕й WSM cache потребу╓ окремого ADR та ручного authorization.
4. **Не зм╕нювати channel pins у цьому досл╕дженн╕.** `channels.lock.scm` - точний input; його оновлення та автентиф╕кац╕я лишаються окремим release gate #39. Не використовувати `--disable-authentication`.
5. **Не зам╕нювати Guix покол╕ння rootfs-арх╕вом.** Майбутн╕й install path ма╓ збер╕гати Guix-native system generations ╕ контрольований rollback.
6. Жодних ф╕зичних диск╕в у CI/QEMU; жодного запуску `guix system init` на host disk.

## Запропонована модель

### 1. Базов╕ derivations

- Free live image буду╓ться лише з `systems/live-iso.scm` та `channels.lock.scm` через наявний `scripts/build_iso.sh` (`guix time-machine -C ... -- system image`).
- Для майбутнього installable system closure окремо досл╕дити derivation в╕д typed Guix system configuration. Не вважати live ISO готовою root filesystem для розгортання на диск.
- Сп╕льну, незалежну в╕д конкретно╖ машини частину тримати у Free base; hardware-specific firmware та Compatibility packages лишати окремими derivations ╕ окремим lock.
- Перший етап - отримання тих самих store outputs ╕з вже авторизованих Guix substitute servers, а не власний mirror.

### 2. Provenance кожного артефакту

Поточний build manifest уже ф╕ксу╓ source commit, profile hash, channel-lock hash, Guix revision/version, канали та SHA-256 файл╕в. До нього можна додати лише п╕сля окремого review:

- system target/architecture та image type;
- exact derivation path ╕ store output path;
- output NAR hash/size та статус: substitute hit або local build;
- effective substitute URLs ╕ fingerprints **вже авторизованих** ключ╕в;
- build log, exit code ╕ QEMU acceptance reference для конкретного артефакту.

SHA-256 ISO доводить ц╕л╕сн╕сть файла в╕дносно ман╕фесту, але сам по соб╕ не ╓ п╕дписом, доказом походження або доказом boot. П╕дпис release manifest - окрема д╕я з явним власником ключа.

### 3. Пор╕вняння продуктивност╕

До будь-якого performance claim:

1. Заф╕ксувати точн╕ source SHA, Guix верс╕ю, обидва lock inputs, machine/runner resources ╕ стан store.
2. На чистому disposable runner вим╕ряти cold build без локальних store outputs.
3. На тому самому lock повторити build ╕з доступними авторизованими substitutes; записати hit/miss для closure, обсяг завантаження ╕ локально╖ зб╕рки.
4. Пор╕вняти не лише час `guix system image`, а й повний майбутн╕й install path п╕сля його реал╕зац╕╖. Не видавати швидший live-ISO build за швидшу ╕нсталяц╕ю ОС.
5. Для стаб╕льного пор╕вняння - щонайменше п'ять повтор╕в, мед╕ану та розкид; використати вже додан╕ PSI/zram observations ╕з [#375](https://github.com/juv4uk/wsm-desktop/pull/375), але не трактувати system-wide pressure як причинний вплив одного workload.
6. Для вибраних derivations виконати повторну зб╕рку/незалежне пор╕вняння через штатн╕ Guix механ╕зми. Будь-яка р╕зниця блоку╓ публ╕кац╕ю як перев╕реного substitute.

Наявн╕сть високо╖ загально╖ доступност╕ substitutes у Guix QA не доводить, що конкретний WSM closure вже ╓ на сервер╕; availability потр╕бно м╕ряти для точних store paths ╕ pinned inputs ([Guix QA](https://qa.guix.gnu.org/branch/master), [Bordeaux build farm](https://bordeaux.guix.gnu.org/)).

## Етапи та acceptance gates

| Етап | Результат | Умова переходу |
| --- | --- | --- |
| A. Baseline | Cold build / warm build / substitute hit-rate для Free live image | Точн╕ lock, host resources, логи та п'ять вим╕р╕в |
| B. Store provenance | Manifest пов'язу╓ derivation, store output, NAR та source inputs | Перев╕рен╕ SHA ╕ п╕дпис/authorized key; жодного нев╕домого trust root |
| C. Independent reproducibility | Другий runner отриму╓ поб╕тово узгоджений output | `guix challenge` або в╕дпов╕дний `--rounds` gate усп╕шний |
| D. QEMU acceptance | Точний опубл╕кований образ завантажу╓ться в disposable QEMU/OVMF | Serial marker, exact image digest, exit code; boot не п╕дм╕ня╓ться build |
| E. Install-path evaluation | Guix-native deployment спожива╓ prebuilt closure, збер╕гаючи generation/rollback semantics | Окремий review Guix backend ╕ ручний acceptance до будь-яко╖ мутац╕╖ диска |

Етап E не входить у цей PR ╕ не дозволя╓ реал╕зувати destructive apply. Поточний installer backend ще не викону╓ повний physical deployment; цей план не зм╕ню╓ його статусу.

## Висновок

Запозичу╓мо з Omarchy **╕дею не повторювати однакову роботу при кожн╕й ╕нсталяц╕╖**, а не його root-image unpack implementation. Для WSM кандидат - перев╕рене повторне використання Guix store outputs ╕з точними pinned inputs, авторизованими п╕дписами й повною provenance. Поки що це план досл╕дження; channel locks, substitute trust, live recipe, system backend ╕ rollback не зм╕нюються.
