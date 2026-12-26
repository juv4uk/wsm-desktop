{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест текстів стану інсталятора: InstallerProfileStateText і
  InstallerCommandLabel.

  Ці рядки - те, що людина читає замість коду. Якщо стан профілю
  покажеться як "невідомий стан", ніхто не зрозуміє, чому кнопка "Далі"
  не діє. Тому перевіряємо, що КОЖЕН стан має власний текст, а не
  провалюється у гілку else.

  Запуск: vy_install_text_selftest --selftest }

program vy_install_text_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_install;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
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
    if (Seen[I] = '') or (Seen[I] = 'невідомий стан профілю') then
      Bad := True;
  end;
  Check('кожен стан профілю має власний текст', not Bad, '');

  { Жодні два стани не мають читатись однаково: інакше людина не
    відрізнить "немає доказів" від "докази невалідні". }
  Dup := False;
  for I := 0 to High(ProfileStates) do
    for J := I + 1 to High(ProfileStates) do
      if Seen[I] = Seen[J] then
        Dup := True;
  Check('тексти станів різняться', not Dup, '');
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
    if (Seen[I] = '') or (Seen[I] = 'Невідомий крок') then
      Bad := True;
  end;
  for I := 0 to High(Steps) do
    for J := I + 1 to High(Steps) do
      if Seen[I] = Seen[J] then
        Dup := True;
  Check('кожен крок має власний заголовок', not Bad, '');
  Check('заголовки кроків різняться', not Dup, '');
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
    if (Seen[I] = '') or (Seen[I] = 'Невідома команда') then
      Bad := True;
  end;
  for I := 0 to High(Commands) do
    for J := I + 1 to High(Commands) do
      if Seen[I] = Seen[J] then
        Dup := True;
  Check('кожна команда має власний підпис', not Bad, '');
  Check('підписи команд різняться', not Dup, '');
end;

var
  WantSelftest: Boolean;
  I: LongInt;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_install_text_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_install: самотест текстів стану');
  TestProfileStates;
  TestSteps;
  TestCommands;
  WriteLn;
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('Є невдачі');
    Halt(1);
  end;
  WriteLn('усі перевірки пройдено');
  Halt(0);
end.
