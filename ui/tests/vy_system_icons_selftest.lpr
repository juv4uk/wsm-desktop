{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест бібліотеки системних піктограм: каталог, розміри, інверсія та межі кадру. }
program vy_system_icons_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_frame, vy_system_icons;

var
  Failures, Icon, X, Y, BlackCount, WhiteCount: LongInt;
  NormalFrame, InverseFrame, ClippedFrame: TFrame;

procedure Check(const Condition: Boolean; const MessageText: string);
begin
  if not Condition then
  begin
    Inc(Failures);
    WriteLn('FAIL ', MessageText);
  end;
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Failures := 0;
  Check(SystemIconCount = 32, 'каталог містить 32 піктограми');
  Check(SystemIconName(SystemIconHome) = 'Домівка', 'перша назва каталогу');
  Check(SystemIconName(SystemIconCamera) = 'Камера', 'остання назва каталогу');
  Check(SystemIconName(-1) = '', 'від' + #39 + 'ємний індекс повертає порожню назву');
  Check(SystemIconName(SystemIconCount) = '', 'індекс за межею повертає порожню назву');
  Check(SystemIconInkCount(-1) = 0, 'підрахунок поза нижньою межею безпечний');
  Check(SystemIconInkCount(SystemIconCount) = 0, 'підрахунок поза верхньою межею безпечний');

  for Icon := 0 to SystemIconCount - 1 do
  begin
    Check(SystemIconName(Icon) <> '', 'назва піктограми ' + IntToStr(Icon));
    Check(SystemIconInkCount(Icon) > 0, 'непорожня піктограма ' + IntToStr(Icon));

    FrameInit(NormalFrame, SystemIconSize, SystemIconSize);
    DrawSystemIcon(NormalFrame, 0, 0, Icon, False);
    BlackCount := 0;
    for Y := 0 to SystemIconSize - 1 do
      for X := 0 to SystemIconSize - 1 do
        if FrameGet(NormalFrame, X, Y) then
          Inc(BlackCount);
    Check(BlackCount = SystemIconInkCount(Icon), 'кадр збігається з чорнилом ' + IntToStr(Icon));

    FrameInit(InverseFrame, SystemIconSize, SystemIconSize);
    for Y := 0 to SystemIconSize - 1 do
      for X := 0 to SystemIconSize - 1 do
        FrameSet(InverseFrame, X, Y, True);
    DrawSystemIcon(InverseFrame, 0, 0, Icon, True);
    WhiteCount := 0;
    for Y := 0 to SystemIconSize - 1 do
      for X := 0 to SystemIconSize - 1 do
        if not FrameGet(InverseFrame, X, Y) then
          Inc(WhiteCount);
    Check(WhiteCount = SystemIconInkCount(Icon), 'інверсія змінює лише штрихи ' + IntToStr(Icon));
  end;

  { Рендерер має показати частину знака та відсікти решту за краєм кадру. }
  FrameInit(ClippedFrame, 12, 12);
  DrawSystemIcon(ClippedFrame, -8, -8, SystemIconHome, False);
  BlackCount := 0;
  for Y := 0 to 11 do
    for X := 0 to 11 do
      if FrameGet(ClippedFrame, X, Y) then
        Inc(BlackCount);
  Check((BlackCount > 0) and (BlackCount < SystemIconInkCount(SystemIconHome)),
    'частковий малюнок відсікається без виходу за кадр');

  WriteLn('vy_system_icons selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
