{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Повний host -> Bazar -> в╕кно шлях для справжнього NAR ╕ сус╕днього narinfo. }

program vy_packages_host_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_region, vy_frame, vy_scene, vy_wm, vy_ctrl,
  vy_packages, vy_packages_host;

var
  Checks, Failures: LongInt;
  Wm: TWm;
  Frame: TFrame;
  Damage: TRegion;
  D: PDialog;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name);
  end;
end;

function Dialog(var AWindow: TWm): PDialog;
var
  I: LongInt;
begin
  Result := nil;
  for I := 0 to AWindow.Count - 1 do
    if (AWindow.Win[I].Dlg <> nil) and
       (AWindow.Win[I].Title = 'Менеджер пакет╕в Bazar') then
      Exit(AWindow.Win[I].Dlg);
end;

function Click(var AWindow: TWm; X, Y: LongInt): Boolean;
begin
  D := Dialog(AWindow);
  Result := (D <> nil) and DlgClick(D^, X, Y);
end;

function StatusContains(var AWindow: TWm; const Needle: string): Boolean;
begin
  D := Dialog(AWindow);
  Result := (D <> nil) and
    ((Pos(Needle, D^.Ctl[13].Text) > 0) or
     (Pos(Needle, D^.Ctl[14].Text) > 0));
end;

procedure InstallThroughWindow(const Root, NarPath: string);
begin
  PackagesSetRoot(Root);
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  if D <> nil then
    D^.Ctl[3].Text := NarPath;
  Check('в╕кно прийняло шлях ' + ExtractFileName(NarPath),
    (D <> nil) and (D^.Ctl[3].Text = NarPath));
  Check('кл╕к "Встановити" прийнято для ' + ExtractFileName(NarPath),
    Click(Wm, 10, 151));
  PackagesTake(Wm, Damage);
end;

procedure RunSelfTest;
begin
  Checks := 0;
  Failures := 0;
  BuildStartDesktop(Wm, Frame);
  SetLength(Damage, 0);
  PackagesHostBind;
  { Сп╕льний UI-цикл не ма╓ кешового fixture. Тут перев╕ря╓мо справжню
    host-помилку на в╕дсутньому файл╕; real-cache сценар╕╖ запуска╓ Bazar CI. }
  PackagesSetRoot('/__wsm_bazar_host_selftest_store__');
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  Check('host-в╕кно Bazar в╕дкрито', D <> nil);
  if D <> nil then
  begin
    D^.Ctl[3].Text := '/__wsm_bazar_host_selftest_missing__/hodynnyk-1.0.nar';
    Check('кл╕к по встановленню передано в╕кну', Click(Wm, 10, 151));
    PackagesTake(Wm, Damage);
    Check('реальна host-в╕дмова доходить до статусу в╕кна',
      StatusContains(Wm, 'Не вдалося встановити пакет'));
  end;
  WriteLn;
  WriteLn('Перев╕рок: ', Checks, ', провал╕в: ', Failures);
  if Failures > 0 then
    Halt(1);
end;

var
  GoodRoot, GoodNar, BadHashRoot, BadHashNar,
  BadSizeRoot, BadSizeNar, PackageId: string;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
  begin
    RunSelfTest;
    Halt(0);
  end;

  Checks := 0;
  Failures := 0;
  if ParamCount <> 7 then
  begin
    WriteLn('usage: vy-packages-host-selftest GOOD_ROOT GOOD_NAR BAD_HASH_ROOT BAD_HASH_NAR BAD_SIZE_ROOT BAD_SIZE_NAR PACKAGE_ID');
    Halt(2);
  end;

  GoodRoot := ParamStr(1);
  GoodNar := ParamStr(2);
  BadHashRoot := ParamStr(3);
  BadHashNar := ParamStr(4);
  BadSizeRoot := ParamStr(5);
  BadSizeNar := ParamStr(6);
  PackageId := ParamStr(7);

  if (not DirectoryExists(GoodRoot)) or
     (not DirectoryExists(BadHashRoot)) or
     (not DirectoryExists(BadSizeRoot)) then
  begin
    WriteLn('FAIL  ус╕ три корен╕ сховища мають ╕снувати');
    Halt(2);
  end;
  if (not FileExists(GoodNar)) or (not FileExists(ChangeFileExt(GoodNar, '.narinfo'))) or
     (not FileExists(BadHashNar)) or (not FileExists(ChangeFileExt(BadHashNar, '.narinfo'))) or
     (not FileExists(BadSizeNar)) or (not FileExists(ChangeFileExt(BadSizeNar, '.narinfo'))) then
  begin
    WriteLn('FAIL  кожен NAR повинен мати сус╕дн╕й narinfo');
    Halt(2);
  end;

  BuildStartDesktop(Wm, Frame);
  SetLength(Damage, 0);
  PackagesHostBind;

  InstallThroughWindow(GoodRoot, GoodNar);
  Check('справжн╕й нар з правильним narinfo встановлено через host-в╕кно',
    StatusContains(Wm, 'Встановлено:'));
  Check('п╕сля встановлення справжн╕й пакет ╓ у сховищ╕',
    FileExists(IncludeTrailingPathDelimiter(GoodRoot) +
      PackageId + DirectorySeparator + 'package.card'));

  InstallThroughWindow(BadHashRoot, BadHashNar);
  Check('п╕дм╕нений NarHash видно у в╕кн╕ п╕сля в╕дмови host-адаптера',
    StatusContains(Wm, 'Не вдалося встановити пакет') and
    StatusContains(Wm, 'NarHash'));
  Check('п╕дм╕нений NarHash не створив каталог пакета',
    not DirectoryExists(IncludeTrailingPathDelimiter(BadHashRoot) + PackageId));

  InstallThroughWindow(BadSizeRoot, BadSizeNar);
  Check('п╕дм╕нений NarSize видно у в╕кн╕ п╕сля в╕дмови host-адаптера',
    StatusContains(Wm, 'Не вдалося встановити пакет') and
    StatusContains(Wm, 'NarSize'));
  Check('п╕дм╕нений NarSize не створив каталог пакета',
    not DirectoryExists(IncludeTrailingPathDelimiter(BadSizeRoot) + PackageId));

  WriteLn;
  WriteLn('Перев╕рок: ', Checks, ', провал╕в: ', Failures);
  if Failures > 0 then
    Halt(1);
end.
