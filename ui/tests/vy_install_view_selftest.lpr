{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест Koi8UPrefix ╕з vy_install_view: обр╕зання тексту д╕алогу.

  Внутр╕шн╕й текст - KOI8-U: один байт це одна л╕тера, тому обр╕зання
  по байту не може лишити половинку л╕тери. Перев╕ря╓мо саме це: межа
  байта зб╕га╓ться з межею л╕тери, а обр╕зок лиша╓ться преф╕ксом.

  Запуск: vy_install_view_selftest --selftest }

program vy_install_view_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_install, vy_install_view, vy_ctrl;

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

procedure TestShort;
begin
  Check('короткий ASCII без зм╕н', Koi8UPrefix('abc', 10) = 'abc',
    Koi8UPrefix('abc', 10));
  Check('р╕вно по меж╕', Koi8UPrefix('abc', 3) = 'abc', Koi8UPrefix('abc', 3));
  Check('порожн╕й рядок', Koi8UPrefix('', 5) = '');
  Check('нуль байт╕в', Koi8UPrefix('abc', 0) = '', Koi8UPrefix('abc', 0));
end;

procedure TestCyrillic;
var
  S: string;
begin
  S := 'В╕кно';
  Check('кирилиця ц╕лком', Koi8UPrefix(S, 10) = S, Koi8UPrefix(S, 10));
  { У KOI8-U 5 байт╕в - це р╕вно 5 л╕тер, р╕зати навп╕л н╕чого. }
  Check('п''ять байт╕в - п''ять л╕тер', Koi8UPrefix(S, 5) = S,
    Koi8UPrefix(S, 5));
  Check('обр╕зок це преф╕кс', Koi8UPrefix(S, 3) = 'В╕к',
    Koi8UPrefix(S, 3));
  Check('три байти - три л╕тери', Length(Koi8UPrefix(S, 3)) = 3,
    IntToStr(Length(Koi8UPrefix(S, 3))));
end;

procedure TestPrefixAlways;
var
  S: string;
  K: LongInt;
  Ok: Boolean;
begin
  S := 'В╕кно Ст╕л ╫анок';
  Ok := True;
  for K := 0 to Length(S) do
    if Copy(S, 1, Length(Koi8UPrefix(S, K))) <> Koi8UPrefix(S, K) then
      Ok := False;
  Check('за будь-яко╖ меж╕ результат це преф╕кс', Ok);
end;

procedure TestNeverGrows;
var
  S: string;
  K: LongInt;
  Ok: Boolean;
begin
  { Результат не може бути довшим за межу й за вх╕д. }
  S := 'В╕кно';
  Ok := True;
  for K := 0 to Length(S) + 5 do
    if Length(Koi8UPrefix(S, K)) > K then
      Ok := False;
  Check('результат не довший за межу', Ok);
end;


procedure TestCommandCodes;
var
  Cmds: array[0..4] of TInstallerCommand;
  Codes: array[0..4] of LongInt;
  I, J: LongInt;
  Ok: Boolean;
begin
  Cmds[0] := icBack;
  Cmds[1] := icNext;
  Cmds[2] := icCancel;
  Cmds[3] := icPreview;
  Cmds[4] := icJournal;
  for I := 0 to 4 do
    Codes[I] := InstallerViewCommandCode(Cmds[I]);

  { Ус╕ коди лежать у власному д╕апазон╕ в╕кна ╕нсталятора, вище за
    команди застосунку - ╕накше кл╕к по кнопц╕ ╕нсталятора виконав би
    чужу команду. }
  Ok := True;
  for I := 0 to 4 do
    if Codes[I] < InstallerViewCommandBase then
      Ok := False;
  Check('ус╕ коди вище за базу в╕кна', Ok);

  { Коди ун╕кальн╕: два р╕зн╕ пункти не можуть робити одне й те саме. }
  Ok := True;
  for I := 0 to 4 do
    for J := I + 1 to 4 do
      if Codes[I] = Codes[J] then
        Ok := False;
  Check('коди р╕зн╕', Ok);

  { Порядок оголошення збер╕га╓ться - ╕накше кнопки переплутаються
    м╕сцями без жодно╖ помилки комп╕ляц╕╖. }
  Ok := True;
  for I := 1 to 4 do
    if Codes[I] <> Codes[I - 1] + 1 then
      Ok := False;
  Check('коди йдуть п╕дряд у порядку оголошення', Ok);
end;

procedure TestBuild;
var
  View: TDialog;
  State: TInstallerState;
  I, Lists, Buttons: LongInt;
  TitleSeen: Boolean;
begin
  { Кожен крок мусить давати придатний д╕алог: список ╓, кнопки ╓,
    CancelCmd вказу╓ на команду скасування. }
  FillChar(State, SizeOf(State), 0);
  State.Current := isHardware;
  InstallerViewBuild(View, State);
  Check('д╕алог ма╓ елементи', View.Count > 0, IntToStr(View.Count));
  Check('CancelCmd - команда скасування',
    View.CancelCmd = InstallerViewCommandCode(icCancel),
    IntToStr(View.CancelCmd));

  Lists := 0;
  Buttons := 0;
  for I := 0 to View.Count - 1 do
  begin
    if View.Ctl[I].Kind = ckList then Inc(Lists);
    if View.Ctl[I].Kind = ckButton then Inc(Buttons);
  end;
  Check('╓ р╕вно один список', Lists = 1, IntToStr(Lists));
  Check('╓ кнопки', Buttons > 0, IntToStr(Buttons));

  { Заголовок назива╓ поточний крок. }
  TitleSeen := False;
  for I := 0 to View.Count - 1 do
    if (View.Ctl[I].Kind = ckLabel) and
       (Pos(InstallerStepTitle(isHardware), View.Ctl[I].Text) > 0) then
      TitleSeen := True;
  Check('заголовок назива╓ крок', TitleSeen);

  { ╤нший крок - ╕нший заголовок. }
  State.Current := isSummary;
  InstallerViewBuild(View, State);
  TitleSeen := False;
  for I := 0 to View.Count - 1 do
    if (View.Ctl[I].Kind = ckLabel) and
       (Pos(InstallerStepTitle(isSummary), View.Ctl[I].Text) > 0) then
      TitleSeen := True;
  Check('заголовок зм╕ню╓ться з кроком', TitleSeen);
end;
var
  WantSelftest: Boolean;
  I: Integer;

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
    WriteLn('usage: vy_install_view_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_install_view: самотест Koi8UPrefix');
  TestShort;
  TestCyrillic;
  TestPrefixAlways;
  TestNeverGrows;
  TestCommandCodes;
  TestBuild;
  WriteLn;
  WriteLn(Format('Перев╕рок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('╢ невдач╕');
    Halt(1);
  end;
  WriteLn('ус╕ перев╕рки пройдено');
  Halt(0);
end.
