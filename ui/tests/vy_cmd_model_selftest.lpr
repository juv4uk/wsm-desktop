{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест однієї таблиці стандартних команд (#1699).

  Перевіряє, що стандартна команда оголошена один раз - у vy_cmd - і що з
  того самого запису живуть три входи: пункт стрічки вікна, клавіша реєстру
  й дія моделі (Кроня, пошук дій, вуса).

  Готово, коли: пункт, доданий один раз, видно в стрічці, він спрацьовує
  клавішею і є в моделі дій; наявні еталони без змін. }
program vy_cmd_model_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_events, vy_actions, vy_actions_menu, vy_cmd, vy_actions_desk;

var
  Checks, Failures: LongInt;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if Condition then
    WriteLn('PASS: ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL: ', Name);
  end;
end;

function ReadSource(const Name: string; out Text2: string): Boolean;
var
  F: Text;
  Line: string;
begin
  Text2 := '';
  Result := False;
  if not FileExists(Name) then
    Exit;
  Result := True;
  Assign(F, Name);
  Reset(F);
  try
    while not Eof(F) do
    begin
      ReadLn(F, Line);
      Text2 := Text2 + Line + #10;
    end;
  finally
    Close(F);
  end;
end;

var
  I, J, K, CmdIndex, ActionIndex, MenuIndex: LongInt;
  Cmd: TStandardCommand;
  Registry: TActionRegistry;
  Cmds: TCmdRegistry;
  Menu: TMenuModel;
  Spec: TActionSpec;
  Error: TActionError;
  Key, Mods: LongInt;
  RibbonCaptions: array[0..7] of string;
  RibbonHints: array[0..7] of string;
  RibbonIds: array[0..7] of string;
  RibbonCount: LongInt;
  Duplicates: Boolean;
  Src: string;
  Ok: Boolean;

begin
  Checks := 0;
  Failures := 0;

  { 1. Таблиця: рівно стільки записів, скільки стандартних дій, і кожен
    запис має ту саму дію, що його індекс. }
  Check('таблиця покриває весь стандартний набір', StandardCount = cmCount);
  Ok := True;
  Duplicates := False;
  for I := 0 to StandardCount - 1 do
  begin
    Cmd := StandardAt(I);
    if (Cmd.Id = '') or (Cmd.Caption = '') or (Cmd.Action <> I) then
      Ok := False;
    for J := 0 to I - 1 do
      if StandardAt(J).Id = Cmd.Id then
        Duplicates := True;
  end;
  Check('кожен запис має назву, підпис і власну дію', Ok);
  Check('назви стандартних команд не повторюються', not Duplicates);
  Check('поза таблицею немає стандартних назв',
    (StandardIndex('close') = cmClose) and (StandardIndex('action-search') = cmActionSearch) and
    (StandardIndex('no-such-command') = -1));

  { 2. Стрічка: склад і порядок пунктів беруться з таблиці. }
  Check('у меню "Файл" один стандартний пункт', StandardRibbonCount(StdRibbonFile) = 1);
  Check('у меню "Вікно" п''ять стандартних пунктів', StandardRibbonCount(StdRibbonWindow) = 5);
  RibbonCount := 0;
  MenuIndex := StandardRibbonItem(StdRibbonFile, 0);
  Check('перший пункт "Файл" - закрити вікно',
    (MenuIndex = cmClose) and (StandardCaption(MenuIndex) = 'Закрити вікно') and
    (StandardHintText(MenuIndex) = 'Alt+F4'));
  Check('пункт "Файл" відкриває власну групу', StandardAt(MenuIndex).SeparatorBefore);

  RibbonIds[0] := 'zoom';
  RibbonIds[1] := 'next-window';
  RibbonIds[2] := 'attention';
  RibbonIds[3] := 'home-view';
  RibbonIds[4] := 'action-search';
  RibbonCaptions[0] := 'Розгорнути';
  RibbonCaptions[1] := 'Наступне вікно';
  RibbonCaptions[2] := 'Увага...';
  RibbonCaptions[3] := 'Стіл на місце';
  RibbonCaptions[4] := 'Знайти дію...';
  RibbonHints[0] := 'Super+Up';
  RibbonHints[1] := 'Alt+Tab';
  RibbonHints[2] := 'Ctrl+Alt+Del';
  RibbonHints[3] := '';
  RibbonHints[4] := 'Ctrl+Shift+P';
  Ok := True;
  for I := 0 to 4 do
  begin
    K := StandardRibbonItem(StdRibbonWindow, I);
    if (K < 0) or (StandardId(K) <> RibbonIds[I]) or
       (StandardCaption(K) <> RibbonCaptions[I]) or
       (StandardHintText(K) <> RibbonHints[I]) then
      Ok := False;
  end;
  Check('порядок, підписи й підказки меню "Вікно" - з таблиці', Ok);
  Check('розділювач стоїть лише перед "Увага..."',
    (not StandardAt(StandardRibbonItem(StdRibbonWindow, 0)).SeparatorBefore) and
    (not StandardAt(StandardRibbonItem(StdRibbonWindow, 1)).SeparatorBefore) and
    (StandardAt(StandardRibbonItem(StdRibbonWindow, 2)).SeparatorBefore) and
    (not StandardAt(StandardRibbonItem(StdRibbonWindow, 3)).SeparatorBefore));
  Check('пунктів поза стрічкою таблиця не вигадує',
    StandardRibbonItem(StdRibbonWindow, 5) = -1);

  { 3. Клавіші: реєстр читає ту саму таблицю. }
  RegInit(Cmds);
  RegisterStandard(Cmds);
  Check('у реєстрі рівно ті команди, що мають клавішу', Cmds.Count = 9);
  Check('Alt+F4 знаходить закрити вікно',
    RegFind(Cmds, kF1 + 3, modAlt) >= 0);
  if RegFind(Cmds, kF1 + 3, modAlt) >= 0 then
    Check('Alt+F4 веде саме до cmClose', Cmds.Cmd[RegFind(Cmds, kF1 + 3, modAlt)].Action = cmClose);
  Check('Ctrl+Shift+P веде до пошуку дій',
    (RegFind(Cmds, Ord('p'), modCtrl or modShift) >= 0) and
    (Cmds.Cmd[RegFind(Cmds, Ord('p'), modCtrl or modShift)].Action = cmActionSearch));
  Check('команда без клавіші не реєструється',
    RegisterCommand(Cmds, 'quit', 'alt+q') <> '');

  { 4. Модель дій: та сама таблиця, без другої копії підписів. }
  ActionRegistryInit(Registry);
  Check('усі стандартні команди входять у модель', RegisterStandardActions(Registry, Error));
  Check('у моделі стільки ж дій стола', Registry.Count = StandardCount);
  Ok := True;
  for I := 0 to StandardCount - 1 do
  begin
    Cmd := StandardAt(I);
    ActionIndex := ActionRegistryFindId(Registry, DeskActionPrefix + Cmd.Id);
    if ActionIndex < 0 then
      Ok := False
    else
    begin
      Spec := Registry.Items[ActionIndex];
      if (Spec.Caption <> Cmd.Caption) or (Spec.Group <> 'system') or
         (not (acDesk in Spec.Contexts)) or
         (Spec.Shortcut.Present <> (Cmd.Spec <> '')) then
        Ok := False;
      if (Cmd.RibbonMenu <> '') and (not (acWindow in Spec.Contexts)) then
        Ok := False;
    end;
  end;
  Check('підпис, група й контекст дії моделі - з таблиці', Ok);

  { 5. Один пункт - три входи: клавіша з підказки стрічки знаходить ту саму
    дію моделі, а модель дає той самий набір пунктів для вікна. }
  Ok := True;
  for I := 0 to 4 do
  begin
    K := StandardRibbonItem(StdRibbonWindow, I);
    if StandardHintText(K) = '' then
      Continue;
    if not ParseBinding(StandardHintText(K), Key, Mods) then
      Ok := False
    else
    begin
      ActionIndex := StandardActionFind(Registry, Key, Mods);
      if (ActionIndex < 0) or
         (Registry.Items[ActionIndex].Identifier <> DeskActionPrefix + StandardId(K)) then
        Ok := False;
    end;
  end;
  Check('клавіша з підказки стрічки веде до тієї самої дії моделі', Ok);

  Menu := BuildMenu(Registry, acWindow);
  Check('модель дає шість пунктів для вікна', Menu.Count = 6);
  Ok := Menu.Count = 6;
  if Ok then
  begin
    K := 0;
    for I := 0 to Menu.Count - 1 do
      if (Menu.Entries[I].Caption = 'Закрити вікно') or
         (Menu.Entries[I].Caption = 'Розгорнути') or
         (Menu.Entries[I].Caption = 'Наступне вікно') or
         (Menu.Entries[I].Caption = 'Увага...') or
         (Menu.Entries[I].Caption = 'Стіл на місце') or
         (Menu.Entries[I].Caption = 'Знайти дію...') then
        Inc(K);
    Ok := K = 6;
  end;
  Check('пункти вікна в моделі - ті самі шість підписів', Ok);

  { 6. Другої копії підказок у стрічці немає: підказки живуть у таблиці. }
  Ok := ReadSource('src/vy_app.pas', Src);
  if not Ok then
    Ok := ReadSource('ui/src/vy_app.pas', Src);
  if not Ok then
    Ok := ReadSource('../ui/src/vy_app.pas', Src);
  Check('джерело стрічки доступне для перевірки', Ok);
  if Ok then
  begin
    Check('у стрічці немає власної копії підказки Super+Up', Pos('Super+Up', Src) = 0);
    Check('у стрічці немає власної копії підказки Alt+F4', Pos('Alt+F4', Src) = 0);
    Check('у стрічці немає власної копії підказки Ctrl+Alt+Del', Pos('Ctrl+Alt+Del', Src) = 0);
    Check('у стрічці немає власної копії підказки Ctrl+Shift+P', Pos('Ctrl+Shift+P', Src) = 0);
  end;

  WriteLn;
  if Failures = 0 then
  begin
    WriteLn('vy_cmd_model selftest: ', Checks, ' перевірок, 0 помилок');
    WriteLn('CMD-MODEL-SELFTEST-PASS');
    Halt(0);
  end;
  WriteLn('vy_cmd_model selftest: ', Checks, ' перевірок, ', Failures, ' помилок');
  Halt(1);
end.
