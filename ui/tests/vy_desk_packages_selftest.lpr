{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест карток пакет╕в на стол╕: каталог, 32x32 значок, виб╕р ╕ в╕кно. }

program vy_desk_packages_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  Classes, SysUtils, vy_fm, vy_card, vy_frame, vy_region, vy_wm, vy_icons,
  vy_cmd, vy_events, vy_core, vy_ctrl, vy_desk_packages;

type
  TTestNode = record
    Path: string;
    Directory: Boolean;
    Data: string;
  end;

  TTestFs = class(TFs)
  private
    Nodes: array of TTestNode;
    function Find(const P: string): LongInt;
  public
    constructor Create;
    procedure AddDir(const P: string);
    procedure AddFile(const P, Data: string);
    function ReadHead(const P: string; Max: LongInt; out Text: string): string; override;
    function List(const Dir: string; out E: TEntryArray): Boolean; override;
    function Exists(const P: string): Boolean; override;
    function IsDir(const P: string): Boolean; override;
    function MakeDir(const P: string): Boolean; override;
    function Copy(const Src, Dst: string): Boolean; override;
    function Move(const Src, Dst: string): Boolean; override;
    function Remove(const P: string): Boolean; override;
  end;

var
  Checks, Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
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
  Result := -1;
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

procedure TTestFs.AddFile(const P, Data: string);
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

function TTestFs.ReadHead(const P: string; Max: LongInt; out Text: string): string;
var
  N: LongInt;
begin
  Text := '';
  N := Find(P);
  if N < 0 then
    Exit('нема╓ такого файла');
  if Nodes[N].Directory then
    Exit('це каталог');
  Text := Nodes[N].Data;
  if (Max < 0) then
    Exit('неправильний розм╕р');
  if Length(Text) > Max then
    SetLength(Text, Max);
  Result := '';
end;

function TTestFs.List(const Dir: string; out E: TEntryArray): Boolean;
var
  I, N: LongInt;
begin
  SetLength(E, 0);
  Result := (Find(Dir) >= 0) and IsDir(Dir);
  if not Result then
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
  Result := Find(P) >= 0;
end;

function TTestFs.IsDir(const P: string): Boolean;
var
  N: LongInt;
begin
  N := Find(P);
  Result := (N >= 0) and Nodes[N].Directory;
end;

function TTestFs.MakeDir(const P: string): Boolean;
begin
  Result := False;
end;

function TTestFs.Copy(const Src, Dst: string): Boolean;
begin
  Result := False;
end;

function TTestFs.Move(const Src, Dst: string): Boolean;
begin
  Result := False;
end;

function TTestFs.Remove(const P: string): Boolean;
begin
  Result := False;
end;

function MakeIcon: string;
var
  Y, X: LongInt;
  Row: string;
begin
  Result := '';
  for Y := 0 to CardIconSize - 1 do
  begin
    Row := '';
    for X := 0 to CardIconSize - 1 do
      if (X = 0) and (Y = 0) then
        Row := Row + '#'
      else
        Row := Row + '.';
    Result := Result + Row + #10;
  end;
end;

function MakeCard(const Id: string; Resize: string = 'no'): string;
begin
  Result :=
    'card=1' + #10 +
    'id=' + Id + #10 +
    'version=1.0' + #10 +
    'title=Годинник' + #10 +
    'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 +
    'icon=icon.txt' + #10 +
    'window.1.title=В╕кно Годинника' + #10 +
    'window.1.size=120x120' + #10 +
    'window.1.resize=' + Resize + #10 +
    'window.1.desk-icon=yes' + #10 +
    'menu.1.title=Годинник' + #10 +
    'menu.1.item.1=Запустити|Ctrl+O|open' + #10 +
    'menu.1.item.2=-' + #10 +
    'menu.1.item.3=Закрити|Ctrl+W|window.close' + #10;
end;

procedure Populate(Fs: TTestFs);
var
  Card, Duplicate, Broken, BrokenRun: string;
