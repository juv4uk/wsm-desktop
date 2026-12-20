{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперев╕рка текстового протоколу поверхн╕ (vy_proto).
  Перев╕ря╓ меж╕ с╕тки, коректн╕ пов╕домлення, обр╕зан╕ та хибн╕ рядки,
  побудову меню й кодування под╕й. Не в╕дкрива╓ файл╕в ╕ пристро╖в.

  Запуск: vy_proto_selftest --selftest
}
program vy_proto_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  Check(Name + ': рядок в╕дхилено', not SurfApply(Surface, Line), Line);
  Check(Name + ': помилка врахована', Surface.Errors = BeforeErrors + 1,
    IntToStr(Surface.Errors) + ' зам╕сть ' + IntToStr(BeforeErrors + 1));
end;

procedure TestSurfaceAndGrid;
var
  Surface: TSurface;
begin
  SurfInit(Surface, 0, 0);
  Check('нульовий початковий розм╕р обмежено м╕н╕мумом',
    (Surface.Grid.Cols = 1) and (Surface.Grid.Rows = 1));

  SurfInit(Surface, 4, 3);
  Check('початковий розм╕р збережено',
    (Surface.Grid.Cols = 4) and (Surface.Grid.Rows = 3));
  Check('стан почина╓ться без помилок', Surface.Errors = 0);

  Check('розм╕р с╕тки прийма╓ верхню межу',
    SurfApply(Surface, 'S 80 30'));
  Check('верхн╕ меж╕ застосовано',
    (Surface.Grid.Cols = GridColsMax) and (Surface.Grid.Rows = GridRowsMax));
  Check('розм╕р с╕тки прийма╓ нижню межу',
    SurfApply(Surface, 'S 1 1'));
  Check('нижн╕ меж╕ застосовано',
    (Surface.Grid.Cols = 1) and (Surface.Grid.Rows = 1));

  SurfInit(Surface, 4, 3);
  Check('рядок кл╕тинок прийма╓ два значення',
    SurfApply(Surface, 'R 0 0 2 41:00000001 42:00000002'));
  Check('перша кл╕тинка записана',
    (Surface.Grid.Cell[0].Ch = $41) and (Surface.Grid.Cell[0].Attr = 1));
  Check('друга кл╕тинка записана',
    (Surface.Grid.Cell[1].Ch = $42) and (Surface.Grid.Cell[1].Attr = 2));

  CheckRejected('ширина без висоти', 'S 80', Surface);
  CheckRejected('нульова ширина', 'S 0 3', Surface);
  CheckRejected('ширина понад межу', 'S 81 30', Surface);
  CheckRejected('висота понад межу', 'S 80 31', Surface);
  CheckRejected('рядок за нижньою межею', 'R 3 0 1 43:00000000', Surface);
  CheckRejected('стовпець за правою межею', 'R 0 4 1 43:00000000', Surface);
  CheckRejected('в╕д''╓мна к╕льк╕сть кл╕тинок', 'R 0 0 -1', Surface);
  CheckRejected('обр╕заний рядок без кл╕тинки', 'R 0 0 1', Surface);
  CheckRejected('не hex код кл╕тинки', 'R 0 0 1 GG:00000000', Surface);
  CheckRejected('не hex атрибут', 'R 0 0 1 41:0000000Z', Surface);
  Check('хибн╕ рядки не переписали попередню кл╕тинку',
    (Surface.Grid.Cell[0].Ch = $41) and (Surface.Grid.Cell[0].Attr = 1));
end;

procedure TestTextCursorAndMenu;
var
  Surface: TSurface;
  I: LongInt;
  Line: RawByteString;
