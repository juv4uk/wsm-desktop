{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Наскрізний тест глобального пошуку дій: українська клавіатура -> реєстр -> Core. }
program vy_action_search_window_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  cwstring, Classes, SysUtils, vy_region, vy_frame, vy_cells, vy_wm, vy_events,
  vy_cmd, vy_core, vy_scene, vy_app, vy_actions, vy_layout,
  vy_action_search_window, vy_out, bazar_sha256, vy_wm_menu, vy_wm_paint, vy_wm_windows, vy_wm_core;

var
  Wm: TWm;
  Frame: TFrame;
  Damage: TRegion;
  Reg: TCmdRegistry;
  Checks, Failures, ProgramId, SystemApp, GroupId: LongInt;
  Cap: ShortString;
  I: LongInt;
  ActionRuns: LongInt;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if Condition then
    WriteLn('PASS ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

procedure BlankDraw(var G: TCellGrid);
begin
  GridClear(G);
end;

procedure FindActionRun;
begin
  Inc(ActionRuns);
end;

procedure SendKey(Key, Mods: LongInt);
begin
  CoreHandle(Wm, Reg, MakeKey(Key, Mods), Damage);
end;

function MenuHasCaption(App, Menu: LongInt; const Caption: string;
  Command: LongInt): Boolean;
var
  I: LongInt;
begin
  MenuHasCaption := False;
  if (App < 0) or (App >= AppMax) or
     (Menu < 0) or (Menu >= MenuTitles) then
    Exit;
  for I := 0 to Wm.Apps[App].MenuCount[Menu] - 1 do
    if (Wm.Apps[App].MenuItems[Menu, I].Text = Caption) and
       (Wm.Apps[App].MenuItems[Menu, I].Cmd = Command) then
    begin
      MenuHasCaption := True;
      Exit;
    end;
end;

procedure TypeUk(const PhysicalKeys: string);
var
  I: LongInt;
begin
  for I := 1 to Length(PhysicalKeys) do
    SendKey(Ord(PhysicalKeys[I]), 0);
end;

{ Ставить запит у поле вікна так, як це робила б людина: текст і одна клавіша,
  щоб наступна подія перебудувала список. }
procedure SetQuery(const Query: string);
begin
  Wm.ActionSearchDlg.Ctl[ActionSearchFieldControl].Text := Query;
  Wm.ActionSearchDlg.Ctl[ActionSearchFieldControl].Caret := Length(Query);
  SendKey(kLeft, 0);
end;

function FileSha256(const Path: string): string;
var
  S: TFileStream;
begin
  FileSha256 := '';
  if not FileExists(Path) then
    Exit;
  S := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  FileSha256 := Sha256Stream(S);
  S.Free;
end;

function ReadGoldenSha256(const Path: string): string;
var
  F: TextFile;
  Line: string;
  SpaceAt: LongInt;
begin
  ReadGoldenSha256 := '';
  if not FileExists(Path) then
    Exit;
  Assign(F, Path);
  Reset(F);
  if not Eof(F) then
    ReadLn(F, Line);
  Close(F);
  SpaceAt := Pos(' ', Line);
  if SpaceAt > 0 then
    ReadGoldenSha256 := Copy(Line, 1, SpaceAt - 1)
  else
    ReadGoldenSha256 := Trim(Line);
end;

{ Знімає лише прямокутник справжнього вікна, а не все полотно стола. }
procedure CaptureSearchWindow;
var
  Path, GoldenPath, ErrorText, ActualHash, GoldenHash: string;
  WindowIndex, I, X, Y: LongInt;
  SearchFrame: TFrame;
begin
  WmPaintAll(Wm, Frame);
  WindowIndex := -1;
  for I := 0 to Wm.Count - 1 do
    if Wm.Win[I].Id = Wm.ActionSearchId then
    begin
      WindowIndex := I;
      Break;
    end;
  Check('вікно пошуку присутнє для знімка', WindowIndex >= 0);
  if WindowIndex < 0 then
    Exit;

  FrameInit(SearchFrame, Wm.Win[WindowIndex].W, Wm.Win[WindowIndex].H);
  for Y := 0 to SearchFrame.Height - 1 do
    for X := 0 to SearchFrame.Width - 1 do
      FrameSetPhys(SearchFrame, X, Y,
        FrameGetPhys(Frame, Wm.Win[WindowIndex].X + X,
          Wm.Win[WindowIndex].Y + Y));

  if DirectoryExists('ui/build') then
  begin
    Path := 'ui/build/action-search-window.pbm';
    GoldenPath := 'ui/expected/action-search-window.pbm.sha256';
  end
  else if DirectoryExists('build') and DirectoryExists('expected') then
  begin
    Path := 'build/action-search-window.pbm';
    GoldenPath := 'expected/action-search-window.pbm.sha256';
  end
  else
  begin
    WriteLn(StdErr, 'ЗАПУСК НЕ З КОРЕНЯ СХОВИЩА І НЕ З ui: немає ui', PathDelim,
      'build і немає build+expected.');
    WriteLn(StdErr, 'Запусти з кореня сховища або з теки ui.');
    Halt(2);
  end;

  ErrorText := '';
  if FileExists(Path) and not DeleteFile(Path) then
    ErrorText := 'не вдалося прибрати попередній тимчасовий кадр'
  else
    ErrorText := WritePbm(SearchFrame, Path);
  Check('кадр вікна пошуку записано', ErrorText = '');
  if ErrorText <> '' then
  begin
    WriteLn(ErrorText);
    Exit;
  end;

  ActualHash := FileSha256(Path);
  GoldenHash := ReadGoldenSha256(GoldenPath);
  Check('кадр вікна пошуку збігається з еталоном', 
    (GoldenHash <> '') and (ActualHash = GoldenHash));
end;

function ListRow(Row: LongInt): string;
begin
  ListRow := Wm.ActionSearchDlg.Ctl[ActionSearchListControl].Items[Row];
end;

begin
  DefaultSystemCodePage := 65001;
  SetMultiByteConversionCodePage(65001);
  { Тест пише кадр вікна пошуку в ui/build (з кореня сховища) або в build
    разом із expected (з теки ui). З іншої теки він падав аж у кінці, після
    двадцяти перевірок, і виглядав як звичайна вада, тож питаємося зразу. }
  if not DirectoryExists('ui' + PathDelim + 'build') and
     not (DirectoryExists('build') and DirectoryExists('expected')) then
  begin
    WriteLn(StdErr, 'ЗАПУСК НЕ З КОРЕНЯ СХОВИЩА І НЕ З ui: немає ui', PathDelim,
      'build і немає build+expected.');
    WriteLn(StdErr, 'Запусти з кореня сховища (ui/build/action-search-window-selftest --selftest)');
    WriteLn(StdErr, 'або з теки ui (build/action-search-window-selftest --selftest).');
    Halt(2);
  end;
  Checks := 0;
  Failures := 0;
  ActionRuns := 0;
  Damage := nil;
  LayoutCur := LayoutUk;
  RegInit(Reg);
  RegisterStandard(Reg);
  BuildStartDesktop(Wm, Frame);

  Check('стіл має пункт "Знайти дію..." у глобальному меню',
    MenuHasCaption(0, 2, 'Знайти дію...', cmActionSearch));

  { Клавішу розв'язує реєстр команд, а не CoreHandle: команда стандартна. }
  Check('Ctrl+Shift+P зареєстровано як стандартну команду',
    RegFind(Reg, Ord('p'), modCtrl or modShift) >= 0);
  Check('реєстр веде Ctrl+Shift+P саме до пошуку дій',
    (RegFind(Reg, Ord('p'), modCtrl or modShift) >= 0) and
    (Reg.Cmd[RegFind(Reg, Ord('p'), modCtrl or modShift)].Action = cmActionSearch));

  ProgramId := AppDefine('Проба', 2, 2, @BlankDraw);
  Check('тестову програму створено', ProgramId >= AppFirstUser);
  Check('дію з дозволеним Ctrl+F зареєстровано',
    AppAction(ProgramId, 'sample.find', 'Дія', 'Знайти', 'ctrl+f', @FindActionRun));

  { Ctrl+Shift+P відкриває системне вікно; пошук набирається українською
    через фізичні клавіші p-y-f-q-n-b, що дають "Знайти" у ЙЦУКЕН. }
  SendKey(Ord('p'), modCtrl or modShift);
  Check('Ctrl+Shift+P відкриває пошук', Wm.ActionSearchId <> 0);
  Check('порожній запит показує підказку, а не порожній список',
    (Wm.ActionSearch.Count = 0) and (Pos('Введіть', ListRow(0)) = 1));
  SendKey(Ord('p'), modShift); { З }
  TypeUk('yfqnb');
  Check('українська розкладка дала точний запит',
    ActionSearchQueryOf(Wm.ActionSearchDlg) = 'Знайти');
  Check('глобальний пошук знаходить дію за українським підписом',
    (Wm.ActionSearch.Count = 1) and (Pos('Проба: Знайти', ListRow(0)) = 1));
  Check('результат показує затверджене сполучення Ctrl+F',
    Pos('Ctrl+F', ListRow(0)) > 0);
  CaptureSearchWindow;

  SendKey(kEnter, 0);
  Check('Enter закриває пошук', Wm.ActionSearchId = 0);
  Check('пошук відкриває AppDefine-вікно перед виконанням',
    WmFindApp(Wm, ProgramId) >= 0);
  Check('Enter виконує дію через AppDispatch', ActionRuns = 1);

  { Перевіряємо системний AppAdopt: результат активує вікно-власник і
    передає системну команду тому самому Core.RunAction. }
  SystemApp := AppAdopt('Панель налаштувань', 2, 0);
  Check('системну програму AppAdopt зареєстровано',
    SystemApp = 2);
  Check('системну дію оголошено',
    AppCommand(SystemApp, 'test.settings', 'Система',
      'Відкрити налаштування', '', cmSettings));
  AppBuildMenu(Wm, SystemApp);

  SendKey(Ord('p'), modCtrl or modShift);
  Check('повторне відкриття пошуку працює', Wm.ActionSearchId <> 0);
  SetQuery('test.settings');
  Check('закрита AppAdopt-програма дає видимий disabled результат',
    (Wm.ActionSearch.Count = 1) and not Wm.ActionSearch.Entries[0].Enabled and
    (Pos('відкрийте програму', ListRow(0)) > 0));
  SendKey(kEnter, 0);
  Check('Enter не виконує дію без вікна-власника',
    (Wm.ActionSearchId <> 0) and (Wm.SetId = 0));
  SendKey(kEsc, 0);
  Check('пошук можна скасувати після disabled результату',
    Wm.ActionSearchId = 0);

  Check('вікно-власник системної дії відкривається',
    WmAdd(Wm, 24, 30, 120, 80, 0, 'Панель налаштувань', SystemApp));
  WmMenuReload(Wm);
  SendKey(Ord('p'), modCtrl or modShift);
  SetQuery('test.settings');
  Check('відкрита AppAdopt-програма робить дію доступною',
    (Wm.ActionSearch.Count = 1) and Wm.ActionSearch.Entries[0].Enabled);
  SendKey(kEnter, 0);
  Check('системна дія йде через Core.RunAction',
    (Wm.ActionSearchId = 0) and (Wm.SetId <> 0));

  { Обрізка: збігів більше, ніж рядків вікна, тож останній рядок списку
    позначає обрізку, а не мовчки губить решту. }
  GroupId := AppDefine('Гурт', 2, 2, @BlankDraw);
  for I := 1 to ActionSearchRows + 1 do
  begin
    { Підпис збираємо в ShortString: лише так кирилиця лишається байтами
      KOI8-U. У string склеювання з IntToStr перекодовує її в UTF-8, і пошук за
      українським запитом не знаходить власних дій. }
    Cap := 'Зразок ' + IntToStr(I);
    AppAction(GroupId, 'group.item' + IntToStr(I), 'Дія', Cap, '', @FindActionRun);
  end;
  SendKey(Ord('p'), modCtrl or modShift);
  SetQuery('Зразок');
  Check('список обрізано до рядків вікна',
    Wm.ActionSearch.Count = ActionSearchRows);
  Check('обрізка позначена, а не прихована',
    Wm.ActionSearch.Truncated and
    (Wm.ActionSearch.Matched = ActionSearchRows + 1) and
    (Pos('...', ListRow(ActionSearchRows)) = 1));
  SendKey(kEsc, 0);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
    Halt(1);
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
