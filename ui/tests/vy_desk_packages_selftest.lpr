{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест карток пакетів на столі: каталог, 32x32 значок, вибір і вікно. }

program vy_desk_packages_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_fm, vy_card, vy_frame, vy_region, vy_wm, vy_icons,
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

const
  TestFingerprint =
    '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

var
  LastTrustPackageId: string;

function MockVerifiedTrust(const BazarRoot, PackageId, PackageDir: string;
  out SignerName, SignerFingerprint, ErrorText: string): Boolean;
begin
  LastTrustPackageId := PackageId;
  SignerName := 'owner-release';
  SignerFingerprint := TestFingerprint;
  ErrorText := '';
  Result := True;
end;

function MockAbsentTrust(const BazarRoot, PackageId, PackageDir: string;
  out SignerName, SignerFingerprint, ErrorText: string): Boolean;
begin
  SignerName := 'must-not-leak';
  SignerFingerprint := TestFingerprint;
  ErrorText := '';
  Result := False;
end;

function MockRejectedTrust(const BazarRoot, PackageId, PackageDir: string;
  out SignerName, SignerFingerprint, ErrorText: string): Boolean;
begin
  SignerName := 'must-not-leak';
  SignerFingerprint := TestFingerprint;
  ErrorText := 'NAR hash mismatch';
  Result := False;
end;

function DialogHasLabel(const D: TDialog; const Needle: string): Boolean;
var
  I: LongInt;
begin
  for I := 0 to D.Count - 1 do
    if Pos(Needle, D.Ctl[I].Text) > 0 then
      Exit(True);
  Result := False;
end;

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
    Exit('немає такого файла');
  if Nodes[N].Directory then
    Exit('це каталог');
  Text := Nodes[N].Data;
  if (Max < 0) then
    Exit('неправильний розмір');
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
    'window.1.title=Вікно Годинника' + #10 +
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
  if (ParamCount > 0) and (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_desk_packages_selftest [--selftest]');
    Halt(2);
  end;

  Checks := 0;
  Failures := 0;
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
    Check('без host provider підпис має стан недоступний',
      Packages.Items[0].TrustState = dptsUnavailable);

    LastTrustPackageId := '';
    DeskPackagesLoad(Fs, '/bazar', Packages, @MockVerifiedTrust);
    Check('receipt шукається за повним ID каталогу, а не Card.Id',
      LastTrustPackageId = '0-valid');
    Check('завантажувач зберігає перевіреного підписанта та fingerprint',
      (Packages.Items[0].TrustState = dptsVerified) and
      (Packages.Items[0].SignerName = 'owner-release') and
      (Packages.Items[0].SignerFingerprint = TestFingerprint));

    DeskPackagesLoad(Fs, '/bazar', Packages, @MockAbsentTrust);
    Check('відсутній receipt не дозволяє витекти неперевіреному імені',
      (Packages.Items[0].TrustState = dptsAbsent) and
      (Packages.Items[0].SignerName = '') and
      (Packages.Items[0].SignerFingerprint = ''));

    DeskPackagesLoad(Fs, '/bazar', Packages, @MockRejectedTrust);
    Check('пошкоджений receipt позначається непідтвердженим без імені',
      (Packages.Items[0].TrustState = dptsRejected) and
      (Packages.Items[0].SignerName = '') and
      (Packages.Items[0].SignerFingerprint = ''));

    DeskPackagesLoad(Fs, '/bazar', Packages, @MockVerifiedTrust);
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
    WmDeskPackagesLoad(Wm, Fs, '/bazar', @MockVerifiedTrust);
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
    Check('діалог показує лише hash-verified підписанта',
      DialogHasLabel(Wm.DeskPackageDlg, 'Підпис перевірено: owner-release'));
    Check('вікно взяло заголовок із картки',
      (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].Title = 'Вікно Годинника'));
    Check('розмір вікна взято з картки',
      (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].W = 122) and
      (Wm.Win[Wm.Count - 1].H = 131));
    Check('пункти меню взято з картки',
      (Wm.Apps[AppDeskPackage].MenuName[0] = 'Годинник') and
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
    Check('кнопка «Закрити» прибирає картку',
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
