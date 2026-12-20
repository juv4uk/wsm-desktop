{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Агрегат, б╕льший за 1 МБ. Межа MaxAggregate була 1048576, а арена
  AST К╕сточки - 1 572 864 байт (32768 вузл╕в по 48), тож
  kistochka_ast.pas не генерувався. Тепер межа 4 МБ. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_big_aggregate;
const
  Count = 32768;
type
  TCell = record
    A, B, C, D, E, F: LongInt;
  end;
  TBig = record
    Cells: array[0..Count - 1] of TCell;
    Used: LongInt;
  end;
var
  G: TBig;
begin
  G.Used := 0;
  G.Cells[0].A := 7;
  G.Cells[Count - 1].F := 9;
  if G.Cells[0].A <> 7 then
    Halt(1);
  if G.Cells[Count - 1].F <> 9 then
    Halt(2);
end.
