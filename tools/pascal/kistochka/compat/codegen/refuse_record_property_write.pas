{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Запис через властивість запису — відмова.

  `property X: T read F;` читає поле `F` і не дає його змінити: у FPC
  такий вираз не компілюється (`No member is provided to access property`),
  тож Кісточка відмовляє замість того, щоб тихо писати в поле основи.
  Форма з `write`/`index`/`default` і getter-функція теж поза підмножиною:
  вони вимагають методів у записі, яких Кісточка не знає. }
{$mode objfpc}{$H-}{$modeswitch advancedrecords}{$CODEPAGE UTF8}
program refuse_record_property_write;

type
  TProof = record
  private
    FBase: QWord;
  public
    property Base: QWord read FBase;
  end;

var
  P: TProof;

begin
  P.FBase := 1;
  P.Base := 5;
end.
