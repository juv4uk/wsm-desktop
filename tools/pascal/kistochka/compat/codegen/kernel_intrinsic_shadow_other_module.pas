{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Глобальна змінна з іншого модуля НЕ глушить вбудовану System-процедуру:
  `Delete(S, 2, 2)` лишається System.Delete, хоч у замиканні є модуль із
  `Delete: LongWord` (ui/src/vy_x11.pas).

  Кісточка тримає глобальні всіх модулів замикання в одній таблиці, тож
  чужий `Delete` видно й там, де його не вживали; вбудоване System.Delete
  мусить від цього не зникати (FPC теж бере System.Delete, бо модуль із
  Delete програма не вживає напряму).

  Що перевіряється: System.Delete працює, поки в замиканні є чужий Delete
  (ui/src/vy_x11.pas має саме такий `Delete: LongWord`); усе порівнюється з
  FPC побайтно (stdout і код виходу). }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_intrinsic_shadow_other_module;

uses kmod_delete_user;

var
  S: string;

begin
  TouchDelete;
  S := 'abcdef';
  Delete(S, 2, 2);
  WriteLn(S);
  S := 'abcdef';
  Delete(S, 5, 100);
  WriteLn(S);
  S := 'abcdef';
  Delete(S, 10, 3);
  WriteLn(S);
end.
