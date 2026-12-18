# Походження рел╕зних артефакт╕в: provenance-атестац╕╖

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **досл╕дження** - вх╕дн╕ дан╕ для р╕шення про пол╕тику п╕дпису образ╕в (M6), не р╕шення
- Прим╕тка 2026-12-15: workflow `release-minimal-live.yml`, що наведено в прикладах, вилучено разом з╕ старим ISO; текст лиша╓ться як ╕стор╕я досл╕дження.
- Дата: 2026-11-26
- Пов'язане: [#405](https://github.com/juv4uk/wsm-desktop/pull/405) (зб╕рка й публ╕кац╕я ISO в CI), [VERIFIED-ARTIFACTS.md](VERIFIED-ARTIFACTS.md) (що вже перев╕рено), [UPSTREAMS.md](UPSTREAMS.md) (SBOM ╕з `guix graph`), [RELEASE-TAGS.md](RELEASE-TAGS.md) (семантика та ц╕л╕сн╕сть Git-тег╕в)

## Що це да╓

Зараз дов╕ра до нашого ISO трима╓ться на трьох речах: SHA-256 у `SHA256SUMS`, запис у [VERIFIED-ARTIFACTS.md](VERIFIED-ARTIFACTS.md) ╕ те, що людина бачить workflow у GitHub Actions. Це в╕дпов╕да╓ на питання ~файл не з╕псований?~, але не на питання ~цей файл справд╕ з╕брав наш workflow ╕з цього ком╕ту?~.

GitHub Actions ум╕╓ в╕дпов╕дати на друге: `actions/attest@v4` створю╓ п╕дписану (Sigstore) атестац╕ю, яка прив'язу╓ артефакт до workflow, репозитор╕ю, ком╕ту й под╕╖, що його запустила. Це SLSA v1.0 Build Level 2 - р╕вень, який да╓ зв'язок ~артефакт <-> ╕нструкц╕╖ зб╕рки~, але не гаранту╓, що сам артефакт безпечний.

## Як це вигляда╓ в workflow

```yaml
permissions:
  id-token: write        # OIDC-токен для Sigstore-сертиф╕ката
  attestations: write    # зберегти атестац╕ю
  artifact-metadata: write

steps:
  - uses: actions/attest@v4
    with:
      subject-path: build/wsm-desktop-live.iso
```

Перев╕рка на боц╕ користувача:

```sh
gh attestation verify wsm-desktop-live.iso --repo juv4uk/wsm-desktop
```

Другий режим - атестац╕я SBOM (`sbom-path`), яка прийма╓ SPDX або CycloneDX. Це стику╓ться з тим, що Guix ум╕╓ видавати CycloneDX ╕з `guix graph`: provenance каже ~хто з╕брав~, SBOM каже ~з чого склада╓ться~.

## Чого це не да╓

- **Не зам╕ню╓ п╕дпис нашим ключем.** Атестац╕я п╕дписана короткоживучим сертиф╕катом GitHub, а не ключем про╓кту. Пол╕тика п╕дпису образ╕в у WSM ще не визначена - це окреме р╕шення M6.
- **Не перев╕ря╓, що артефакт безпечний.** Документац╕я GitHub прямо це каже: атестац╕я лише зв'язу╓ артефакт ╕з джерелом ╕ build instructions.
- **Не працю╓ без перев╕рки.** Атестац╕я, яку н╕хто не перев╕ря╓, не дода╓ безпеки; вона ма╓ сенс лише тод╕, коли `gh attestation verify` входить у нашу ж ╕нструкц╕ю перев╕рки.
- **Не для тестових зб╕рок.** Атестувати кожен CI-прог╕н - це шум; сенс мають лише артефакти, як╕ людина справд╕ запуска╓.
- **╤нфраструктурна залежн╕сть.** У публ╕чному репозитор╕╖ використову╓ться публ╕чний Sigstore; у приватному - приватний Sigstore GitHub, ╕ для цього потр╕бен Enterprise Cloud. Для нашого випадку (публ╕чний репозитор╕й) це не обмеження, але воно стане ним, якщо репозитор╕й колись закриють.

