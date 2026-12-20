{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_frame: п╕ксел╕, меж╕ кадру, клонування.

  Модуль кадру не мав перев╕рок. Покрито читання й запис п╕кселя,
  виходи за меж╕, в╕д'╓мн╕ координати, порожн╕й кадр ╕ те, що
  клон не под╕ля╓ пам'ять з ориг╕налом.

  Запуск: vy_frame_selftest --selftest }

program vy_frame_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_frame;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

var
  F, G: TFrame;
  B: Boolean;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_frame_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Розм╕ри ==');

  FrameInit(F, 80, 30);
  Check('ширина збережена', FrameW(F) = 80, Format('%d', [FrameW(F)]));
  Check('висота збережена', FrameH(F) = 30, Format('%d', [FrameH(F)]));

  WriteLn('== П╕ксел╕ ==');

  FrameInit(F, 80, 30);
  FrameSet(F, 5, 7, True);
  Check('запис ╕ читання зб╕гаються', FrameGet(F, 5, 7));
  FrameSet(F, 5, 7, False);
  Check('запис чорного чита╓ться як чорне', not FrameGet(F, 5, 7));

  WriteLn('== Меж╕ ==');

  FrameInit(F, 80, 30);
  Check('X за межею в╕дхиля╓ться', not FrameGet(F, 80, 0));
  Check('Y за межею в╕дхиля╓ться', not FrameGet(F, 0, 30));
  Check('в╕д''╓мний X в╕дхиля╓ться', not FrameGet(F, -1, 0));
  Check('в╕д''╓мний Y в╕дхиля╓ться', not FrameGet(F, 0, -1));
  FrameSet(F, 79, 29, True);
  Check('останн╕й п╕ксель доступний', FrameGet(F, 79, 29));

  FrameSet(F, 80, 0, True);
  FrameSet(F, -1, 0, True);
  FrameSet(F, 0, 30, True);
  Check('запис за межею не валить програму', True);

  WriteLn('== Порожн╕й кадр ==');

  FrameInit(F, 0, 0);
  Check('нульовий кадр не валить програму', True);
  Check('читання з нульового кадру в╕дхиля╓ться', not FrameGet(F, 0, 0));

  WriteLn('== Клон ==');

  FrameInit(F, 20, 10);
  FrameSet(F, 3, 3, True);
  FrameClone(F, G);
  Check('клон ма╓ ту саму ширину', FrameW(G) = 20);
  Check('клон ма╓ ту саму висоту', FrameH(G) = 10);
  Check('клон в╕дтворю╓ п╕ксель', FrameGet(G, 3, 3));

  FrameSet(G, 3, 3, False);
  Check('зм╕на клона не зачепила ориг╕нал', FrameGet(F, 3, 3),
    'ориг╕нал зм╕нився разом з клоном');

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