begin
  SurfInit(Surface, 8, 4);

  Check('назва в╕кна прийма╓ться',
    SurfApply(Surface, ProtocolBytes('T В╕кно')));
  Check('назва в╕кна збережена',
    SameUtf8Bytes(Surface.Title, 'В╕кно'));
  Check('курсор прийма╓ три числа', SurfApply(Surface, 'P 7 3 1'));
  Check('координати й видим╕сть курсора збережено',
    (Surface.CurX = 7) and (Surface.CurY = 3) and Surface.CurVisible);
  CheckRejected('обр╕зане пов╕домлення курсора', 'P 8', Surface);
  Check('обр╕заний курсор не зм╕нив попередн╕й стан',
    (Surface.CurX = 7) and (Surface.CurY = 3) and Surface.CurVisible);

  Check('початок меню скида╓ попередн╕й вм╕ст',
    SurfApply(Surface, 'MB'));
  Check('п╕сля MB меню порожн╓ й не готове',
    (Surface.Menu.MenuCount[0] = 0) and not Surface.MenuReady);
  Check('назва меню прийма╓ться',
    SurfApply(Surface, ProtocolBytes('MT 0 Файл')));
  Check('назва меню збережена',
    SameUtf8Bytes(Surface.Menu.MenuName[0], 'Файл'));
  CheckRejected('╕ндекс меню за верхньою межею', 'MT 10 Поза', Surface);
  CheckRejected('назва меню без ╕ндексу', 'MT', Surface);

  Line := ProtocolBytes('MI 0 42 ctrl+s' + #9 + 'Зберегти');
  Check('пункт меню з командою прийма╓ться', SurfApply(Surface, Line));
  Check('пункт меню збер╕га╓ команду, п╕дказку й текст',
    (Surface.Menu.MenuCount[0] = 1) and
    (Surface.Menu.MenuItems[0, 0].Cmd = CmdAppBase + 42) and
    (Surface.Menu.MenuItems[0, 0].Hint = 'ctrl+s') and
    SameUtf8Bytes(Surface.Menu.MenuItems[0, 0].Text, 'Зберегти'));

  Line := 'MI 0 x без клав╕ш╕' + #9 + 'Недоступно';
  Check('вимкнений пункт прийма╓ться', SurfApply(Surface, Line));
  Check('вимкнений пункт ма╓ MiDisabled',
    Surface.Menu.MenuItems[0, 1].Cmd = MiDisabled);

  Line := 'MI 0 - ' + #9 + 'Розд╕лювач';
  Check('розд╕лювач прийма╓ться', SurfApply(Surface, Line));
  Check('розд╕лювач ма╓ MiSeparator',
    Surface.Menu.MenuItems[0, 2].Cmd = MiSeparator);

  CheckRejected('пункт меню без табуляц╕╖', 'MI 0 7 без-табу', Surface);
  CheckRejected('нечислова д╕я меню', 'MI 0 z hint' + #9 + 'Хибно', Surface);
  CheckRejected('╕ндекс меню за верхньою межею', 'MI 10 7 hint' + #9 + 'Хибно', Surface);

  for I := 1 to MenuItemMax - 3 do
  begin
    Line := 'MI 0 5 F5' + #9 + 'Пункт';
    Check('додавання пункту меню ' + IntToStr(I), SurfApply(Surface, Line));
  end;
  Check('меню вм╕щу╓ р╕вно MenuItemMax пункт╕в',
    Surface.Menu.MenuCount[0] = MenuItemMax);
  CheckRejected('переповнення пункт╕в меню',
    'MI 0 5 F5' + #9 + 'Зайвий', Surface);

  Check('меню познача╓ться готовим', SurfApply(Surface, 'ME'));
  Check('ME встановлю╓ MenuReady', Surface.MenuReady);
  Check('кадр познача╓ться завершеним', SurfApply(Surface, 'F'));
  Check('F встановлю╓ Dirty', Surface.Dirty);
  Check('закриття прийма╓ться', SurfApply(Surface, 'Q'));
  Check('Q встановлю╓ CloseRequested', Surface.CloseRequested);
  CheckRejected('нев╕дома команда протоколу', '?', Surface);

  Check('MB очища╓ меню п╕сля заповнення', SurfApply(Surface, 'MB'));
  Check('п╕сля повторного MB л╕чильник нульовий',
    Surface.Menu.MenuCount[0] = 0);
end;

procedure TestEventEncoding;
var
  Cells: array[0..0] of TCell;
begin
  LayoutCur := LayoutUs;
  Check('латинська клав╕ша коду╓ться ф╕зичним скан-кодом',
    PhysKey(Ord('a'), 0) = $03001E61);
  Check('Shift зм╕ню╓ символ ╕ прапорець',
    PhysKey(Ord('a'), modShift) = $03011E41);
  Check('Ctrl+Alt+F1 зарезервовано за системою',
    PhysKey(kF1, modCtrl or modAlt) = 0);
  Check('Super не переда╓ться програм╕',
    PhysKey(Ord('a'), modSuper) = 0);
  Check('нев╕дома ф╕зична клав╕ша в╕дхиля╓ться',
    PhysKey(-1, 0) = 0);

  Check('рядок клав╕ш╕ оболонки', vy_proto.EvKey(123) = 'K 123');
  Check('рядок миш╕ оболонки', vy_proto.EvMouse(2, 3, 1) = 'X 2 3 1');
  Check('рядок команди оболонки', vy_proto.EvCommand(142) = 'C 142');
  Check('рядок зм╕ни розм╕ру оболонки', vy_proto.EvSize(80, 30) = 'Z 80 30');
  Check('рядок закриття оболонки', vy_proto.EvClose = 'Q');
  Check('пов╕домлення розм╕ру програми', vy_proto.MsgSize(80, 30) = 'S 80 30');
  Check('пов╕домлення завершення кадру', vy_proto.MsgFlush = 'F');

  Cells[0].Ch := Ord('A');
  Cells[0].Attr := 3;
  Check('пов╕домлення кл╕тинок ма╓ hex-поля',
    vy_proto.MsgCells(2, 1, Cells) = 'R 2 1 1 41:3',
    vy_proto.MsgCells(2, 1, Cells));
end;

var
  WantSelftest: Boolean;
  I: LongInt;
begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('Використання: vy_proto_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_proto: самоперев╕рка');
  TestSurfaceAndGrid;
  TestTextCursorAndMenu;
  TestEventEncoding;
  WriteLn;
  WriteLn('Перев╕рок: ', Checks, '; помилок: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_PROTO_SELFTEST_OK');
end.
