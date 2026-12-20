{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест б╕бл╕отеки системних п╕ктограм: каталог, розм╕ри, ╕нверс╕я та меж╕ кадру. }
program vy_system_icons_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Failures := 0;
  Check(SystemIconCount = 32, 'каталог м╕стить 32 п╕ктограми');
  Check(SystemIconName(SystemIconHome) = 'Дом╕вка', 'перша назва каталогу');
  Check(SystemIconName(SystemIconCamera) = 'Камера', 'остання назва каталогу');
  Check(SystemIconName(-1) = '', 'в╕д' + #39 + '╓мний ╕ндекс поверта╓ порожню назву');
  Check(SystemIconName(SystemIconCount) = '', '╕ндекс за межею поверта╓ порожню назву');
  Check(SystemIconInkCount(-1) = 0, 'п╕драхунок поза нижньою межею безпечний');
  Check(SystemIconInkCount(SystemIconCount) = 0, 'п╕драхунок поза верхньою межею безпечний');

  for Icon := 0 to SystemIconCount - 1 do
  begin
    Check(SystemIconName(Icon) <> '', 'назва п╕ктограми ' + IntToStr(Icon));
    Check(SystemIconInkCount(Icon) > 0, 'непорожня п╕ктограма ' + IntToStr(Icon));

    FrameInit(NormalFrame, SystemIconSize, SystemIconSize);
    DrawSystemIcon(NormalFrame, 0, 0, Icon, False);
    BlackCount := 0;
    for Y := 0 to SystemIconSize - 1 do
      for X := 0 to SystemIconSize - 1 do
        if FrameGet(NormalFrame, X, Y) then
          Inc(BlackCount);
    Check(BlackCount = SystemIconInkCount(Icon), 'кадр зб╕га╓ться з чорнилом ' + IntToStr(Icon));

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
    Check(WhiteCount = SystemIconInkCount(Icon), '╕нверс╕я зм╕ню╓ лише штрихи ' + IntToStr(Icon));
  end;

  { Рендерер ма╓ показати частину знака та в╕дс╕кти решту за кра╓м кадру. }
  FrameInit(ClippedFrame, 12, 12);
  DrawSystemIcon(ClippedFrame, -8, -8, SystemIconHome, False);
  BlackCount := 0;
  for Y := 0 to 11 do
    for X := 0 to 11 do
      if FrameGet(ClippedFrame, X, Y) then
        Inc(BlackCount);
  Check((BlackCount > 0) and (BlackCount < SystemIconInkCount(SystemIconHome)),
    'частковий малюнок в╕дс╕ка╓ться без виходу за кадр');

  WriteLn('vy_system_icons selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
