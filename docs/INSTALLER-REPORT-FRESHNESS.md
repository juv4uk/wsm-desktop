# Свіжість звіту про обладнання

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Статус:** FPC UI model має freshness gate на основі переданого host-ом
> прапорця ReportFresh. Окремий повний session/topology verifier не входить
> до поточного FPC installer preview.

## Поточна поведінка

ui/src/vy_install.pas не читає годинник, boot ID, topology або report bytes.
Він приймає нормалізований TInstallerEvidence і блокує downstream кроки,
коли ReportPresent=false або ReportFresh=false. Повторне зчитування має
виконати власник hardware-report, а не UI-модель.

Це означає, що зелений freshness gate у UI є твердженням host-а, а не
самостійним криптографічним доказом FPC-модуля. Немає підстав називати
поточний UI gate завершеною перевіркою свіжості.

## Контракт майбутньої перевірки

Окремий verifier має звіряти точні байти звіту з digest плану, boot-session
digest, monotonic age, architecture, kernel release, boot mode та канонічний
device inventory digest. Невідомий або недоступний факт має давати
unverifiable, не fresh.

Freshness не є identity цільового диска. Перед будь-якою майбутньою
destructive операцією ціль треба повторно ідентифікувати окремим read-only
запитом, порівняти з явним вибором користувача та отримати окрему згоду.

Пов'язані матеріали: [модель UI інсталятора](INSTALLER-UI.md),
[докази профілю обладнання](HARDWARE-PROFILE-EVIDENCE.md).