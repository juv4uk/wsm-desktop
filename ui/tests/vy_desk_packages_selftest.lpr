{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест карток пакетів на столі: каталог, 32x32 значок, вибір і вікно. }

program vy_desk_packages_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, SysUtils, vy_fm, vy_card, vy_frame, vy_region, vy_wm, vy_icons,
  vy_cmd, vy_events, vy_core, vy_ctrl, vy_desk_packages;

type
  TTestNode = record
    Path: string;
    Directory: Boolean;
    Data: RawByteString;
  end;

  TTestFs = class(TFs)
  private
    Nodes: array of TTestNode;
    function Find(const P: string): LongInt;
  public
    constructor Create;
    procedure AddDir(const P: string);
    procedure AddFile(const P: string; const Data: RawByteString);
    function ReadHead(const P: string; Max: LongInt; var Text: string): string; override;
    function List(const Dir: string; var E: TEntryArray): Boolean; override;
    function Exists(const P: string): Boolean; override;
    function IsDir(const P: string): Boolean; override;
    function MakeDir(const P: string): Boolean; override;
    function Copy(const Src, Dst: string): Boolean; override;
    function Move(const Src, Dst: string): Boolean; override;
    function Remove(const P: string): Boolean; override;
  end;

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
      Exit(False);
end;

constructor TTestFs.Create;
begin
  inherited Create;
  SetLength(Nodes, 0);
  AddDir('/');
end;

