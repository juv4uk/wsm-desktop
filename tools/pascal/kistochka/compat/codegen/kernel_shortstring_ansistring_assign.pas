{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Присвоєння між ShortString і AnsiString у режимі H+ - неявне перетворення,
  як у FPC.

  Стіни: `kernel/wsm_hwinfo.pas:258` (`Name := Info.Brand`, де `Brand:
  string[48]`, а `Name: string`) і `kernel/src/wsm.hwreport.pas:74`
  (`WsmHwInfo.Brand := WsmHwBrandText(Regs)` - назад, у string[48]).
  Обидва напрямки Кісточка відмовляла ceTypeMismatch: AnsiString приймав
  лише AnsiString, а ShortString-приймач - лише ShortString того самого
  дескриптора.

  Що перевіряється:
  - ShortString-поле запису й локальна ShortString у AnsiString (довжина й
    байти переносяться, як у FPC);
  - AnsiString у ShortString-приймач - із обрізанням до його місткості
    (11 знаків у string[10] дають 10, як у FPC);
  - порожній рядок з обох боків.

  Перевіряється весь stdout побайтово й код виходу: FPC і Кісточка мусять
  дати те саме. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_shortstring_ansistring_assign;

type
  THwInfo = record
    Brand: string[10];
    Vendor: string[12];
  end;

var
  Info: THwInfo;
  S: AnsiString;
  Short: ShortString;
  Blank: AnsiString;

begin
  Info.Brand := 'pentium-iii';
  S := Info.Brand;
  WriteLn(Length(S), ' [', S, ']');

  Info.Vendor := 'AuthenticAMD';
  S := Info.Vendor;
  WriteLn(Length(S), ' [', S, ']');

  Short := 'xyz';
  S := Short;
  WriteLn(Length(S), ' [', S, ']');

  S := 'abcdefghijklmnop';
  Info.Brand := S;
  WriteLn('[', Info.Brand, ']');

  Short := S;
  WriteLn(Length(Short), ' [', Short, ']');

  Blank := '';
  Info.Brand := Blank;
  WriteLn('[', Info.Brand, ']');
  S := Info.Brand;
  WriteLn(Length(S), ' [', S, ']');
end.
