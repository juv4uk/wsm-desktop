# Перевірки кодування

Увесь текст репозиторію — Unicode у UTF-8 (вказівка власника, 24.12.2026).

- `scripts/check-utf8-sources.sh` — кожне Pascal-джерело читається як UTF-8,
  має активну `{$CODEPAGE UTF8}` і не містить відомих підмін літер рамками.
  Перевірка самої себе: `tests/test-utf8-sources-guard.sh`.
- `scripts/check-encoding-tree.sh` — те саме для всього дерева Git
  (`tools/pascal/wsm_encoding_scan.pas`), разом зі слідами побитого тексту.
  Перевірка самої себе: `tests/test-encoding-tree-scan.sh`.
- `scripts/check-encoding-maps.sh` — звіряє таблиці з `maps/` з `iconv`.

Таблиці `maps/` лишаються лише як дані, за якими сторожі впізнають побитий
текст. Кодуванням системи вони не є.

```sh
make check-encoding-maps
make check-utf8-sources
make check-encoding-tree
```
