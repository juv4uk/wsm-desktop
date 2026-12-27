{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест карток пакетів на столі: каталог, 32x32 значок, вибір і вікно. }

program vy_desk_packages_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, SysUtils, vy_fm, vy_fm_fs, vy_card, vy_frame, vy_region, vy_icons,
  vy_cmd, vy_events, vy_core, vy_ctrl, vy_desk_packages, vy_wm_desk, vy_wm_paint, vy_wm_windows, vy_wm_core;

type
  TTestNode = record
    Path: string;
    Directory: Boolean;
    Data: RawByteString;
  end;

  { Підставна файлова система для перевірок: запис-стан і таблиця процедур.
    Колишній підклас TTestFs тепер запис, а кожна операція - явна процедура. }
  TTestFs = record
    Nodes: array of TTestNode;
    Fs: TFs;                   { таблиця процедур: Ctx вказує на цей запис }
  end;
  PTestFs = ^TTestFs;

var
  Checks, Failures: LongInt;

procedure Check(const Name: UTF8String; Ok: Boolean); overload;
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    Inc(Failures);
  end;
end;

procedure Check(const Prefix, Suffix: UTF8String; Ok: Boolean); overload;
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Prefix, Suffix)
  else
  begin
    WriteLn('  FAIL  ', Prefix, Suffix);
    Inc(Failures);
  end;
end;

function ShortUtf8Equals(const Actual: ShortString;
  const Expected: UTF8String): Boolean;
var
  I: LongInt;
begin
  ShortUtf8Equals := Length(Actual) = Length(Expected);
  if not ShortUtf8Equals then
    Exit;
  for I := 1 to Length(Actual) do
    if Ord(Actual[I]) <> Ord(Expected[I]) then
    begin
      ShortUtf8Equals := False;
      Exit;
    end;
end;

