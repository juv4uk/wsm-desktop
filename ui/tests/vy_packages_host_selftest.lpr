{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ðÏ×ÎÉÊ host -> Bazar -> ×¦ËÎÏ ÛÌÑÈ ÄÌÑ ÓÐÒÁ×ÖÎØÏÇÏ NAR ¦ ÓÕÓ¦ÄÎØÏÇÏ narinfo. }

program vy_packages_host_selftest;

{$mode objfpc}{$H+}{$codepage 21866}

uses
  SysUtils, fpwidestring, cpkoi8_u, vy_region, vy_frame, vy_scene, vy_wm, vy_ctrl,
  vy_packages, vy_packages_host;

var
  Checks, Failures: LongInt;
  Wm: TWm;
  Frame: TFrame;
  Damage: TRegion;
  D: PDialog;

type
  TKoi8UString = type AnsiString(21866);

{ Convert only at this test's UTF-8 host-UI boundary, using stock FPC RTL. }
function Koi8UToUTF8(const S: TKoi8UString): UTF8String;
var
  U: UnicodeString;
  Back: TKoi8UString;
  I: SizeInt;
begin
  SetMultiByteConversionCodePage(21866);
  SetMultiByteConversionCodePage(21866);
  U := UnicodeString(S);
  Back := TKoi8UString(U);
  if Length(Back) <> Length(S) then
    Halt(2);
  for I := 1 to Length(S) do
    if Back[I] <> S[I] then
      Halt(2);
  Result := UTF8Encode(U);
end;

procedure Check(const Name: TKoi8UString; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Koi8UToUTF8(Name))
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Koi8UToUTF8(Name));
  end;
end;

function Dialog(var AWindow: TWm): PDialog;
var
  I: LongInt;
begin
  Result := nil;
  for I := 0 to AWindow.Count - 1 do
    if (AWindow.Win[I].Dlg <> nil) and
       (AWindow.Win[I].Title = Koi8UToUTF8(TKoi8UString('íÅÎÅÄÖÅÒ ÐÁËÅÔ¦× Bazar'))) then
      Exit(AWindow.Win[I].Dlg);
end;

function Click(var AWindow: TWm; X, Y: LongInt): Boolean;
begin
  D := Dialog(AWindow);
  Result := (D <> nil) and DlgClick(D^, X, Y);
end;

function StatusContains(var AWindow: TWm; const Needle: TKoi8UString): Boolean;
begin
  D := Dialog(AWindow);
  Result := (D <> nil) and
    ((Pos(Koi8UToUTF8(Needle), D^.Ctl[13].Text) > 0) or
     (Pos(Koi8UToUTF8(Needle), D^.Ctl[14].Text) > 0));
end;

