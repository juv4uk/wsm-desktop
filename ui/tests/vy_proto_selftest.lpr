{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперев╕рка текстового протоколу поверхн╕ (vy_proto).
  Перев╕ря╓ меж╕ с╕тки, коректн╕ пов╕домлення, обр╕зан╕ та хибн╕ рядки,
  побудову меню й кодування под╕й. Не в╕дкрива╓ файл╕в ╕ пристро╖в.

  Запуск: vy_proto_selftest --selftest
}
program vy_proto_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_proto, vy_cells, vy_events, vy_layout, vy_wm;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

{ Коротк╕ рядки FPC мають CP_ACP. Протокол натом╕сть несе UTF-8 байти:
  прибира╓мо метадан╕ codepage без перекодування ╕ пор╕вню╓мо саме байти. }
function ProtocolBytes(const Value: UTF8String): RawByteString;
begin
  Result := RawByteString(Value);
  SetCodePage(Result, CP_NONE, False);
end;

function SameUtf8Bytes(const Actual: ShortString;
  const Expected: UTF8String): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if Length(Actual) <> Length(Expected) then
    Exit;
  for I := 1 to Length(Actual) do
    if Ord(Actual[I]) <> Ord(Expected[I]) then
      Exit;
  Result := True;
end;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name);
    if Detail <> '' then
      WriteLn('        ', Detail);
  end;
end;

procedure CheckRejected(const Name, Line: string; var Surface: TSurface);
var
  BeforeErrors: LongInt;