## В╕дтворюван╕сть образу - не те саме, що provenance

Provenance в╕дпов╕да╓ на ~хто ╕ з якого ком╕ту це з╕брав~. В╕дтворюван╕сть
в╕дпов╕да╓ на ╕нше: ~чи дасть повторна зб╕рка т╕ сам╕ байти?~. Друге - ╓дине,
що робить опубл╕кований SHA-256 перев╕рюваним кимось, кр╕м нас.

Що вимага╓ [reproducible-builds.org](https://reproducible-builds.org/docs/system-images/)
для ISO-образ╕в: св╕жий `xorriso`, який поважа╓ `SOURCE_DATE_EPOCH`; передача
`--modification-date`; ф╕ксований `isohybrid --id`; в╕дтворюван╕ initramfs.
Автор `xorriso` дода╓ важливе уточнення: ISO в╕дтворюваний гарантовано лише
**т╕╓ю ж верс╕╓ю** `xorriso`, `libisofs` ╕ `libisoburn`, тому верс╕╖ цих
╕нструмент╕в треба записувати й публ╕кувати разом з образом.

Наш `manifest.json` уже ф╕ксу╓: ком╕т джерела, `profile_sha256`, `channel_lock_sha256`,
`locked_guix_channel_commit`, вив╕д `guix --version` п╕д `time-machine`, SHA-256
образу й команду зб╕рки. Верс╕я `xorriso` прямо не записана, але вона пох╕дна
в╕д заф╕ксованого ком╕ту каналу - тобто п╕н каналу ╕ ╓ ф╕ксац╕╓ю ╕нструмент╕в.
Окреме поле з верс╕ями додало б читабельност╕, але не додало б доказу.

Корисний ор╕╓нтир - `mkosi` (про╓кт systemd), який збира╓ образи через
`systemd-repart` ╕ ма╓ для в╕дтворюваност╕ окрем╕ ручки: `SourceDateEpoch=`
(притиска╓ mtime файл╕в), `Seed=` (детерм╕нован╕ UUID ╕ PARTUUID зам╕сть
випадкових) ╕ `ToolsTree=` (ф╕ксу╓ верс╕╖ ╕нструмент╕в зб╕рки зам╕сть того, щоб
брати ╖х ╕з хоста). Для WSM `mkosi` не п╕дходить як зас╕б - в╕н обгорта╓
`dnf`/`apt`/`pacman`, а наш backend - Guix, - але список того, що лама╓
в╕дтворюван╕сть, у нього той самий.

Наск╕льки це недр╕бниця: ╕сну╓ окремий про╓кт
[`edgelesssys/reproducible-mkosi`](https://github.com/edgelesssys/reproducible-mkosi),
який документу╓ ~години налагодження~ ╕ десяток upstream-виправлень лише для
того, щоб дв╕ зб╕рки зб╕галися: поширення `SOURCE_DATE_EPOCH` у `systemd-repart`
╕ `mcopy`, нормал╕зац╕я mtime, сортування входу `cpio`, в╕дмова в╕д розширених
PAX-заголовк╕в ╕з atime/ctime. Тобто ~Guix ум╕╓ в╕дтворюван╕ ISO~ - це про
Guix, а не про наш образ: доки ми не зробили двох зб╕рок ╕ не пор╕вняли байти,
ми не зна╓мо, як╕ з цих пасток у нас ув╕мкнен╕.

**Чого в нас нема╓:** жодного прогону, який дов╕в би, що дв╕ зб╕рки дають той
самий SHA-256. Тому WSM не заявля╓ в╕дтворюван╕сть образу - лише provenance ╕
ц╕л╕сн╕сть. Твердження ~в╕дтворювано~ вимага╓ двох незалежних зб╕рок ╕
пор╕вняння байт╕в; доти це `not-tested`, а не властив╕сть.

## Якщо п╕дписувати самим: що зм╕нилося у cosign

Трет╓ питання з╕ списку нижче - ~чи дода╓мо власний п╕дпис поверх атестац╕╖~ - ма╓ тепер конкретну форму. Стан на 26.11.2026:

- **Cosign v3** (жовтень 2025) ув╕мкнув за замовчуванням новий формат bundle: п╕дписаний матер╕ал лежить в одному файл╕ разом ╕з сертиф╕катом, записом у transparency log та RFC 3161 timestamp. За такого bundle перев╕рка **не потребу╓ мереж╕** - достатньо локально╖ коп╕╖ trusted root. У v4 стар╕ прапорц╕ приберуть, тож покладатися на старий формат нема╓ сенсу.
- **Keyless п╕дпис прив'язу╓ артефакт до identity, а не до ключа**: сертиф╕кат короткоживучий ╕ виданий за OIDC-токеном (для GitHub Actions - `.../release.yml@refs/heads/main`). Перев╕рка формулю╓ться як ~п╕дписано саме цим workflow~, а не ~цим ключем~. Це зн╕ма╓ потребу збер╕гати приватний ключ, але дода╓ залежн╕сть в╕д стороннього identity provider - р╕вно та сама ╕нфраструктурна залежн╕сть, що вже описана вище для атестац╕й.
- **Два правила, як╕ легко порушити:** п╕дписувати треба **дайджест**, а не ╕м'я файлу, ╕ робити це **в тому ж job, де артефакт з╕брано** - ╕накше м╕ж зб╕ркою ╕ п╕дписом артефакт можна п╕дм╕нити.

Що це означа╓ для нас: власний п╕дпис - це не ~ще один `.sig`-файл поруч~. Якщо ми хочемо, щоб артефакт можна було перев╕рити офлайн, треба постачати bundle ╕ trusted root, а не сам лише п╕дпис. Це дода╓ до рел╕зу к╕лька файл╕в ╕ один крок перев╕рки - ╕ саме це варто зважити в ADR, а не вир╕шувати м╕ж д╕лом.

## Офлайн-перев╕рка GitHub Artifact Attestations

GitHub уже документу╓ офлайн-перев╕рку атестац╕й без додаткового Cosign signing step. На машин╕ з мережею треба п╕дготувати три реч╕: сам release artifact, bundle атестац╕╖ та snapshot trusted root.

Для конкретного артефакту:

```sh
gh attestation download path/to/wsm-desktop-live.iso \
  --repo juv4uk/wsm-desktop
gh attestation trusted-root > trusted_root.jsonl
```

Пот╕м перенести артефакт, отриманий bundle (файл з digest у назв╕) та `trusted_root.jsonl` в offline-середовище й виконати:

```sh
gh attestation verify path/to/wsm-desktop-live.iso \
  --repo juv4uk/wsm-desktop \
  --bundle path/to/attestation-bundle.jsonl \
  --custom-trusted-root trusted_root.jsonl \
  --signer-workflow juv4uk/wsm-desktop/.github/workflows/release-minimal-live.yml
```

Для автоматизовано╖ перев╕рки оч╕куваного GitHub repository ID використовувати JSON-вив╕д:

```sh
gh attestation verify path/to/wsm-desktop-live.iso \
  --repo juv4uk/wsm-desktop \
  --bundle path/to/attestation-bundle.jsonl \
  --custom-trusted-root trusted_root.jsonl \
  --signer-workflow juv4uk/wsm-desktop/.github/workflows/release-minimal-live.yml \
  --format json \
  --jq '.[].verificationResult.signature.certificate.sourceRepositoryIdentifier'
```

Числовий ID треба заздалег╕дь отримати з дов╕реного онлайн-джерела (`gh api repos/juv4uk/wsm-desktop --jq .id`) ╕ пор╕вняти з кожним ID у результат╕. Це важливо, бо офлайн-перев╕рка за `--repo owner/name` зв╕ря╓ п╕дписану назву, але не може виявити подальше перейменування репозитор╕ю або повторне використання старо╖ назви.

### Меж╕ trust-root snapshot

- Snapshot, отриманий через `gh attestation trusted-root`, не ма╓ вбудованого строку завершення, але його сл╕д оновлювати щоразу перед ╕мпортом нового набору п╕дписаних матер╕ал╕в.
- Ключ╕ Sigstore можуть ротуватися к╕лька раз╕в на р╕к. Старий snapshot не да╓ д╕знатися про в╕дкликання ключа п╕сля його створення; це властиве обмеження офлайн-модел╕, а не помилка команди.
- Для майбутнього WSM release workflow треба окремо вир╕шити, чи публ╕кувати bundle та snapshot як release assets. Поточний workflow перев╕ря╓ атестац╕ю онлайн до публ╕кац╕╖, але **ще не об╕ця╓ повний offline-verification kit**.
- Наявн╕сть bundle не зам╕ню╓ перев╕рку точного signer workflow, repository ID, source ref ╕ digest артефакту.

### Стан Cosign

Станом на 26.11.2026 upstream GitHub Releases показу╓ Cosign 3.1.4 як актуальний випуск 3.1.x. У 3.1.3 було виправлено verification bypass через неоч╕куваний public key у legacy bundle. Л╕н╕йка 3.1.x за замовчуванням створю╓ стандартизований новий bundle format ╕ продовжу╓ читати обидва формати. Тому, якщо M6 колись обере Cosign, WSM ма╓ вимагати новий bundle format ╕ в╕дхиляти legacy bundles у сво╖й policy; не покладатися на auto-detection як на security policy.

Джерела:
- [GitHub Docs - verifying attestations offline](https://docs.github.com/en/actions/how-tos/secure-your-work/use-artifact-attestations/verify-attestations-offline)
- [Cosign releases - new bundle default ╕ security fix для legacy bundle](https://github.com/sigstore/cosign/releases)

Цей розд╕л ф╕ксу╓ доступний механ╕зм ╕ його обмеження. В╕н не ратиф╕ку╓ M6, не дода╓ Cosign як залежн╕сть ╕ не зм╕ню╓ наб╕р release assets.

## Що з цим робити

Н╕чого не зм╕ню╓мо в цьому документ╕: це вх╕дн╕ дан╕. Р╕шення про provenance ╕ п╕дпис оформлю╓ться окремим ADR разом ╕з пол╕тикою п╕дпису образ╕в (M6), ╕ в ньому ма╓ бути три реч╕:

1. як╕ саме артефакти атестуються (рел╕зний ISO - так, щоденн╕ тестов╕ зб╕рки - н╕);
2. чи входить `gh attestation verify` в ╕нструкц╕ю перев╕рки поруч ╕з `SHA256SUMS`;
3. чи дода╓мо ми власний п╕дпис поверх атестац╕╖, чи поки поклада╓мося на не╖ - ╕ якщо дода╓мо, то cosign-ом keyless чи власним ключем, ╕ чи постача╓мо bundle з trusted root для офлайн-перев╕рки.

Джерела: [mkosi: SourceDateEpoch, Seed, ToolsTree](https://github.com/systemd/mkosi/blob/main/mkosi/resources/man/mkosi.1.md), [reproducible-mkosi: перел╕к upstream-виправлень](https://github.com/edgelesssys/reproducible-mkosi), [reproducible-builds.org - system images](https://reproducible-builds.org/docs/system-images/), [xorriso: reproducibility залежить в╕д верс╕╖ ╕нструмент╕в](https://lists.reproducible-builds.org/pipermail/rb-general/2025-April/003728.html), [GitHub Docs - artifact attestations](https://docs.github.com/en/actions/concepts/security/artifact-attestations), [actions/attest](https://github.com/actions/attest/), [gh attestation verify](https://cli.github.com/manual/gh_attestation_verify), [Sigstore: cosign v3 ╕ новий bundle](https://blog.sigstore.dev/cosign-3-0-available/), [cosign: офлайн-перев╕рка bundle](https://github.com/sigstore/cosign), [GitLab: keyless-п╕дпис артефакт╕в](https://docs.gitlab.com/ci/yaml/signing_examples/).
