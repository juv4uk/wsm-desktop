{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Заголовки в interface, тіла - нижче в implementation. Виклик із тіла, що
  стоїть вище за тіло викликаного, мусить знайти заголовок. }
unit kmod_call_below;

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

interface

procedure First(var Total: LongInt);
procedure AddLater(var Acc: LongInt; Value: LongInt);
function Twice(N: LongInt): LongInt;

implementation

procedure First(var Total: LongInt);
begin
  AddLater(Total, 5);
  AddLater(Total, 7);
  Total := Total + Twice(4);
end;

procedure AddLater(var Acc: LongInt; Value: LongInt);
begin
  Acc := Acc + Value;
end;

function Twice(N: LongInt): LongInt;
begin
  Twice := N * 2;
end;

end.
