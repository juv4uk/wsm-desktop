{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самозб╕рка: `Модуль.╤м'я` - глобальна зм╕нна, названа разом ╕з модулем.
  Доти К╕сточка в╕дмовляла `ceUnknownName` на ╕мен╕ модуля, ╕ саме на цьому
  спинявся `kistochka_codegen.pas` (`kistochka_codegen.Target := Target`).
  Читання й запис, ззовн╕ й усередин╕ модуля. FPC - еталон. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_qualified_global;

uses kmod_qualified;

var
  S: LongInt;

begin
  kmod_qualified.Base := 4;             { запис ззовн╕, явно названий модуль }
  SetBase(7);                           { запис усередин╕ модуля }
  S := kmod_qualified.Base + GetBase;   { 7 + 8 = 15: читання обома шляхами }
  if S <> 15 then Halt(1);
  if Base <> 7 then Halt(2);            { без квал╕ф╕катора - той самий глобал }
end.
