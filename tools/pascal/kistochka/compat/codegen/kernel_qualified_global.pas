{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самозбірка: `Модуль.Ім'я` - глобальна змінна, названа разом із модулем.
  Доти Кісточка відмовляла `ceUnknownName` на імені модуля, і саме на цьому
  спинявся `kistochka_codegen.pas` (`kistochka_codegen.Target := Target`).
  Читання й запис, ззовні й усередині модуля. FPC - еталон. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_qualified_global;

uses kmod_qualified;

var
  S: LongInt;

begin
  kmod_qualified.Base := 4;             { запис ззовні, явно названий модуль }
  SetBase(7);                           { запис усередині модуля }
  S := kmod_qualified.Base + GetBase;   { 7 + 8 = 15: читання обома шляхами }
  if S <> 15 then Halt(1);
  if Base <> 7 then Halt(2);            { без кваліфікатора - той самий глобал }
end.