function TTestFs.Find(const P: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to High(Nodes) do
    if Nodes[I].Path = P then
      Exit(I);
  Find := -1;
end;

procedure TTestFs.AddDir(const P: string);
var
  N: LongInt;
begin
  if Find(P) >= 0 then
    Exit;
  N := Length(Nodes);
  SetLength(Nodes, N + 1);
  Nodes[N].Path := P;
  Nodes[N].Directory := True;
  Nodes[N].Data := '';
end;

procedure TTestFs.AddFile(const P: string; const Data: RawByteString);
var
  N: LongInt;
begin
  N := Find(P);
  if N < 0 then
  begin
    N := Length(Nodes);
    SetLength(Nodes, N + 1);
  end;
  Nodes[N].Path := P;
  Nodes[N].Directory := False;
  Nodes[N].Data := Data;
end;

function TTestFs.ReadHead(const P: string; Max: LongInt; var Text: string): string;
var
  N: LongInt;
begin
  Text := '';
  N := Find(P);
  if N < 0 then
    Exit('немає такого файла');
  if Nodes[N].Directory then
    Exit('це каталог');
  Text := string(Nodes[N].Data);
  if (Max < 0) then
    Exit('неправильний розмір');
  if Length(Text) > Max then
    SetLength(Text, Max);
  ReadHead := '';
end;

function TTestFs.List(const Dir: string; var E: TEntryArray): Boolean;
var
  I, N: LongInt;
begin
  SetLength(E, 0);
  List := (Find(Dir) >= 0) and IsDir(Dir);
  if not List then
    Exit;
  for I := 0 to High(Nodes) do
    if (Nodes[I].Path <> Dir) and (ParentPath(Nodes[I].Path) = Dir) then
    begin
      N := Length(E);
      SetLength(E, N + 1);
      E[N].Name := BaseName(Nodes[I].Path);
      E[N].IsDir := Nodes[I].Directory;
      if Nodes[I].Directory then
        E[N].Size := 0
      else
        E[N].Size := Length(Nodes[I].Data);
    end;
end;

function TTestFs.Exists(const P: string): Boolean;
begin
  Exists := Find(P) >= 0;
end;

function TTestFs.IsDir(const P: string): Boolean;
var
  N: LongInt;
begin
  N := Find(P);
  IsDir := (N >= 0) and Nodes[N].Directory;
end;

function TTestFs.MakeDir(const P: string): Boolean;
begin
  MakeDir := False;
end;

function TTestFs.Copy(const Src, Dst: string): Boolean;
begin
  Copy := False;
end;

function TTestFs.Move(const Src, Dst: string): Boolean;
begin
  Move := False;
end;

function TTestFs.Remove(const P: string): Boolean;
begin
  Remove := False;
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

function MakeCard(const Id: string; Resize: string = 'no'): string;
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

procedure Populate(Fs: TTestFs);
var
  Card, Duplicate, Broken, BrokenRun: string;
begin
  Card := MakeCard('test-app');
  Duplicate := MakeCard('test-app');  { повторний ID відхиляється }
  Broken := StringReplace(MakeCard('broken-app'), 'icon=icon.txt', 'icon=missing.txt', []);
  BrokenRun := StringReplace(MakeCard('broken-run'), 'system=0.1',
    'system=0.1' + #10 + 'run=missing.wasm', []);
  Fs.AddDir('/bazar');
  Fs.AddDir('/bazar/0-valid');
  Fs.AddFile('/bazar/0-valid/package.card', Card);
  Fs.AddFile('/bazar/0-valid/icon.txt', MakeIcon);
  Fs.AddDir('/bazar/1-duplicate');
  Fs.AddFile('/bazar/1-duplicate/package.card', Duplicate);
  Fs.AddFile('/bazar/1-duplicate/icon.txt', MakeIcon);
  Fs.AddDir('/bazar/2-broken-run');
  Fs.AddFile('/bazar/2-broken-run/package.card', BrokenRun);
  Fs.AddFile('/bazar/2-broken-run/icon.txt', MakeIcon);
  Fs.AddDir('/bazar/3-broken-icon');
  Fs.AddFile('/bazar/3-broken-icon/package.card', Broken);
  Fs.AddDir('/bazar/4-not-a-package');
end;

function ReadSourceText(const Path: string; MaxBytes: LongInt;
  var Text: string): Boolean;
var
  Stream: TFileStream;
  Size: LongInt;
begin
  ReadSourceText := False;
  Text := '';
  try
    Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
    try
      if Stream.Size > MaxBytes then
        Exit;
      Size := LongInt(Stream.Size);
      SetLength(Text, Size);
      if Size > 0 then
        Stream.ReadBuffer(Text[1], Size);
    finally
      Stream.Free;
    end;
    ReadSourceText := True;
  except
    Text := '';
    ReadSourceText := False;
  end;
end;

function CardHasExplicitSetting(const Text, Key, Expected: string): Boolean;
var
  Lines: TStringList;
  I, EqPos: LongInt;
  Line: string;
begin
  CardHasExplicitSetting := False;
  Lines := TStringList.Create;
  try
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
        Exit(True);
    end;
  finally
    Lines.Free;
  end;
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
  Fs := TTestFs.Create;
  try
    Populate(Fs);
    WriteLn('== Читання карток ==');
    DeskPackagesLoad(Fs, '/bazar', Packages);
    Check('одна коректна картка завантажена', Packages.Count = 1);
    Check('дублікат ID, відсутній виконуваний файл і значок відхилені', Packages.Rejected = 3);
    Check('підкаталог без картки не вважається пакетом', Packages.Count = 1);
    Check('картка позначає значок на столі', DeskPackageHasDeskIcon(Packages.Items[0]));
    Check('картка має опис меню', (Packages.Items[0].Card.MenuCount = 1) and
      (Packages.Items[0].Card.Menu[0].Count = 3));
    Check('параметр resize=yes зберігається парсером',
      CardParse(MakeCard('resize-test', 'yes'), ParsedCard, Err) and
      ParsedCard.Win[0].Resize);
    DeskPackagesLoad(Fs, '../bazar', Packages);
    Check('відносний корінь не читається', Packages.Count = 0);

    WriteLn('== Формат значка ==');
    Check('32x32 значок проходить перевірку',
      CardIconParse(MakeIcon, Icon, Err));
    Check('пошкоджений значок відхиляється',
      not CardIconParse('#' + #10, Icon, Err));
    DeskPackagesLoad(Fs, '/bazar', Packages);
    FrameInit(F, 40, 40);
    DeskPackageDrawIcon(F, Packages.Items[0], 2, 3, False);
    Check('перший піксель значка чорний', FrameGet(F, 2, 3));
    Check('порожній піксель значка білий', not FrameGet(F, 3, 3));
    DeskPackageDrawIcon(F, Packages.Items[0], 2, 3, True);
    Check('інверсія виділеного значка', not FrameGet(F, 2, 3));

    WriteLn('== Стіл і вікно пакета ==');
    WmInit(Wm, 480, 270);
    Wm.IconsShown := True;
    WmDeskPackagesLoad(Wm, Fs, '/bazar');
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

  finally
    Fs.Free;
  end;

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
