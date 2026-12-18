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
  Check(#$CB#$CF#$D2#$CF#$D4#$CB#$C9#$CA' ASCII '#$C2#$C5#$DA' '#$DA#$CD#$A6#$CE'', Utf8Prefix('abc', 10) = 'abc',
    Utf8Prefix('abc', 10));
  Check(#$D2#$A6#$D7#$CE#$CF' '#$D0#$CF' '#$CD#$C5#$D6#$A6'', Utf8Prefix('abc', 3) = 'abc', Utf8Prefix('abc', 3));
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'', Utf8Prefix('', 5) = '');
  Check(#$CE#$D5#$CC#$D8' '#$C2#$C1#$CA#$D4#$A6#$D7'', Utf8Prefix('abc', 0) = '', Utf8Prefix('abc', 0));
end;

procedure TestCyrillic;
var
  S: string;
begin
  S := #$F7#$A6#$CB#$CE#$CF'';
  Check(#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1' '#$C3#$A6#$CC#$CB#$CF#$CD'', Utf8Prefix(S, 10) = S, Utf8Prefix(S, 10));
  { 5 байт╕в р╕же третю л╕теру навп╕л - мусить лишитись 4. }
  Check(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CE#$D1' '#$D0#$CF' '#$CD#$C5#$D6#$A6' '#$D3#$C9#$CD#$D7#$CF#$CC#$C1'', Utf8Prefix(S, 5) = #$F7#$A6'',
    Utf8Prefix(S, 5));
  Check(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$C5' '#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C5'', WellFormed(Utf8Prefix(S, 5)));
  Check(#$D4#$D2#$C9' '#$C2#$C1#$CA#$D4#$C9' - '#$CF#$C4#$CE#$C1' '#$CC#$A6#$D4#$C5#$D2#$C1'', Utf8Prefix(S, 3) = #$F7'', Utf8Prefix(S, 3));
end;

procedure TestWellFormedAlways;
var
  S: string;
  K: LongInt;
  Ok: Boolean;
begin
  S := #$F7#$A6#$CB#$CE#$CF' '#$F3#$D4#$A6#$CC' '#$BD#$C1#$CE#$CF#$CB'';
  Ok := True;
  for K := 0 to Length(S) do
    if not WellFormed(Utf8Prefix(S, K)) then
      Ok := False;
  Check(#$DA#$C1' '#$C2#$D5#$C4#$D8'-'#$D1#$CB#$CF#$A7' '#$CD#$C5#$D6#$A6' '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA'', Ok);
end;

procedure TestNeverGrows;
var
  S: string;
  K: LongInt;
  Ok: Boolean;
begin
  { Результат не може бути довшим за межу й за вх╕д. }
  S := #$F7#$A6#$CB#$CE#$CF'';
  Ok := True;
  for K := 0 to Length(S) + 5 do
    if Length(Utf8Prefix(S, K)) > K then
      Ok := False;
  Check(#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$CE#$C5' '#$C4#$CF#$D7#$DB#$C9#$CA' '#$DA#$C1' '#$CD#$C5#$D6#$D5'', Ok);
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
  Check(#$D5#$D3#$A6' '#$CB#$CF#$C4#$C9' '#$D7#$C9#$DD#$C5' '#$DA#$C1' '#$C2#$C1#$DA#$D5' '#$D7#$A6#$CB#$CE#$C1'', Ok);

  { Коди ун╕кальн╕: два р╕зн╕ пункти не можуть робити одне й те саме. }
  Ok := True;
  for I := 0 to 4 do
    for J := I + 1 to 4 do
      if Codes[I] = Codes[J] then
        Ok := False;
  Check(#$CB#$CF#$C4#$C9' '#$D2#$A6#$DA#$CE#$A6'', Ok);

  { Порядок оголошення збер╕га╓ться - ╕накше кнопки переплутаються
    м╕сцями без жодно╖ помилки комп╕ляц╕╖. }
  Ok := True;
  for I := 1 to 4 do
    if Codes[I] <> Codes[I - 1] + 1 then
      Ok := False;
  Check(#$CB#$CF#$C4#$C9' '#$CA#$C4#$D5#$D4#$D8' '#$D0#$A6#$C4#$D2#$D1#$C4' '#$D5' '#$D0#$CF#$D2#$D1#$C4#$CB#$D5' '#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CE#$D1'', Ok);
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
  Check(#$C4#$A6#$C1#$CC#$CF#$C7' '#$CD#$C1#$A4' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$C9'', View.Count > 0, IntToStr(View.Count));
  Check('CancelCmd - '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1'',
    View.CancelCmd = InstallerViewCommandCode(icCancel),
    IntToStr(View.CancelCmd));

  Lists := 0;
  Buttons := 0;
  for I := 0 to View.Count - 1 do
  begin
    if View.Ctl[I].Kind = ckList then Inc(Lists);
    if View.Ctl[I].Kind = ckButton then Inc(Buttons);
  end;
  Check(#$A4' '#$D2#$A6#$D7#$CE#$CF' '#$CF#$C4#$C9#$CE' '#$D3#$D0#$C9#$D3#$CF#$CB'', Lists = 1, IntToStr(Lists));
  Check(#$A4' '#$CB#$CE#$CF#$D0#$CB#$C9'', Buttons > 0, IntToStr(Buttons));

  { Заголовок назива╓ поточний крок. }
  TitleSeen := False;
  for I := 0 to View.Count - 1 do
    if (View.Ctl[I].Kind = ckLabel) and
       (Pos(InstallerStepTitle(isHardware), View.Ctl[I].Text) > 0) then
      TitleSeen := True;
  Check(#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$CE#$C1#$DA#$C9#$D7#$C1#$A4' '#$CB#$D2#$CF#$CB'', TitleSeen);

  { ╤нший крок - ╕нший заголовок. }
  State.Current := isSummary;
  InstallerViewBuild(View, State);
  TitleSeen := False;
  for I := 0 to View.Count - 1 do
    if (View.Ctl[I].Kind = ckLabel) and
       (Pos(InstallerStepTitle(isSummary), View.Ctl[I].Text) > 0) then
      TitleSeen := True;
  Check(#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$DA#$CD#$A6#$CE#$C0#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$CB#$D2#$CF#$CB#$CF#$CD'', TitleSeen);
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

  WriteLn('vy_install_view: '#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4' Utf8Prefix');
  TestShort;
  TestCyrillic;
  TestWellFormedAlways;
  TestNeverGrows;
  TestCommandCodes;
  TestBuild;
  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$CE#$C5#$D7#$C4#$C1#$DE': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$B4' '#$CE#$C5#$D7#$C4#$C1#$DE#$A6'');
    Halt(1);
  end;
  WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(0);
end.
