{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Глобальна змінна Delete в іншому модулі (як Delete: LongWord у
  ui/src/vy_x11.pas). Її видно лише тому, хто цей модуль уживає, тож
  System.Delete у програмі мусить лишитися System.Delete
  (фікстура kernel_intrinsic_shadow_other_module). }
unit kmod_delete_global;

{$mode fpc}{$CODEPAGE UTF8}{$H+}

interface

var
  Delete: LongWord;

implementation

end.