procedure InstallThroughWindow(const Root, NarPath: string);
begin
  PackagesSetRoot(Root);
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  if D <> nil then
    D^.Ctl[3].Text := NarPath;
  Check('×¦ËÎÏ ÐÒÉÊÎÑÌÏ ÛÌÑÈ ' + ExtractFileName(NarPath),
    (D <> nil) and (D^.Ctl[3].Text = NarPath));
  Check('ËÌ¦Ë "÷ÓÔÁÎÏ×ÉÔÉ" ÐÒÉÊÎÑÔÏ ÄÌÑ ' + ExtractFileName(NarPath),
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
  { óÐ¦ÌØÎÉÊ UI-ÃÉËÌ ÎÅ ÍÁ¤ ËÅÛÏ×ÏÇÏ fixture. ôÕÔ ÐÅÒÅ×¦ÒÑ¤ÍÏ ÓÐÒÁ×ÖÎÀ
    host-ÐÏÍÉÌËÕ ÎÁ ×¦ÄÓÕÔÎØÏÍÕ ÆÁÊÌ¦; real-cache ÓÃÅÎÁÒ¦§ ÚÁÐÕÓËÁ¤ Bazar CI. }
  PackagesSetRoot('/__wsm_bazar_host_selftest_store__');
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  Check('host-×¦ËÎÏ Bazar ×¦ÄËÒÉÔÏ', D <> nil);
  if D <> nil then
  begin
    D^.Ctl[3].Text := '/__wsm_bazar_host_selftest_missing__/hodynnyk-1.0.nar';
    Check('ËÌ¦Ë ÐÏ ×ÓÔÁÎÏ×ÌÅÎÎÀ ÐÅÒÅÄÁÎÏ ×¦ËÎÕ', Click(Wm, 10, 151));
    PackagesTake(Wm, Damage);
    Check('ÒÅÁÌØÎÁ host-×¦ÄÍÏ×Á ÄÏÈÏÄÉÔØ ÄÏ ÓÔÁÔÕÓÕ ×¦ËÎÁ',
      StatusContains(Wm, 'îÅ ×ÄÁÌÏÓÑ ×ÓÔÁÎÏ×ÉÔÉ ÐÁËÅÔ'));
  end;
  WriteLn;
  WriteLn('Checks: ', Checks, ', failures: ', Failures);
  if Failures > 0 then
    Halt(1);
end;

var
  GoodRoot, GoodNar, BadHashRoot, BadHashNar,
  BadSizeRoot, BadSizeNar, PackageId: string;

begin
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
    WriteLn('FAIL  ÕÓ¦ ÔÒÉ ËÏÒÅÎ¦ ÓÈÏ×ÉÝÁ ÍÁÀÔØ ¦ÓÎÕ×ÁÔÉ');
    Halt(2);
  end;
  if (not FileExists(GoodNar)) or (not FileExists(ChangeFileExt(GoodNar, '.narinfo'))) or
     (not FileExists(BadHashNar)) or (not FileExists(ChangeFileExt(BadHashNar, '.narinfo'))) or
     (not FileExists(BadSizeNar)) or (not FileExists(ChangeFileExt(BadSizeNar, '.narinfo'))) then
  begin
    WriteLn('FAIL  ËÏÖÅÎ NAR ÐÏ×ÉÎÅÎ ÍÁÔÉ ÓÕÓ¦ÄÎ¦Ê narinfo');
    Halt(2);
  end;

  BuildStartDesktop(Wm, Frame);
  SetLength(Damage, 0);
  PackagesHostBind;

  InstallThroughWindow(GoodRoot, GoodNar);
  Check('ÓÐÒÁ×ÖÎ¦Ê ÎÁÒ Ú ÐÒÁ×ÉÌØÎÉÍ narinfo ×ÓÔÁÎÏ×ÌÅÎÏ ÞÅÒÅÚ host-×¦ËÎÏ',
    StatusContains(Wm, '÷ÓÔÁÎÏ×ÌÅÎÏ:'));
  Check('Ð¦ÓÌÑ ×ÓÔÁÎÏ×ÌÅÎÎÑ ÓÐÒÁ×ÖÎ¦Ê ÐÁËÅÔ ¤ Õ ÓÈÏ×ÉÝ¦',
    FileExists(IncludeTrailingPathDelimiter(GoodRoot) +
      PackageId + DirectorySeparator + 'package.card'));

  InstallThroughWindow(BadHashRoot, BadHashNar);
  Check('Ð¦ÄÍ¦ÎÅÎÉÊ NarHash ×ÉÄÎÏ Õ ×¦ËÎ¦ Ð¦ÓÌÑ ×¦ÄÍÏ×É host-ÁÄÁÐÔÅÒÁ',
    StatusContains(Wm, 'îÅ ×ÄÁÌÏÓÑ ×ÓÔÁÎÏ×ÉÔÉ ÐÁËÅÔ') and
    StatusContains(Wm, 'NarHash'));
  Check('Ð¦ÄÍ¦ÎÅÎÉÊ NarHash ÎÅ ÓÔ×ÏÒÉ× ËÁÔÁÌÏÇ ÐÁËÅÔÁ',
    not DirectoryExists(IncludeTrailingPathDelimiter(BadHashRoot) + PackageId));

  InstallThroughWindow(BadSizeRoot, BadSizeNar);
  Check('Ð¦ÄÍ¦ÎÅÎÉÊ NarSize ×ÉÄÎÏ Õ ×¦ËÎ¦ Ð¦ÓÌÑ ×¦ÄÍÏ×É host-ÁÄÁÐÔÅÒÁ',
    StatusContains(Wm, 'îÅ ×ÄÁÌÏÓÑ ×ÓÔÁÎÏ×ÉÔÉ ÐÁËÅÔ') and
    StatusContains(Wm, 'NarSize'));
  Check('Ð¦ÄÍ¦ÎÅÎÉÊ NarSize ÎÅ ÓÔ×ÏÒÉ× ËÁÔÁÌÏÇ ÐÁËÅÔÁ',
    not DirectoryExists(IncludeTrailingPathDelimiter(BadSizeRoot) + PackageId));

  WriteLn;
  WriteLn('Checks: ', Checks, ', failures: ', Failures);
  if Failures > 0 then
    Halt(1);
end.
