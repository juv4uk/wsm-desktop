{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест Utf8Prefix ╕з vy_install_view: обр╕зання тексту д╕алогу без
  розр╕зання UTF-8 символа.

  Нав╕що окремо в╕д vy_text: тут ╕нша реал╕зац╕я, ╕ саме вона году╓
  написи ╕нсталятора. Половинка кирилично╖ л╕тери в напис╕ - це вже
  видно оком, а не абстракц╕я.

  Запуск: vy_install_view_selftest --selftest }

program vy_install_view_selftest;

{$mode objfpc}{$H+}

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

{ Чи ╓ рядок коректним UTF-8: жодного об╕рваного символа. }
function WellFormed(const S: string): Boolean;
var
  I, N: LongInt;
  B: Byte;
begin
  Result := True;
  I := 1;
  while I <= Length(S) do
  begin
    B := Ord(S[I]);
    if B < $80 then
      N := 0
    else if (B and $E0) = $C0 then
      N := 1
    else if (B and $F0) = $E0 then
      N := 2
    else if (B and $F8) = $F0 then
      N := 3
    else
      Exit(False);
    if I + N > Length(S) then
      Exit(False);
    Inc(I, N + 1);
  end;
end;

procedure TestShort;
begin
  Check('короткий ASCII без зм╕н', Utf8Prefix('abc', 10) = 'abc',
    Utf8Prefix('abc', 10));
  Check('р╕вно по меж╕', Utf8Prefix('abc', 3) = 'abc', Utf8Prefix('abc', 3));
  Check('порожн╕й рядок', Utf8Prefix('', 5) = '');
  Check('нуль байт╕в', Utf8Prefix('abc', 0) = '', Utf8Prefix('abc', 0));
end;

procedure TestCyrillic;
var
  S: string;
begin
  S := 'В╕кно';
  Check('кирилиця ц╕лком', Utf8Prefix(S, 10) = S, Utf8Prefix(S, 10));
  { 5 байт╕в р╕же третю л╕теру навп╕л - мусить лишитись 4. }
  Check('обр╕зання по меж╕ символа', Utf8Prefix(S, 5) = 'В╕',
    Utf8Prefix(S, 5));
  Check('обр╕зане коректне', WellFormed(Utf8Prefix(S, 5)));
  Check('три байти - одна л╕тера', Utf8Prefix(S, 3) = 'В', Utf8Prefix(S, 3));
end;

procedure TestWellFormedAlways;
var
  S: string;
  K: LongInt;
  Ok: Boolean;
begin
  S := 'В╕кно Ст╕л ╫анок';
  Ok := True;
  for K := 0 to Length(S) do
    if not WellFormed(Utf8Prefix(S, K)) then
      Ok := False;
  Check('за будь-яко╖ меж╕ результат коректний', Ok);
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
    if Length(Utf8Prefix(S, K)) > K then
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
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_install_view_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_install_view: самотест Utf8Prefix');
  TestShort;
  TestCyrillic;
  TestWellFormedAlways;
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