begin
  BeforeErrors := Surface.Errors;
  Check(Name + ': '#$D2#$D1#$C4#$CF#$CB' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', not SurfApply(Surface, Line), Line);
  Check(Name + ': '#$D0#$CF#$CD#$C9#$CC#$CB#$C1' '#$D7#$D2#$C1#$C8#$CF#$D7#$C1#$CE#$C1'', Surface.Errors = BeforeErrors + 1,
    IntToStr(Surface.Errors) + ' '#$DA#$C1#$CD#$A6#$D3#$D4#$D8' ' + IntToStr(BeforeErrors + 1));
end;

procedure TestSurfaceAndGrid;
var
  Surface: TSurface;
begin
  SurfInit(Surface, 0, 0);
  Check(#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' '#$D0#$CF#$DE#$C1#$D4#$CB#$CF#$D7#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2' '#$CF#$C2#$CD#$C5#$D6#$C5#$CE#$CF' '#$CD#$A6#$CE#$A6#$CD#$D5#$CD#$CF#$CD'',
    (Surface.Grid.Cols = 1) and (Surface.Grid.Rows = 1));

  SurfInit(Surface, 4, 3);
  Check(#$D0#$CF#$DE#$C1#$D4#$CB#$CF#$D7#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'',
    (Surface.Grid.Cols = 4) and (Surface.Grid.Rows = 3));
  Check(#$D3#$D4#$C1#$CE' '#$D0#$CF#$DE#$C9#$CE#$C1#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$D0#$CF#$CD#$C9#$CC#$CF#$CB'', Surface.Errors = 0);

  Check(#$D2#$CF#$DA#$CD#$A6#$D2' '#$D3#$A6#$D4#$CB#$C9' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$D7#$C5#$D2#$C8#$CE#$C0' '#$CD#$C5#$D6#$D5'',
    SurfApply(Surface, 'S 80 30'));
  Check(#$D7#$C5#$D2#$C8#$CE#$A6' '#$CD#$C5#$D6#$A6' '#$DA#$C1#$D3#$D4#$CF#$D3#$CF#$D7#$C1#$CE#$CF'',
    (Surface.Grid.Cols = GridColsMax) and (Surface.Grid.Rows = GridRowsMax));
  Check(#$D2#$CF#$DA#$CD#$A6#$D2' '#$D3#$A6#$D4#$CB#$C9' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$CE#$C9#$D6#$CE#$C0' '#$CD#$C5#$D6#$D5'',
    SurfApply(Surface, 'S 1 1'));
  Check(#$CE#$C9#$D6#$CE#$A6' '#$CD#$C5#$D6#$A6' '#$DA#$C1#$D3#$D4#$CF#$D3#$CF#$D7#$C1#$CE#$CF'',
    (Surface.Grid.Cols = 1) and (Surface.Grid.Rows = 1));

  SurfInit(Surface, 4, 3);
  Check(#$D2#$D1#$C4#$CF#$CB' '#$CB#$CC#$A6#$D4#$C9#$CE#$CF#$CB' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$C4#$D7#$C1' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1'',
    SurfApply(Surface, 'R 0 0 2 41:00000001 42:00000002'));
  Check(#$D0#$C5#$D2#$DB#$C1' '#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C1' '#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$C1'',
    (Surface.Grid.Cell[0].Ch = $41) and (Surface.Grid.Cell[0].Attr = 1));
  Check(#$C4#$D2#$D5#$C7#$C1' '#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C1' '#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$C1'',
    (Surface.Grid.Cell[1].Ch = $42) and (Surface.Grid.Cell[1].Attr = 2));

  CheckRejected(#$DB#$C9#$D2#$C9#$CE#$C1' '#$C2#$C5#$DA' '#$D7#$C9#$D3#$CF#$D4#$C9'', 'S 80', Surface);
  CheckRejected(#$CE#$D5#$CC#$D8#$CF#$D7#$C1' '#$DB#$C9#$D2#$C9#$CE#$C1'', 'S 0 3', Surface);
  CheckRejected(#$DB#$C9#$D2#$C9#$CE#$C1' '#$D0#$CF#$CE#$C1#$C4' '#$CD#$C5#$D6#$D5'', 'S 81 30', Surface);
  CheckRejected(#$D7#$C9#$D3#$CF#$D4#$C1' '#$D0#$CF#$CE#$C1#$C4' '#$CD#$C5#$D6#$D5'', 'S 80 31', Surface);
  CheckRejected(#$D2#$D1#$C4#$CF#$CB' '#$DA#$C1' '#$CE#$C9#$D6#$CE#$D8#$CF#$C0' '#$CD#$C5#$D6#$C5#$C0'', 'R 3 0 1 43:00000000', Surface);
  CheckRejected(#$D3#$D4#$CF#$D7#$D0#$C5#$C3#$D8' '#$DA#$C1' '#$D0#$D2#$C1#$D7#$CF#$C0' '#$CD#$C5#$D6#$C5#$C0'', 'R 0 4 1 43:00000000', Surface);
  CheckRejected(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C1' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$CB#$CC#$A6#$D4#$C9#$CE#$CF#$CB'', 'R 0 0 -1', Surface);
  CheckRejected(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$C2#$C5#$DA' '#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9'', 'R 0 0 1', Surface);
  CheckRejected(#$CE#$C5' hex '#$CB#$CF#$C4' '#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9'', 'R 0 0 1 GG:00000000', Surface);
  CheckRejected(#$CE#$C5' hex '#$C1#$D4#$D2#$C9#$C2#$D5#$D4'', 'R 0 0 1 41:0000000Z', Surface);
  Check(#$C8#$C9#$C2#$CE#$A6' '#$D2#$D1#$C4#$CB#$C9' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D0#$C9#$D3#$C1#$CC#$C9' '#$D0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$C0' '#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$D5'',
    (Surface.Grid.Cell[0].Ch = $41) and (Surface.Grid.Cell[0].Attr = 1));
end;

procedure TestTextCursorAndMenu;
var
  Surface: TSurface;
  I: LongInt;
  Line: RawByteString;
begin
  SurfInit(Surface, 8, 4);

  Check(#$CE#$C1#$DA#$D7#$C1' '#$D7#$A6#$CB#$CE#$C1' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'',
    SurfApply(Surface, ProtocolBytes('T '#$F7#$A6#$CB#$CE#$CF'')));
  Check(#$CE#$C1#$DA#$D7#$C1' '#$D7#$A6#$CB#$CE#$C1' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$C1'',
    SameUtf8Bytes(Surface.Title, #$F7#$A6#$CB#$CE#$CF''));
  Check(#$CB#$D5#$D2#$D3#$CF#$D2' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$D4#$D2#$C9' '#$DE#$C9#$D3#$CC#$C1'', SurfApply(Surface, 'P 7 3 1'));
  Check(#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$C9' '#$CA' '#$D7#$C9#$C4#$C9#$CD#$A6#$D3#$D4#$D8' '#$CB#$D5#$D2#$D3#$CF#$D2#$C1' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'',
    (Surface.CurX = 7) and (Surface.CurY = 3) and Surface.CurVisible);
  CheckRejected(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$C5' '#$D0#$CF#$D7#$A6#$C4#$CF#$CD#$CC#$C5#$CE#$CE#$D1' '#$CB#$D5#$D2#$D3#$CF#$D2#$C1'', 'P 8', Surface);
  Check(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$C9#$CA' '#$CB#$D5#$D2#$D3#$CF#$D2' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$D7' '#$D0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$A6#$CA' '#$D3#$D4#$C1#$CE'',
    (Surface.CurX = 7) and (Surface.CurY = 3) and Surface.CurVisible);

  Check(#$D0#$CF#$DE#$C1#$D4#$CF#$CB' '#$CD#$C5#$CE#$C0' '#$D3#$CB#$C9#$C4#$C1#$A4' '#$D0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$A6#$CA' '#$D7#$CD#$A6#$D3#$D4'',
    SurfApply(Surface, 'MB'));
  Check(#$D0#$A6#$D3#$CC#$D1' MB '#$CD#$C5#$CE#$C0' '#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$CA' '#$CE#$C5' '#$C7#$CF#$D4#$CF#$D7#$C5'',
    (Surface.Menu.MenuCount[0] = 0) and not Surface.MenuReady);
  Check(#$CE#$C1#$DA#$D7#$C1' '#$CD#$C5#$CE#$C0' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'',
    SurfApply(Surface, ProtocolBytes('MT 0 '#$E6#$C1#$CA#$CC'')));
  Check(#$CE#$C1#$DA#$D7#$C1' '#$CD#$C5#$CE#$C0' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$C1'',
    SameUtf8Bytes(Surface.Menu.MenuName[0], #$E6#$C1#$CA#$CC''));
  CheckRejected(#$A6#$CE#$C4#$C5#$CB#$D3' '#$CD#$C5#$CE#$C0' '#$DA#$C1' '#$D7#$C5#$D2#$C8#$CE#$D8#$CF#$C0' '#$CD#$C5#$D6#$C5#$C0'', 'MT 10 '#$F0#$CF#$DA#$C1'', Surface);
  CheckRejected(#$CE#$C1#$DA#$D7#$C1' '#$CD#$C5#$CE#$C0' '#$C2#$C5#$DA' '#$A6#$CE#$C4#$C5#$CB#$D3#$D5'', 'MT', Surface);

  Line := ProtocolBytes('MI 0 42 ctrl+s' + #9 + #$FA#$C2#$C5#$D2#$C5#$C7#$D4#$C9'');
  Check(#$D0#$D5#$CE#$CB#$D4' '#$CD#$C5#$CE#$C0' '#$DA' '#$CB#$CF#$CD#$C1#$CE#$C4#$CF#$C0' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', SurfApply(Surface, Line));
  Check(#$D0#$D5#$CE#$CB#$D4' '#$CD#$C5#$CE#$C0' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5', '#$D0#$A6#$C4#$CB#$C1#$DA#$CB#$D5' '#$CA' '#$D4#$C5#$CB#$D3#$D4'',
    (Surface.Menu.MenuCount[0] = 1) and
    (Surface.Menu.MenuItems[0, 0].Cmd = CmdAppBase + 42) and
    (Surface.Menu.MenuItems[0, 0].Hint = 'ctrl+s') and
    SameUtf8Bytes(Surface.Menu.MenuItems[0, 0].Text, #$FA#$C2#$C5#$D2#$C5#$C7#$D4#$C9''));

  Line := 'MI 0 x '#$C2#$C5#$DA' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6'' + #9 + #$EE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$CF'';
  Check(#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C9#$CA' '#$D0#$D5#$CE#$CB#$D4' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', SurfApply(Surface, Line));
  Check(#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C9#$CA' '#$D0#$D5#$CE#$CB#$D4' '#$CD#$C1#$A4' MiDisabled',
    Surface.Menu.MenuItems[0, 1].Cmd = MiDisabled);

  Line := 'MI 0 - ' + #9 + #$F2#$CF#$DA#$C4#$A6#$CC#$C0#$D7#$C1#$DE'';
  Check(#$D2#$CF#$DA#$C4#$A6#$CC#$C0#$D7#$C1#$DE' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', SurfApply(Surface, Line));
  Check(#$D2#$CF#$DA#$C4#$A6#$CC#$C0#$D7#$C1#$DE' '#$CD#$C1#$A4' MiSeparator',
    Surface.Menu.MenuItems[0, 2].Cmd = MiSeparator);

  CheckRejected(#$D0#$D5#$CE#$CB#$D4' '#$CD#$C5#$CE#$C0' '#$C2#$C5#$DA' '#$D4#$C1#$C2#$D5#$CC#$D1#$C3#$A6#$A7'', 'MI 0 7 '#$C2#$C5#$DA'-'#$D4#$C1#$C2#$D5'', Surface);
  CheckRejected(#$CE#$C5#$DE#$C9#$D3#$CC#$CF#$D7#$C1' '#$C4#$A6#$D1' '#$CD#$C5#$CE#$C0'', 'MI 0 z hint' + #9 + #$E8#$C9#$C2#$CE#$CF'', Surface);
  CheckRejected(#$A6#$CE#$C4#$C5#$CB#$D3' '#$CD#$C5#$CE#$C0' '#$DA#$C1' '#$D7#$C5#$D2#$C8#$CE#$D8#$CF#$C0' '#$CD#$C5#$D6#$C5#$C0'', 'MI 10 7 hint' + #9 + #$E8#$C9#$C2#$CE#$CF'', Surface);

  for I := 1 to MenuItemMax - 3 do
  begin
    Line := 'MI 0 5 F5' + #9 + #$F0#$D5#$CE#$CB#$D4'';
    Check(#$C4#$CF#$C4#$C1#$D7#$C1#$CE#$CE#$D1' '#$D0#$D5#$CE#$CB#$D4#$D5' '#$CD#$C5#$CE#$C0' ' + IntToStr(I), SurfApply(Surface, Line));
  end;
  Check(#$CD#$C5#$CE#$C0' '#$D7#$CD#$A6#$DD#$D5#$A4' '#$D2#$A6#$D7#$CE#$CF' MenuItemMax '#$D0#$D5#$CE#$CB#$D4#$A6#$D7'',
    Surface.Menu.MenuCount[0] = MenuItemMax);
  CheckRejected(#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1' '#$D0#$D5#$CE#$CB#$D4#$A6#$D7' '#$CD#$C5#$CE#$C0'',
    'MI 0 5 F5' + #9 + #$FA#$C1#$CA#$D7#$C9#$CA'', Surface);

  Check(#$CD#$C5#$CE#$C0' '#$D0#$CF#$DA#$CE#$C1#$DE#$C1#$A4#$D4#$D8#$D3#$D1' '#$C7#$CF#$D4#$CF#$D7#$C9#$CD'', SurfApply(Surface, 'ME'));
  Check('ME '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C0#$A4' MenuReady', Surface.MenuReady);
  Check(#$CB#$C1#$C4#$D2' '#$D0#$CF#$DA#$CE#$C1#$DE#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA#$C1#$D7#$C5#$D2#$DB#$C5#$CE#$C9#$CD'', SurfApply(Surface, 'F'));
  Check('F '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C0#$A4' Dirty', Surface.Dirty);
  Check(#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', SurfApply(Surface, 'Q'));
  Check('Q '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C0#$A4' CloseRequested', Surface.CloseRequested);
  CheckRejected(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$D0#$D2#$CF#$D4#$CF#$CB#$CF#$CC#$D5'', '?', Surface);

  Check('MB '#$CF#$DE#$C9#$DD#$C1#$A4' '#$CD#$C5#$CE#$C0' '#$D0#$A6#$D3#$CC#$D1' '#$DA#$C1#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1'', SurfApply(Surface, 'MB'));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$CF#$C7#$CF' MB '#$CC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB' '#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA'',
    Surface.Menu.MenuCount[0] = 0);
end;

procedure TestEventEncoding;
var
  Cells: array[0..0] of TCell;
begin
  LayoutCur := LayoutUs;
  Check(#$CC#$C1#$D4#$C9#$CE#$D3#$D8#$CB#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$CB#$CF#$C4#$D5#$A4#$D4#$D8#$D3#$D1' '#$C6#$A6#$DA#$C9#$DE#$CE#$C9#$CD' '#$D3#$CB#$C1#$CE'-'#$CB#$CF#$C4#$CF#$CD'',
    PhysKey(Ord('a'), 0) = $03001E61);
  Check('Shift '#$DA#$CD#$A6#$CE#$C0#$A4' '#$D3#$C9#$CD#$D7#$CF#$CC' '#$A6' '#$D0#$D2#$C1#$D0#$CF#$D2#$C5#$C3#$D8'',
    PhysKey(Ord('a'), modShift) = $03011E41);
  Check('Ctrl+Alt+F1 '#$DA#$C1#$D2#$C5#$DA#$C5#$D2#$D7#$CF#$D7#$C1#$CE#$CF' '#$DA#$C1' '#$D3#$C9#$D3#$D4#$C5#$CD#$CF#$C0'',
    PhysKey(kF1, modCtrl or modAlt) = 0);
  Check('Super '#$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$A4#$D4#$D8#$D3#$D1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$A6'',
    PhysKey(Ord('a'), modSuper) = 0);
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$C6#$A6#$DA#$C9#$DE#$CE#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    PhysKey(-1, 0) = 0);

  Check(#$D2#$D1#$C4#$CF#$CB' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$CF#$C2#$CF#$CC#$CF#$CE#$CB#$C9'', vy_proto.EvKey(123) = 'K 123');
  Check(#$D2#$D1#$C4#$CF#$CB' '#$CD#$C9#$DB#$A6' '#$CF#$C2#$CF#$CC#$CF#$CE#$CB#$C9'', vy_proto.EvMouse(2, 3, 1) = 'X 2 3 1');
  Check(#$D2#$D1#$C4#$CF#$CB' '#$CB#$CF#$CD#$C1#$CE#$C4#$C9' '#$CF#$C2#$CF#$CC#$CF#$CE#$CB#$C9'', vy_proto.EvCommand(142) = 'C 142');
  Check(#$D2#$D1#$C4#$CF#$CB' '#$DA#$CD#$A6#$CE#$C9' '#$D2#$CF#$DA#$CD#$A6#$D2#$D5' '#$CF#$C2#$CF#$CC#$CF#$CE#$CB#$C9'', vy_proto.EvSize(80, 30) = 'Z 80 30');
  Check(#$D2#$D1#$C4#$CF#$CB' '#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1' '#$CF#$C2#$CF#$CC#$CF#$CE#$CB#$C9'', vy_proto.EvClose = 'Q');
  Check(#$D0#$CF#$D7#$A6#$C4#$CF#$CD#$CC#$C5#$CE#$CE#$D1' '#$D2#$CF#$DA#$CD#$A6#$D2#$D5' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9'', vy_proto.MsgSize(80, 30) = 'S 80 30');
  Check(#$D0#$CF#$D7#$A6#$C4#$CF#$CD#$CC#$C5#$CE#$CE#$D1' '#$DA#$C1#$D7#$C5#$D2#$DB#$C5#$CE#$CE#$D1' '#$CB#$C1#$C4#$D2#$D5'', vy_proto.MsgFlush = 'F');

  Cells[0].Ch := Ord('A');
  Cells[0].Attr := 3;
  Check(#$D0#$CF#$D7#$A6#$C4#$CF#$CD#$CC#$C5#$CE#$CE#$D1' '#$CB#$CC#$A6#$D4#$C9#$CE#$CF#$CB' '#$CD#$C1#$A4' hex-'#$D0#$CF#$CC#$D1'',
    vy_proto.MsgCells(2, 1, Cells) = 'R 2 1 1 41:3',
    vy_proto.MsgCells(2, 1, Cells));
end;

var
  WantSelftest: Boolean;
  I: LongInt;
begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_proto_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_proto: '#$D3#$C1#$CD#$CF#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1'');
  TestSurfaceAndGrid;
  TestTextCursorAndMenu;
  TestEventEncoding;
  WriteLn;
  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, '; '#$D0#$CF#$CD#$C9#$CC#$CF#$CB': ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_PROTO_SELFTEST_OK');
end.