function TestFsFind(const T: TTestFs; const P: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to High(T.Nodes) do
    if T.Nodes[I].Path = P then
    begin
      TestFsFind := I;
      Exit;
    end;
  TestFsFind := -1;
end;

procedure TestFsAddDir(var T: TTestFs; const P: string);
var
  N: LongInt;
begin
  if TestFsFind(T, P) >= 0 then
    Exit;
  N := Length(T.Nodes);
  SetLength(T.Nodes, N + 1);
  T.Nodes[N].Path := P;
  T.Nodes[N].Directory := True;
  T.Nodes[N].Data := '';
end;

procedure TestFsAddFile(var T: TTestFs; const P: string;
  const Data: RawByteString);
var
  N: LongInt;
begin
  N := TestFsFind(T, P);
  if N < 0 then
  begin
    N := Length(T.Nodes);
    SetLength(T.Nodes, N + 1);
  end;
  T.Nodes[N].Path := P;
  T.Nodes[N].Directory := False;
  T.Nodes[N].Data := Data;
end;

function TestFsReadHead(const T: TTestFs; const P: string; Max: LongInt;
  var Text: string): string;
var
  N: LongInt;
begin
  Text := '';
  N := TestFsFind(T, P);
  if N < 0 then
  begin
    TestFsReadHead := 'немає такого файла';
    Exit;
  end;
  if T.Nodes[N].Directory then
  begin
    TestFsReadHead := 'це каталог';
    Exit;
  end;
  Text := string(T.Nodes[N].Data);
  if (Max < 0) then
  begin
    TestFsReadHead := 'неправильний розмір';
    Exit;
  end;
  if Length(Text) > Max then
    SetLength(Text, Max);
  TestFsReadHead := '';
end;

function TestFsIsDir(const T: TTestFs; const P: string): Boolean;
var
  N: LongInt;
begin
  N := TestFsFind(T, P);
  TestFsIsDir := (N >= 0) and T.Nodes[N].Directory;
end;

function TestFsList(const T: TTestFs; const Dir: string;
  var E: TEntryArray): Boolean;
var
  I, N: LongInt;
begin
  SetLength(E, 0);
  TestFsList := (TestFsFind(T, Dir) >= 0) and TestFsIsDir(T, Dir);
  if not TestFsList then
    Exit;
  for I := 0 to High(T.Nodes) do
    if (T.Nodes[I].Path <> Dir) and (ParentPath(T.Nodes[I].Path) = Dir) then
    begin
      N := Length(E);
      SetLength(E, N + 1);
      E[N].Name := BaseName(T.Nodes[I].Path);
      E[N].IsDir := T.Nodes[I].Directory;
      if T.Nodes[I].Directory then
        E[N].Size := 0
      else
        E[N].Size := Length(T.Nodes[I].Data);
    end;
end;

function TestFsExists(const T: TTestFs; const P: string): Boolean;
begin
  TestFsExists := TestFsFind(T, P) >= 0;
end;

function TestFsMakeDir(Ctx: TFsContext; const P: string): Boolean;
begin
  TestFsMakeDir := False;
end;

function TestFsCopy(Ctx: TFsContext; const Src, Dst: string): Boolean;
begin
  TestFsCopy := False;
end;

function TestFsMove(Ctx: TFsContext; const Src, Dst: string): Boolean;
begin
  TestFsMove := False;
end;

function TestFsRemove(Ctx: TFsContext; const P: string): Boolean;
begin
  TestFsRemove := False;
end;

{ Поля таблиці TFs: лише передають контекст далі. }
function TestFsReadHeadProc(Ctx: TFsContext; const P: string; Max: LongInt;
  var Text: string): string;
begin
  TestFsReadHeadProc := TestFsReadHead(PTestFs(Ctx)^, P, Max, Text);
end;

function TestFsListProc(Ctx: TFsContext; const Dir: string;
  var E: TEntryArray): Boolean;
begin
  TestFsListProc := TestFsList(PTestFs(Ctx)^, Dir, E);
end;

function TestFsExistsProc(Ctx: TFsContext; const P: string): Boolean;
begin
  TestFsExistsProc := TestFsExists(PTestFs(Ctx)^, P);
end;

function TestFsIsDirProc(Ctx: TFsContext; const P: string): Boolean;
begin
  TestFsIsDirProc := TestFsIsDir(PTestFs(Ctx)^, P);
end;

procedure TestFsInit(var T: TTestFs);
begin
  FillChar(T, SizeOf(T), 0);
  SetLength(T.Nodes, 0);
  T.Fs.Ctx := @T;
  T.Fs.ReadHead := @TestFsReadHeadProc;
  T.Fs.List := @TestFsListProc;
  T.Fs.Exists := @TestFsExistsProc;
  T.Fs.IsDir := @TestFsIsDirProc;
  T.Fs.MakeDir := @TestFsMakeDir;
  T.Fs.CopyEntry := @TestFsCopy;
  T.Fs.Move := @TestFsMove;
  T.Fs.Remove := @TestFsRemove;
  TestFsAddDir(T, '/');
end;

function MakeIcon: string;
var
  Y, X: LongInt;
  Row: string;
begin
  MakeIcon := '';
  for Y := 0 to CardIconSize - 1 do
  begin
    Row := '';
    for X := 0 to CardIconSize - 1 do
      if (X = 0) and (Y = 0) then
        Row := Row + '#'
      else
        Row := Row + '.';
    MakeIcon := MakeIcon + Row + #10;
  end;
end;

function MakeCard(const Id, Resize: string): string; overload;
begin
  MakeCard := string(
    UTF8String('card=1' + #10) +
    UTF8String('id=') + UTF8String(Id) + UTF8String(#10) +
    UTF8String('version=1.0' + #10) +
    UTF8String('title=Годинник' + #10) +
    UTF8String('licence=LicenseRef-VOLNOSTI' + #10) +
    UTF8String('system=0.1' + #10) +
    UTF8String('icon=icon.txt' + #10) +
    UTF8String('window.1.title=Вікно Годинника' + #10) +
    UTF8String('window.1.size=120x120' + #10) +
    UTF8String('window.1.resize=') + UTF8String(Resize) + UTF8String(#10) +
    UTF8String('window.1.desk-icon=yes' + #10) +
    UTF8String('menu.1.title=Годинник' + #10) +
    UTF8String('menu.1.item.1=Запустити|Ctrl+O|open' + #10) +
    UTF8String('menu.1.item.2=-' + #10) +
    UTF8String('menu.1.item.3=Закрити|Ctrl+W|window.close' + #10));
end;

function MakeCard(const Id: string): string; overload;
begin
  MakeCard := MakeCard(Id, 'no');
end;

procedure Populate(var Fs: TTestFs);
var
  Card, Duplicate, Broken, BrokenRun: string;
begin
  Card := MakeCard('test-app');
  Duplicate := MakeCard('test-app');  { повторний ID відхиляється }
  Broken := StringReplace(MakeCard('broken-app'), 'icon=icon.txt', 'icon=missing.txt', []);
  BrokenRun := StringReplace(MakeCard('broken-run'), 'system=0.1',
    'system=0.1' + #10 + 'run=missing.wasm', []);
  TestFsAddDir(Fs, '/bazar');
  TestFsAddDir(Fs, '/bazar/0-valid');
  TestFsAddFile(Fs, '/bazar/0-valid/package.card', Card);
  TestFsAddFile(Fs, '/bazar/0-valid/icon.txt', MakeIcon);
  TestFsAddDir(Fs, '/bazar/1-duplicate');
  TestFsAddFile(Fs, '/bazar/1-duplicate/package.card', Duplicate);
  TestFsAddFile(Fs, '/bazar/1-duplicate/icon.txt', MakeIcon);
  TestFsAddDir(Fs, '/bazar/2-broken-run');
  TestFsAddFile(Fs, '/bazar/2-broken-run/package.card', BrokenRun);
  TestFsAddFile(Fs, '/bazar/2-broken-run/icon.txt', MakeIcon);
  TestFsAddDir(Fs, '/bazar/3-broken-icon');
  TestFsAddFile(Fs, '/bazar/3-broken-icon/package.card', Broken);
  TestFsAddDir(Fs, '/bazar/4-not-a-package');
end;

function ReadSourceText(const Path: string; MaxBytes: LongInt;
  var Text: string): Boolean;
var
  H: File;
  Size, Done: LongInt;
begin
  { Без exceptions: відкриття, розмір і читання - через IOResult, як у
    MakeProbeFile в vy_os_selftest. }
  ReadSourceText := False;
  Text := '';
  Assign(H, Path);
  FileMode := fmOpenRead or fmShareDenyWrite;
  {$I-}
  Reset(H, 1);
  {$I+}
  if IOResult <> 0 then
    Exit;
  {$I-}
  Size := FileSize(H);
  {$I+}
  if (IOResult <> 0) or (Size < 0) or (Size > MaxBytes) then
  begin
    {$I-}
    Close(H);
    {$I+}
    IOResult;
    Exit;
  end;
  SetLength(Text, Size);
  Done := 0;
  if Size > 0 then
  begin
    {$I-}
    BlockRead(H, Text[1], Size, Done);
    {$I+}
    if (IOResult <> 0) or (Done <> Size) then
    begin
      {$I-}
      Close(H);
      {$I+}
      IOResult;
      Text := '';
      Exit;
    end;
  end;
  {$I-}
  Close(H);
  {$I+}
  if IOResult <> 0 then
  begin
    Text := '';
    Exit;
  end;
  ReadSourceText := True;
end;

function CardHasExplicitSetting(const Text, Key, Expected: string): Boolean;
var
  Lines: TStringList;
  I, EqPos: LongInt;
  Line: string;
begin
  CardHasExplicitSetting := False;
  Lines := TStringList.Create;
  Lines.Text := Text;
  for I := 0 to Lines.Count - 1 do
  begin
    Line := Trim(Lines[I]);
    if (Line = '') or (Line[1] = '#') then
      Continue;
    EqPos := Pos('=', Line);
    if (EqPos < 2) then
      Continue;
    if (Trim(Copy(Line, 1, EqPos - 1)) = Key) and
       (Trim(Copy(Line, EqPos + 1, Length(Line))) = Expected) then
    begin
      CardHasExplicitSetting := True;
      Break;
    end;
  end;
  Lines.Free;
end;

procedure CheckRepositoryCard(const LabelText: UTF8String;
  const PackageDir, CardPath: string;
  IsTemplate: Boolean; var CardCount, AppCount, ResourceCount: LongInt);
var
  Card: TCard;
  Icon: TCardIcon;
  Data, Err, IconData, IconPath, RunPath: string;
  M, I, J, Actions, MenuActions, ShortcutCount, Key, Mods: LongInt;
  SeenKeys, SeenMods: array[0..CardMenuMax * CardItemMax - 1] of LongInt;
  Item: TCardItem;
  IsProgram, Ok, Duplicate: Boolean;
begin
  Inc(CardCount);
  Ok := ReadSourceText(CardPath, DeskPackageCardMax, Data);
  Check(LabelText, ': картка читається', Ok);
  if not Ok then
    Exit;

  if IsTemplate then
  begin
    Data := StringReplace(Data, '@VYSHNIA_PACKAGE_ID@',
      'vyshnia-0.1.0-abcdef0', [rfReplaceAll]);
    Check(LabelText, ': ID залежності шаблону підставлено',
      Pos('@VYSHNIA_PACKAGE_ID@', Data) = 0);
  end;

  Ok := CardParse(Data, Card, Err);
  Check(LabelText, ': картка проходить суворий розбір', Ok);
  if not Ok then
  begin
    WriteLn('    ', Err);
    Exit;
  end;

  Check(LabelText, ': ID відповідає теці пакунка',
    CompareText(Card.Id, ExtractFileName(ExcludeTrailingPathDelimiter(PackageDir))) = 0);

  IconPath := IncludeTrailingPathDelimiter(PackageDir) + Card.Icon;
  Ok := ReadSourceText(IconPath, DeskPackageIconMax, IconData) and
    CardIconParse(IconData, Icon, Err);
  Check(LabelText, ': значок існує та має формат 32x32', Ok);

  IsProgram := (Card.Run <> '') or (Card.WinCount > 0) or
    (Card.MenuCount > 0) or (Card.Rights[crScreen] = 'own-window');

  if IsProgram then
  begin
    Inc(AppCount);
    Check(LabelText, ': програма має власне системне вікно',
      Card.Rights[crScreen] = 'own-window');
    Check(LabelText, ': програма оголошує хоча б одне вікно',
      Card.WinCount > 0);
    Check(LabelText, ': програма оголошує меню',
      Card.MenuCount > 0);

    if Card.Run <> '' then
    begin
      RunPath := IncludeTrailingPathDelimiter(PackageDir) + Card.Run;
      Check(LabelText, ': виконуваний модуль присутній', FileExists(RunPath));
    end;

    Actions := 0;
    ShortcutCount := 0;
    FillChar(SeenKeys, SizeOf(SeenKeys), 0);
    FillChar(SeenMods, SizeOf(SeenMods), 0);
    for M := 0 to Card.MenuCount - 1 do
    begin
      MenuActions := 0;
      Check(LabelText, ': заголовок меню має назву',
        Card.Menu[M].Title <> '');
      for I := 0 to Card.Menu[M].Count - 1 do
      begin
        Item := Card.Menu[M].Items[I];
        if Item.Separator then
          Continue;
        Inc(MenuActions);
        Inc(Actions);
        Check(LabelText, ': пункт меню має команду',
          (Item.Text <> '') and (Item.Command <> ''));
        Check(LabelText, ': кожна дія має клавішне сполучення',
          Item.Hint <> '');
        if Item.Hint <> '' then
        begin
          Ok := ParseBinding(Item.Hint, Key, Mods);
          Check(LabelText, ': клавішне сполучення має синтаксис системи',
            Ok);
          if Ok then
          begin
            Duplicate := False;
            for J := 0 to ShortcutCount - 1 do
              if (SeenKeys[J] = Key) and (SeenMods[J] = Mods) then
                Duplicate := True;
            Check(LabelText, ': клавішне сполучення не дублюється',
              not Duplicate);
            if not Duplicate then
            begin
              SeenKeys[ShortcutCount] := Key;
              SeenMods[ShortcutCount] := Mods;
              Inc(ShortcutCount);
            end;
          end;
        end;
      end;
      Check(LabelText, ': кожне меню має принаймні одну дію',
        MenuActions > 0);
    end;
    Check(LabelText, ': оголошено принаймні одну дію', Actions > 0);
  end
  else
  begin
    Inc(ResourceCount);
    Check(LabelText, ': ресурс явно не запитує віконний доступ',
      (Card.Rights[crScreen] = 'none') and
      CardHasExplicitSetting(Data, 'rights.screen', 'none'));
    Check(LabelText, ': ресурс не маскує програму без вікна',
      (Card.WinCount = 0) and (Card.MenuCount = 0) and (Card.Run = ''));
  end;
end;

procedure CheckRepositoryPackageCards;
var
  Search: TSearchRec;
  Root, PackageDir, CardPath, TemplatePath: string;
  Found, CardCount, AppCount, ResourceCount: LongInt;
begin
  Check('коментар не підміняє явну відмову від вікон',
    not CardHasExplicitSetting('# rights.screen=none' + #10 + 'card=1',
      'rights.screen', 'none'));
  Check('явна відмова від вікон читається як поле картки',
    CardHasExplicitSetting('card=1' + #10 + 'rights.screen=none',
      'rights.screen', 'none'));
  WriteLn('== Інтерфейсний контракт вихідних пакунків ==');
  Root := 'ui' + PathDelim + 'packages';
  Check('тека вихідних пакунків існує', DirectoryExists(Root));
  if not DirectoryExists(Root) then
    Exit;

  CardCount := 0;
  AppCount := 0;
  ResourceCount := 0;
  Found := FindFirst(IncludeTrailingPathDelimiter(Root) + '*',
    faDirectory, Search);
  Check('перелік тек пакунків читається', Found = 0);
  if Found = 0 then
  begin
    repeat
      if (Search.Name = '.') or (Search.Name = '..') then
        Continue;
      PackageDir := IncludeTrailingPathDelimiter(Root) + Search.Name;
      CardPath := IncludeTrailingPathDelimiter(PackageDir) + 'package.card';
      TemplatePath := IncludeTrailingPathDelimiter(PackageDir) + 'package.card.in';
      if FileExists(CardPath) then
        CheckRepositoryCard(Search.Name, PackageDir, CardPath, False,
          CardCount, AppCount, ResourceCount);
      if FileExists(TemplatePath) then
        CheckRepositoryCard(Search.Name, PackageDir, TemplatePath, True,
          CardCount, AppCount, ResourceCount);
    until FindNext(Search) <> 0;
    FindClose(Search);
  end;

  Check('у репозиторії є картки або шаблони пакунків', CardCount > 0);
  Check('є приклад пакунка з вікном і діями', AppCount > 0);
  Check('ресурсний пакунок явно відділений від програм', ResourceCount > 0);
  WriteLn('  карток і шаблонів: ', CardCount,
    ', програмних описів: ', AppCount,
    ', ресурсних описів: ', ResourceCount);
end;

var
  Fs: TTestFs;
  Packages: TDeskPackages;
  Icon: TCardIcon;
  ParsedCard: TCard;
  Err: string;
  F: TFrame;
  Wm: TWm;
  Damage: TRegion;
  Reg: TCmdRegistry;
  Ev: TEvent;
  Pkg: LongInt;
begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount > 0) and (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_desk_packages_selftest [--selftest]');
    Halt(2);
  end;

  { Тест читає ui/packages і tests/... відносно поточної теки. З іншої теки
    він дав би лише загадковий FAIL «тека вихідних пакунків існує». }
  if not DirectoryExists('ui' + PathDelim + 'packages') then
  begin
    WriteLn(StdErr, 'ЗАПУСК НЕ З КОРЕНЯ СХОВИЩА: немає ui', PathDelim,
      'packages від поточної теки.');
    WriteLn(StdErr, 'Запусти з кореня: ui/build/vy-desk-packages-selftest --selftest');
    Halt(2);
  end;

  Checks := 0;
  Failures := 0;
  CheckRepositoryPackageCards;
  TestFsInit(Fs);
  Populate(Fs);
  WriteLn('== Читання карток ==');
  DeskPackagesLoad(Fs.Fs, '/bazar', Packages);
  Check('одна коректна картка завантажена', Packages.Count = 1);
  Check('дублікат ID, відсутній виконуваний файл і значок відхилені', Packages.Rejected = 3);
  Check('підкаталог без картки не вважається пакетом', Packages.Count = 1);
  Check('картка позначає значок на столі', DeskPackageHasDeskIcon(Packages.Items[0]));
  Check('картка має опис меню', (Packages.Items[0].Card.MenuCount = 1) and
    (Packages.Items[0].Card.Menu[0].Count = 3));
  Check('параметр resize=yes зберігається парсером',
    CardParse(MakeCard('resize-test', 'yes'), ParsedCard, Err) and
    ParsedCard.Win[0].Resize);
  DeskPackagesLoad(Fs.Fs, '../bazar', Packages);
  Check('відносний корінь не читається', Packages.Count = 0);

  WriteLn('== Формат значка ==');
  Check('32x32 значок проходить перевірку',
    CardIconParse(MakeIcon, Icon, Err));
  Check('пошкоджений значок відхиляється',
    not CardIconParse('#' + #10, Icon, Err));
  DeskPackagesLoad(Fs.Fs, '/bazar', Packages);
  FrameInit(F, 40, 40);
  DeskPackageDrawIcon(F, Packages.Items[0], 2, 3, False);
  Check('перший піксель значка чорний', FrameGet(F, 2, 3));
  Check('порожній піксель значка білий', not FrameGet(F, 3, 3));
  DeskPackageDrawIcon(F, Packages.Items[0], 2, 3, True);
  Check('інверсія виділеного значка', not FrameGet(F, 2, 3));

  WriteLn('== Стіл і вікно пакета ==');
  WmInit(Wm, 480, 270);
  Wm.IconsShown := True;
  WmDeskPackagesLoad(Wm, Fs.Fs, '/bazar');
  Check('менеджер столу отримав пакет', Wm.DeskPackages.Count = 1);
  Pkg := WmDeskPackageAt(Wm, 5, 20);
  Check('пакет має клітинку на столі', Pkg = 0);
  SetLength(Damage, 0);
  WmDeskPackageSelect(Wm, 0, Damage);
  Check('клік виділяє пакет', Wm.DeskPackageSel = 0);

  FrameInit(F, 480, 270);
  WmPaintAll(Wm, F);
  Check('виділений значок інвертує перший піксель',
    not FrameGet(F, WmDeskPackageRect(Wm, 0).L + 26, WmDeskPackageRect(Wm, 0).T));

  RegInit(Reg);
  RegisterStandard(Reg);
  Ev := MakeMouse(evMouseMove, 400, 200);
  CoreHandle(Wm, Reg, Ev, Damage);
  Check('звичайна подія не відкриває неініціалізований діалог',
    WmFindApp(Wm, AppDeskPackage) < 0);
  Ev := MakeMouse(evMouseDouble, 5, 20);
  CoreHandle(Wm, Reg, Ev, Damage);
  Check('подвійний клік відкриває вікно пакета',
    WmFindApp(Wm, AppDeskPackage) >= 0);
  Check('вікно взяло заголовок із картки',
    (Wm.Count > 0) and
    ShortUtf8Equals(Wm.Win[Wm.Count - 1].Title, 'Вікно Годинника'));
  Check('розмір вікна взято з картки',
    (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].W = 122) and
    (Wm.Win[Wm.Count - 1].H = 131));
  Check('пункти меню взято з картки',
    ShortUtf8Equals(Wm.Apps[AppDeskPackage].MenuName[0], 'Годинник') and
    (Wm.Apps[AppDeskPackage].MenuCount[0] = 3));
  Check('команда не запускається без WASM-виконавця',
    Wm.Apps[AppDeskPackage].MenuItems[0, 0].Cmd = MiDisabled);
  Check('розділювач меню збережено',
    Wm.Apps[AppDeskPackage].MenuItems[0, 1].Cmd = MiSeparator);
  Check('системна команда window.close працює без WASM',
    Wm.Apps[AppDeskPackage].MenuItems[0, 2].Cmd = cmClose);

  if (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].Dlg <> nil) then
  begin
    DlgClick(Wm.DeskPackageDlg, 12, 101);
    WmDeskPackageTake(Wm, Damage);
  end;
  Check('кнопка "Закрити" прибирає картку',
    WmFindApp(Wm, AppDeskPackage) < 0);

  Wm.DeskPackages.Items[0].Card.Win[0].Resize := True;
  WmDeskPackageOpen(Wm, 0, Damage);
  Check('resize=yes створює вікно з можливістю зміни розміру',
    (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].Kind = 10));
  Check('розширюване вікно зберігає діалогові елементи',
    (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].Dlg <> nil));
  DlgClick(Wm.DeskPackageDlg, 12, 101);
  WmDeskPackageTake(Wm, Damage);
  Check('розширюване вікно теж закривається', WmFindApp(Wm, AppDeskPackage) < 0);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
