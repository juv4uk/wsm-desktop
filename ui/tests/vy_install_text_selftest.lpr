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

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
    if (Seen[I] = '') or (Seen[I] = 'нев╕домий стан проф╕лю') then
      Bad := True;
  end;
  Check('кожен стан проф╕лю ма╓ власний текст', not Bad);

  { Жодн╕ два стани не мають читатись однаково: ╕накше людина не
    в╕др╕знить "нема╓ доказ╕в" в╕д "докази невал╕дн╕". }
  Dup := False;
  for I := 0 to High(ProfileStates) do
    for J := I + 1 to High(ProfileStates) do
      if Seen[I] = Seen[J] then
        Dup := True;
  Check('тексти стан╕в р╕зняться', not Dup);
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
    if (Seen[I] = '') or (Seen[I] = 'Нев╕домий крок') then
      Bad := True;
  end;
  for I := 0 to High(Steps) do
    for J := I + 1 to High(Steps) do
      if Seen[I] = Seen[J] then
        Dup := True;
  Check('кожен крок ма╓ власний заголовок', not Bad);
  Check('заголовки крок╕в р╕зняться', not Dup);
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
    if (Seen[I] = '') or (Seen[I] = 'Нев╕дома команда') then
      Bad := True;
  end;
  for I := 0 to High(Commands) do
    for J := I + 1 to High(Commands) do
      if Seen[I] = Seen[J] then
        Dup := True;
  Check('кожна команда ма╓ власний п╕дпис', not Bad);
  Check('п╕дписи команд р╕зняться', not Dup);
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
    WriteLn('usage: vy_install_text_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_install: самотест текст╕в стану');
  TestProfileStates;
  TestSteps;
  TestCommands;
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