begin
  Card := MakeCard('test-app');
  Duplicate := MakeCard('test-app');  { повторний ID в╕дхиля╓ться }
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
  out Text: string): Boolean;
var
  Stream: TFileStream;
  Size: LongInt;
begin
  Result := False;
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
    Result := True;
  except
    Text := '';
    Result := False;
  end;
end;

function CardHasExplicitSetting(const Text, Key, Expected: string): Boolean;
var
  Lines: TStringList;
  I, EqPos: LongInt;
  Line: string;
begin
  Result := False;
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

procedure CheckRepositoryCard(const LabelText, PackageDir, CardPath: string;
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
  Check(LabelText + ': картка чита╓ться', Ok);
  if not Ok then
    Exit;

  if IsTemplate then
  begin
    Data := StringReplace(Data, '@VYSHNIA_PACKAGE_ID@',
      'vyshnia-0.1.0-abcdef0', [rfReplaceAll]);
    Check(LabelText + ': ID залежност╕ шаблону п╕дставлено',
      Pos('@VYSHNIA_PACKAGE_ID@', Data) = 0);
  end;

  Ok := CardParse(Data, Card, Err);
  Check(LabelText + ': картка проходить суворий розб╕р', Ok);
  if not Ok then
  begin
    WriteLn('    ', Err);
    Exit;
  end;

  Check(LabelText + ': ID в╕дпов╕да╓ тец╕ пакунка',
    CompareText(Card.Id, ExtractFileName(ExcludeTrailingPathDelimiter(PackageDir))) = 0);

  IconPath := IncludeTrailingPathDelimiter(PackageDir) + Card.Icon;
  Ok := ReadSourceText(IconPath, DeskPackageIconMax, IconData) and
    CardIconParse(IconData, Icon, Err);
  Check(LabelText + ': значок ╕сну╓ та ма╓ формат 32x32', Ok);

  IsProgram := (Card.Run <> '') or (Card.WinCount > 0) or
    (Card.MenuCount > 0) or (Card.Rights[crScreen] = 'own-window');

  if IsProgram then
  begin
    Inc(AppCount);
    Check(LabelText + ': програма ма╓ власне системне в╕кно',
      Card.Rights[crScreen] = 'own-window');
    Check(LabelText + ': програма оголошу╓ хоча б одне в╕кно',
      Card.WinCount > 0);
    Check(LabelText + ': програма оголошу╓ меню',
      Card.MenuCount > 0);

    if Card.Run <> '' then
    begin
      RunPath := IncludeTrailingPathDelimiter(PackageDir) + Card.Run;
      Check(LabelText + ': виконуваний модуль присутн╕й', FileExists(RunPath));
    end;

    Actions := 0;
    ShortcutCount := 0;
    FillChar(SeenKeys, SizeOf(SeenKeys), 0);
    FillChar(SeenMods, SizeOf(SeenMods), 0);
    for M := 0 to Card.MenuCount - 1 do
    begin
      MenuActions := 0;
      Check(LabelText + ': заголовок меню ма╓ назву',
        Card.Menu[M].Title <> '');
      for I := 0 to Card.Menu[M].Count - 1 do
      begin
        Item := Card.Menu[M].Items[I];
        if Item.Separator then
          Continue;
        Inc(MenuActions);
        Inc(Actions);
        Check(LabelText + ': пункт меню ма╓ команду',
          (Item.Text <> '') and (Item.Command <> ''));
        Check(LabelText + ': кожна д╕я ма╓ клав╕шне сполучення',
          Item.Hint <> '');
        if Item.Hint <> '' then
        begin
          Ok := ParseBinding(Item.Hint, Key, Mods);
          Check(LabelText + ': клав╕шне сполучення ма╓ синтаксис системи',
            Ok);
          if Ok then
          begin
            Duplicate := False;
            for J := 0 to ShortcutCount - 1 do
              if (SeenKeys[J] = Key) and (SeenMods[J] = Mods) then
                Duplicate := True;
            Check(LabelText + ': клав╕шне сполучення не дублю╓ться',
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
      Check(LabelText + ': кожне меню ма╓ принаймн╕ одну д╕ю',
        MenuActions > 0);
    end;
    Check(LabelText + ': оголошено принаймн╕ одну д╕ю', Actions > 0);
  end
  else
  begin
    Inc(ResourceCount);
    Check(LabelText + ': ресурс явно не запиту╓ в╕конний доступ',
      (Card.Rights[crScreen] = 'none') and
      CardHasExplicitSetting(Data, 'rights.screen', 'none'));
    Check(LabelText + ': ресурс не маску╓ програму без в╕кна',
      (Card.WinCount = 0) and (Card.MenuCount = 0) and (Card.Run = ''));
  end;
end;

procedure CheckRepositoryPackageCards;
var
  Search: TSearchRec;
  Root, PackageDir, CardPath, TemplatePath: string;
  Found, CardCount, AppCount, ResourceCount: LongInt;
begin
  Check('коментар не п╕дм╕ня╓ явну в╕дмову в╕д в╕кон',
    not CardHasExplicitSetting('# rights.screen=none' + #10 + 'card=1',
      'rights.screen', 'none'));
  Check('явна в╕дмова в╕д в╕кон чита╓ться як поле картки',
    CardHasExplicitSetting('card=1' + #10 + 'rights.screen=none',
      'rights.screen', 'none'));
  WriteLn('== ╤нтерфейсний контракт вих╕дних пакунк╕в ==');
  Root := 'ui' + PathDelim + 'packages';
  Check('тека вих╕дних пакунк╕в ╕сну╓', DirectoryExists(Root));
  if not DirectoryExists(Root) then
    Exit;

  CardCount := 0;
  AppCount := 0;
  ResourceCount := 0;
  Found := FindFirst(IncludeTrailingPathDelimiter(Root) + '*',
    faDirectory, Search);
  Check('перел╕к тек пакунк╕в чита╓ться', Found = 0);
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

  Check('у репозитор╕╖ ╓ картки або шаблони пакунк╕в', CardCount > 0);
  Check('╓ приклад пакунка з в╕кном ╕ д╕ями', AppCount > 0);
  Check('ресурсний пакунок явно в╕дд╕лений в╕д програм', ResourceCount > 0);
  WriteLn('  карток ╕ шаблон╕в: ', CardCount,
    ', програмних опис╕в: ', AppCount,
    ', ресурсних опис╕в: ', ResourceCount);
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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount > 0) and (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_desk_packages_selftest [--selftest]');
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
    Check('дубл╕кат ID, в╕дсутн╕й виконуваний файл ╕ значок в╕дхилен╕', Packages.Rejected = 3);
    Check('п╕дкаталог без картки не вважа╓ться пакетом', Packages.Count = 1);
    Check('картка познача╓ значок на стол╕', DeskPackageHasDeskIcon(Packages.Items[0]));
    Check('картка ма╓ опис меню', (Packages.Items[0].Card.MenuCount = 1) and
      (Packages.Items[0].Card.Menu[0].Count = 3));
    Check('параметр resize=yes збер╕га╓ться парсером',
      CardParse(MakeCard('resize-test', 'yes'), ParsedCard, Err) and
      ParsedCard.Win[0].Resize);
    DeskPackagesLoad(Fs, '../bazar', Packages);
    Check('в╕дносний кор╕нь не чита╓ться', Packages.Count = 0);

    WriteLn('== Формат значка ==');
    Check('32x32 значок проходить перев╕рку',
      CardIconParse(MakeIcon, Icon, Err));
    Check('пошкоджений значок в╕дхиля╓ться',
      not CardIconParse('#' + #10, Icon, Err));
    DeskPackagesLoad(Fs, '/bazar', Packages);
    FrameInit(F, 40, 40);
    DeskPackageDrawIcon(F, Packages.Items[0], 2, 3, False);
    Check('перший п╕ксель значка чорний', FrameGet(F, 2, 3));
    Check('порожн╕й п╕ксель значка б╕лий', not FrameGet(F, 3, 3));
    DeskPackageDrawIcon(F, Packages.Items[0], 2, 3, True);
    Check('╕нверс╕я вид╕леного значка', not FrameGet(F, 2, 3));

    WriteLn('== Ст╕л ╕ в╕кно пакета ==');
    WmInit(Wm, 480, 270);
    Wm.IconsShown := True;
    WmDeskPackagesLoad(Wm, Fs, '/bazar');
    Check('менеджер столу отримав пакет', Wm.DeskPackages.Count = 1);
    Pkg := WmDeskPackageAt(Wm, 5, 20);
    Check('пакет ма╓ кл╕тинку на стол╕', Pkg = 0);
    SetLength(Damage, 0);
    WmDeskPackageSelect(Wm, 0, Damage);
    Check('кл╕к вид╕ля╓ пакет', Wm.DeskPackageSel = 0);

    FrameInit(F, 480, 270);
    WmPaintAll(Wm, F);
    Check('вид╕лений значок ╕нверту╓ перший п╕ксель',
      not FrameGet(F, WmDeskPackageRect(Wm, 0).L + 26, WmDeskPackageRect(Wm, 0).T));

    RegInit(Reg);
    RegisterStandard(Reg);
    Ev := MakeMouse(evMouseMove, 400, 200);
    CoreHandle(Wm, Reg, Ev, Damage);
    Check('звичайна под╕я не в╕дкрива╓ не╕н╕ц╕ал╕зований д╕алог',
      WmFindApp(Wm, AppDeskPackage) < 0);
    Ev := MakeMouse(evMouseDouble, 5, 20);
    CoreHandle(Wm, Reg, Ev, Damage);
    Check('подв╕йний кл╕к в╕дкрива╓ в╕кно пакета',
      WmFindApp(Wm, AppDeskPackage) >= 0);
    Check('в╕кно взяло заголовок ╕з картки',
      (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].Title = 'В╕кно Годинника'));
    Check('розм╕р в╕кна взято з картки',
      (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].W = 122) and
      (Wm.Win[Wm.Count - 1].H = 131));
    Check('пункти меню взято з картки',
      (Wm.Apps[AppDeskPackage].MenuName[0] = 'Годинник') and
      (Wm.Apps[AppDeskPackage].MenuCount[0] = 3));
    Check('команда не запуска╓ться без WASM-виконавця',
      Wm.Apps[AppDeskPackage].MenuItems[0, 0].Cmd = MiDisabled);
    Check('розд╕лювач меню збережено',
      Wm.Apps[AppDeskPackage].MenuItems[0, 1].Cmd = MiSeparator);
    Check('системна команда window.close працю╓ без WASM',
      Wm.Apps[AppDeskPackage].MenuItems[0, 2].Cmd = cmClose);

    if (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].Dlg <> nil) then
    begin
      DlgClick(Wm.DeskPackageDlg, 12, 101);
      WmDeskPackageTake(Wm, Damage);
    end;
    Check('кнопка "Закрити" прибира╓ картку',
      WmFindApp(Wm, AppDeskPackage) < 0);

    Wm.DeskPackages.Items[0].Card.Win[0].Resize := True;
    WmDeskPackageOpen(Wm, 0, Damage);
    Check('resize=yes створю╓ в╕кно з можлив╕стю зм╕ни розм╕ру',
      (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].Kind = 10));
    Check('розширюване в╕кно збер╕га╓ д╕алогов╕ елементи',
      (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].Dlg <> nil));
    DlgClick(Wm.DeskPackageDlg, 12, 101);
    WmDeskPackageTake(Wm, Damage);
    Check('розширюване в╕кно теж закрива╓ться', WmFindApp(Wm, AppDeskPackage) < 0);

  finally
    Fs.Free;
  end;

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
