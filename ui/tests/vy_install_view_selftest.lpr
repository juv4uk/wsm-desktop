{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест Utf8Prefix із vy_install_view: обрізання тексту діалогу.

  Внутрішній текст - KOI8-U: один байт це одна літера, тому обрізання
  по байту не може лишити половинку літери. Перевіряємо саме це: межа
  байта збігається з межею літери, а обрізок лишається префіксом.

  Запуск: vy_install_view_selftest --selftest }

program vy_install_view_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_install, vy_install_view, vy_ctrl;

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

procedure TestShort;
begin
  Check('короткий ASCII без змін', Utf8Prefix('abc', 10) = 'abc',
    Utf8Prefix('abc', 10));
  Check('рівно по межі', Utf8Prefix('abc', 3) = 'abc', Utf8Prefix('abc', 3));
  Check('порожній рядок', Utf8Prefix('', 5) = '', '');
  Check('нуль байтів', Utf8Prefix('abc', 0) = '', Utf8Prefix('abc', 0));
end;

procedure TestCyrillic;
var
  S: string;
begin
  S := 'Вікно';
  Check('кирилиця цілком', Utf8Prefix(S, 10) = S, Utf8Prefix(S, 10));
  { У UTF-8 «Вікно» - це 10 байтів, по два на літеру. Межа 5 байтів
    припадає на середину «к», тому обрізок відступає до 4 байтів: «Ві». }
  Check('п''ять байтів - дві літери', Utf8Prefix(S, 5) = 'Ві',
    Utf8Prefix(S, 5));
  Check('обрізок це префікс', Utf8Prefix(S, 3) = 'В',
    Utf8Prefix(S, 3));
  Check('три байти - одна літера', Length(Utf8Prefix(S, 3)) = 2,
    IntToStr(Length(Utf8Prefix(S, 3))));
  { Ніде в обрізку немає байта-продовження без свого провідного. }
  Check('жодної половини літери', Utf8Prefix(S, 7) = 'Вік',
    Utf8Prefix(S, 7));
end;

procedure TestPrefixAlways;
var
  S: string;
  K: LongInt;
  Ok: Boolean;
begin
  S := 'Вікно Стіл Ґанок';
  Ok := True;
  for K := 0 to Length(S) do
    if Copy(S, 1, Length(Utf8Prefix(S, K))) <> Utf8Prefix(S, K) then
      Ok := False;
  Check('за будь-якої межі результат це префікс', Ok, '');
end;

procedure TestNeverGrows;
var
  S: string;
  K: LongInt;
  Ok: Boolean;
begin
  { Результат не може бути довшим за межу й за вхід. }
  S := 'Вікно';
  Ok := True;
  for K := 0 to Length(S) + 5 do
    if Length(Utf8Prefix(S, K)) > K then
      Ok := False;
  Check('результат не довший за межу', Ok, '');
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

  { Усі коди лежать у власному діапазоні вікна інсталятора, вище за
    команди застосунку - інакше клік по кнопці інсталятора виконав би
    чужу команду. }
  Ok := True;
  for I := 0 to 4 do
    if Codes[I] < InstallerViewCommandBase then
      Ok := False;
  Check('усі коди вище за базу вікна', Ok, '');

  { Коди унікальні: два різні пункти не можуть робити одне й те саме. }
  Ok := True;
  for I := 0 to 4 do
    for J := I + 1 to 4 do
      if Codes[I] = Codes[J] then
        Ok := False;
  Check('коди різні', Ok, '');

  { Порядок оголошення зберігається - інакше кнопки переплутаються
    місцями без жодної помилки компіляції. }
  Ok := True;
  for I := 1 to 4 do
    if Codes[I] <> Codes[I - 1] + 1 then
      Ok := False;
  Check('коди йдуть підряд у порядку оголошення', Ok, '');
end;

procedure TestBuild;
var
  View: TDialog;
  State: TInstallerState;
  I, Lists, Buttons: LongInt;
  TitleSeen: Boolean;
begin
  { Кожен крок мусить давати придатний діалог: список є, кнопки є,
    CancelCmd вказує на команду скасування. }
  FillChar(State, SizeOf(State), 0);
  State.Current := isHardware;
  InstallerViewBuild(View, State);
  Check('діалог має елементи', View.Count > 0, IntToStr(View.Count));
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
  Check('є рівно один список', Lists = 1, IntToStr(Lists));
  Check('є кнопки', Buttons > 0, IntToStr(Buttons));

  { Заголовок називає поточний крок. }
  TitleSeen := False;
  for I := 0 to View.Count - 1 do
    if (View.Ctl[I].Kind = ckLabel) and
       (Pos(InstallerStepTitle(isHardware), View.Ctl[I].Text) > 0) then
      TitleSeen := True;
  Check('заголовок називає крок', TitleSeen, '');

  { Інший крок - інший заголовок. }
  State.Current := isSummary;
  InstallerViewBuild(View, State);
  TitleSeen := False;
  for I := 0 to View.Count - 1 do
    if (View.Ctl[I].Kind = ckLabel) and
       (Pos(InstallerStepTitle(isSummary), View.Ctl[I].Text) > 0) then
      TitleSeen := True;
  Check('заголовок змінюється з кроком', TitleSeen, '');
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
    WriteLn('usage: vy_install_view_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_install_view: самотест Utf8Prefix');
  TestShort;
  TestCyrillic;
  TestPrefixAlways;
  TestNeverGrows;
  TestCommandCodes;
  TestBuild;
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
