{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Повний host -> Bazar -> в╕кно шлях для справжнього NAR ╕ сус╕днього narinfo. }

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
  OldCodePage: Word;
begin
  OldCodePage := DefaultSystemCodePage;
  SetMultiByteConversionCodePage(21866);
  try
    U := UnicodeString(S);
    Back := TKoi8UString(U);
    if Length(Back) <> Length(S) then
      Halt(2);
    for I := 1 to Length(S) do
      if Back[I] <> S[I] then
        Halt(2);
    Result := UTF8Encode(U);
  finally
    SetMultiByteConversionCodePage(OldCodePage);
  end;
end;

{ The UI keeps host-side titles/statuses as UTF-8; compare their bytes without
  allowing FPC's codepage-aware string operators to transcode either side. }
function SameBytes(const A, B: RawByteString): Boolean;
var
  I: SizeInt;
begin
  Result := False;
  if Length(A) <> Length(B) then
    Exit;
  for I := 1 to Length(A) do
    if A[I] <> B[I] then
      Exit;
  Result := True;
end;

function ContainsBytes(const Haystack, Needle: RawByteString): Boolean;
var
  I, J: SizeInt;
  Match: Boolean;
begin
  if Needle = '' then
    Exit(True);
  if Length(Needle) > Length(Haystack) then
    Exit(False);
  for I := 1 to Length(Haystack) - Length(Needle) + 1 do
  begin
    Match := True;
    for J := 1 to Length(Needle) do
      if Haystack[I + J - 1] <> Needle[J] then
      begin
        Match := False;
        Break;
      end;
    if Match then
      Exit(True);
  end;
  Result := False;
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
       SameBytes(RawByteString(AWindow.Win[I].Title),
         RawByteString(Koi8UToUTF8(TKoi8UString('Менеджер пакет╕в Bazar')))) then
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
    (ContainsBytes(RawByteString(D^.Ctl[13].Text),
                   RawByteString(Koi8UToUTF8(Needle))) or
      ContainsBytes(RawByteString(D^.Ctl[14].Text),
                    RawByteString(Koi8UToUTF8(Needle))));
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
  WriteLn('Checks: ', Checks, ', failures: ', Failures);
  if Failures > 0 then
    Halt(1);
end.
