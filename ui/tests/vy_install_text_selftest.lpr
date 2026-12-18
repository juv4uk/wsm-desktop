{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 VOLNOSTI authors }
{ Самотест текст╕в стану ╕нсталятора: InstallerProfileStateText ╕
  InstallerCommandLabel.

  Ц╕ рядки - те, що людина чита╓ зам╕сть коду. Якщо стан проф╕лю
  покажеться як "нев╕домий стан", н╕хто не зрозум╕╓, чому кнопка "Дал╕"
  не д╕╓. Тому перев╕ря╓мо, що КОЖЕН стан ма╓ власний текст, а не
  провалю╓ться у г╕лку else.

  Запуск: vy_install_text_selftest --selftest }

program vy_install_text_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_install;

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

const
  ProfileStates: array[0..5] of TInstallerProfileState = (
    ipsNoProfile, ipsEvidenceMissing, ipsEvidenceInvalid,
    ipsUnmatched, ipsAmbiguous, ipsValidated);

  Steps: array[0..5] of TInstallerStep = (
    isHardware, isProfile, isTarget, isPartition, isConsent, isSummary);

  Commands: array[0..4] of TInstallerCommand = (
    icBack, icNext, icCancel, icPreview, icJournal);

procedure TestProfileStates;
var
  I, J: LongInt;
  Seen: array[0..5] of string;
  Dup: Boolean;
  Bad: Boolean;
begin
  Bad := False;
  for I := 0 to High(ProfileStates) do
  begin
    Seen[I] := InstallerProfileStateText(ProfileStates[I]);
    if (Seen[I] = '') or (Seen[I] = #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D3#$D4#$C1#$CE' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'') then
      Bad := True;
  end;
  Check(#$CB#$CF#$D6#$C5#$CE' '#$D3#$D4#$C1#$CE' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$CD#$C1#$A4' '#$D7#$CC#$C1#$D3#$CE#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4'', not Bad);

  { Жодн╕ два стани не мають читатись однаково: ╕накше людина не
    в╕др╕знить "нема╓ доказ╕в" в╕д "докази невал╕дн╕". }
  Dup := False;
  for I := 0 to High(ProfileStates) do
    for J := I + 1 to High(ProfileStates) do
      if Seen[I] = Seen[J] then
        Dup := True;
  Check(#$D4#$C5#$CB#$D3#$D4#$C9' '#$D3#$D4#$C1#$CE#$A6#$D7' '#$D2#$A6#$DA#$CE#$D1#$D4#$D8#$D3#$D1'', not Dup);
end;

procedure TestSteps;
var
  I, J: LongInt;
  Seen: array[0..5] of string;
  Dup, Bad: Boolean;
begin
  Bad := False;
  Dup := False;
  for I := 0 to High(Steps) do
  begin
    Seen[I] := InstallerStepTitle(Steps[I]);
    if (Seen[I] = '') or (Seen[I] = #$EE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$CB#$D2#$CF#$CB'') then
      Bad := True;
  end;
  for I := 0 to High(Steps) do
    for J := I + 1 to High(Steps) do
      if Seen[I] = Seen[J] then
        Dup := True;
  Check(#$CB#$CF#$D6#$C5#$CE' '#$CB#$D2#$CF#$CB' '#$CD#$C1#$A4' '#$D7#$CC#$C1#$D3#$CE#$C9#$CA' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB'', not Bad);
  Check(#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$C9' '#$CB#$D2#$CF#$CB#$A6#$D7' '#$D2#$A6#$DA#$CE#$D1#$D4#$D8#$D3#$D1'', not Dup);
end;

procedure TestCommands;
var
  I, J: LongInt;
  Seen: array[0..4] of string;
  Dup, Bad: Boolean;
begin
  Bad := False;
  Dup := False;
  for I := 0 to High(Commands) do
  begin
    Seen[I] := InstallerCommandLabel(Commands[I]);
    if (Seen[I] = '') or (Seen[I] = #$EE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1'') then
      Bad := True;
  end;
  for I := 0 to High(Commands) do
    for J := I + 1 to High(Commands) do
      if Seen[I] = Seen[J] then
        Dup := True;
  Check(#$CB#$CF#$D6#$CE#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$CD#$C1#$A4' '#$D7#$CC#$C1#$D3#$CE#$C9#$CA' '#$D0#$A6#$C4#$D0#$C9#$D3'', not Bad);
  Check(#$D0#$A6#$C4#$D0#$C9#$D3#$C9' '#$CB#$CF#$CD#$C1#$CE#$C4' '#$D2#$A6#$DA#$CE#$D1#$D4#$D8#$D3#$D1'', not Dup);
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
    WriteLn('usage: vy_install_text_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_install: '#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4' '#$D4#$C5#$CB#$D3#$D4#$A6#$D7' '#$D3#$D4#$C1#$CE#$D5'');
  TestProfileStates;
  TestSteps;
  TestCommands;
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
