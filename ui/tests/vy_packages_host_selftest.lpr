{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Повний host -> Bazar -> вікно шлях для справжнього NAR і сусіднього narinfo. }

program vy_packages_host_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  {$IFDEF UNIX}cwstring,{$ENDIF}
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
       (AWindow.Win[I].Title = 'Менеджер пакетів Bazar') then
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
  Check('вікно прийняло шлях ' + ExtractFileName(NarPath),
    (D <> nil) and (D^.Ctl[3].Text = NarPath));
  Check('клік "Встановити" прийнято для ' + ExtractFileName(NarPath),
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
  { Спільний UI-цикл не має кешового fixture. Тут перевіряємо справжню
    host-помилку на відсутньому файлі; real-cache сценарії запускає Bazar CI. }
  PackagesSetRoot('/__wsm_bazar_host_selftest_store__');
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  Check('host-вікно Bazar відкрито', D <> nil);
  if D <> nil then
  begin
    D^.Ctl[3].Text := '/__wsm_bazar_host_selftest_missing__/hodynnyk-1.0.nar';
    Check('клік по встановленню передано вікну', Click(Wm, 10, 151));
    PackagesTake(Wm, Damage);
    Check('реальна host-відмова доходить до статусу вікна',
      StatusContains(Wm, 'Не вдалося встановити пакет'));
  end;
  WriteLn;
  WriteLn('Перевірок: ', Checks, ', провалів: ', Failures);
  if Failures > 0 then
    Halt(1);
end;

var
  GoodRoot, GoodNar, BadHashRoot, BadHashNar,
  BadSizeRoot, BadSizeNar, PackageId: string;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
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
    WriteLn('FAIL  усі три корені сховища мають існувати');
    Halt(2);
  end;
  if (not FileExists(GoodNar)) or (not FileExists(ChangeFileExt(GoodNar, '.narinfo'))) or
     (not FileExists(BadHashNar)) or (not FileExists(ChangeFileExt(BadHashNar, '.narinfo'))) or
     (not FileExists(BadSizeNar)) or (not FileExists(ChangeFileExt(BadSizeNar, '.narinfo'))) then
  begin
    WriteLn('FAIL  кожен NAR повинен мати сусідній narinfo');
    Halt(2);
  end;

  BuildStartDesktop(Wm, Frame);
  SetLength(Damage, 0);
  PackagesHostBind;

  InstallThroughWindow(GoodRoot, GoodNar);
  Check('справжній нар з правильним narinfo встановлено через host-вікно',
    StatusContains(Wm, 'Встановлено:'));
  Check('після встановлення справжній пакет є у сховищі',
    FileExists(IncludeTrailingPathDelimiter(GoodRoot) +
      PackageId + DirectorySeparator + 'package.card'));

  InstallThroughWindow(BadHashRoot, BadHashNar);
  Check('підмінений NarHash видно у вікні після відмови host-адаптера',
    StatusContains(Wm, 'Не вдалося встановити пакет') and
    StatusContains(Wm, 'NarHash'));
  Check('підмінений NarHash не створив каталог пакета',
    not DirectoryExists(IncludeTrailingPathDelimiter(BadHashRoot) + PackageId));

  InstallThroughWindow(BadSizeRoot, BadSizeNar);
  Check('підмінений NarSize видно у вікні після відмови host-адаптера',
    StatusContains(Wm, 'Не вдалося встановити пакет') and
    StatusContains(Wm, 'NarSize'));
  Check('підмінений NarSize не створив каталог пакета',
    not DirectoryExists(IncludeTrailingPathDelimiter(BadSizeRoot) + PackageId));

  WriteLn;
  WriteLn('Перевірок: ', Checks, ', провалів: ', Failures);
  if Failures > 0 then
    Halt(1);
end.
