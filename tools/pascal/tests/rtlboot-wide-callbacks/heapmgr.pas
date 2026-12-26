{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Мінімальний тестовий попередник RTL heapmgr.

  wsm.rtlboot використовує heapmgr лише для порядку initialization:
  справжній heapmgr встановлює свій memory manager до ініціалізації
  wsm.rtlboot, після чого KHeapInstall замінює його.

  Цей тест перевіряє лише wide-string callbacks. Йому не потрібні
  процедури чи типи heapmgr, тому порожній unit дозволяє зібрати
  wsm.rtlboot нативним FPC без підміни callback-ів і без твердження,
  що тест перевірив поведінку реального heapmgr.
}
unit heapmgr;

{$mode objfpc}{$H-}{$J-}{$CODEPAGE UTF8}

interface

implementation

end.
