<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

# `wsm_pe_exports` - читач метаданих PE без виконання коду

Невелика програма Free Pascal, яка чита╓ **т╕льки** заголовки PE/COFF ╕ таблицю
експорту: `MZ`/`PE` сигнатури, machine/bits, розд╕ли, RVA->file offset,
`IMAGE_EXPORT_DIRECTORY`, EAT, таблиц╕ ╕мен ╕ forwarder-рядки. Вона не завантажу╓
DLL, не виклика╓ жодно╖ експортовано╖ функц╕╖ й не чита╓ т╕ло коду.

```sh
make
./wsm_pe_exports /path/to/driver.dll
```

Вив╕д - один рядок канон╕чного JSON:

```json
{"format":"pe","machine":"amd64","bits":64,"export_count":2,"exports":[{"ordinal":1,"name":"FxDriverEntryUm","rva":114208,"forwarder":null},...]}
```

Ordinal-only записи мають `"name":null`; forwarded exportи м╕стять рядок у
`"forwarder"`. Похибки (обр╕заний файл, в╕дсутня сигнатура, RVA поза розд╕лами,
неправильн╕ л╕чильники) дають exit code `1` ╕ пов╕домлення на stderr, а не
частковий JSON.

Це **лише структурний ╕нвентар**. В╕н не доводить, що функц╕я працю╓, що DLL
завантажена, що пристр╕й присутн╕й на H170 або що драйвер ма╓ Linux-екв╕валент.
Детальн╕ меж╕ й pinned evidence: [OWNER-HARDWARE-REFERENCE.md](../../docs/hardware/OWNER-HARDWARE-REFERENCE.md).

Л╕ценз╕я нашого власного коду: `LicenseRef-VOLNOSTI`. Жоден vendor-код, дамп або
б╕нарний файл до репозитор╕ю не дода╓ться.
