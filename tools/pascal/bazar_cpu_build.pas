{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Вибір CPU/FPU цілей FPC для локальної збірки Bazar.

  Не вгадуємо назви -Cp/-Op/-Cf: вони мають бути присутні у фактичному
  виводі fpc -ic та fpc -if. FPC 3.3.1 має стандартні X86-64-V1..V4;
  FPC 3.2.x використовує старі назви ATHLON64/COREI/COREAVX2.
}
{$mode objfpc}{$H+}

unit bazar_cpu_build;

interface

uses
  SysUtils;

type
  TFpcBuildProfile = record
    HardwareLevel: Byte;
    CpuTarget: string;          { -Cp }
    OptimizationTarget: string; { -Op }
    FpuTarget: string;          { -Cf }
  end;

{ Списки параметрів беруться безпосередньо з fpc -ic та fpc -if.
  Повертає False, коли цей компілятор не може довести профіль для рівня. }
function SelectFpcBuildProfile(const CpuOptions, FpuOptions: string;
  HardwareLevel: Byte; out Profile: TFpcBuildProfile;
  out ErrorText: string): Boolean;

{ Cache key містить package stem, повний source SHA-256, версію FPC,
  апаратний рівень та усі три фактичні цілі компілятора. }
function IsSafeVersion(const S: string): Boolean;
var
  I: Integer;
begin
  Result := (S <> '') and (Length(S) <= 32);
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['a'..'z', 'A'..'Z', '0'..'9', '-', '_', '.']) then
      Exit(False);
end;

function FpcBuildCacheKey(const PackageStem, SourceHash, FpcVersion: string;
  const Profile: TFpcBuildProfile): string;

implementation

uses
  bazar_sha256;

function IsTokenChar(C: Char): Boolean;
begin
  Result := (C in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_']);
end;

function TokenIsOption(const Token, Wanted: string): Boolean;
var
  T: string;
begin
  T := UpperCase(Token);
  { Приймаємо і чисті назви з fpc -i, і форми -CpNAME/-CfNAME/-OpNAME. }
  if (Copy(T, 1, 3) = '-CP') or (Copy(T, 1, 3) = '-CF') or
     (Copy(T, 1, 3) = '-OP') then
    Delete(T, 1, 3);
  Result := T = UpperCase(Wanted);
end;

function OptionListed(const Output, Wanted: string): Boolean;
var
  I, StartAt: Integer;
  Token: string;
begin
  Result := False;
  Token := '';
  StartAt := 1;
  for I := 1 to Length(Output) + 1 do
  begin
    if (I <= Length(Output)) and IsTokenChar(Output[I]) then
      Token := Token + Output[I]
    else if Token <> '' then
    begin
      if TokenIsOption(Token, Wanted) then
        Exit(True);
      Token := '';
    end;
  end;
end;

function ProfileTargets(const CpuOptions, FpuOptions: string;
  HardwareLevel: Byte; const CpuName, FpuName: string;
  out Profile: TFpcBuildProfile): Boolean;
begin
  Result := OptionListed(CpuOptions, CpuName) and
            OptionListed(FpuOptions, FpuName);
  if not Result then
    Exit;
  Profile.HardwareLevel := HardwareLevel;
  Profile.CpuTarget := CpuName;
  Profile.OptimizationTarget := CpuName;
  Profile.FpuTarget := FpuName;
end;

function SelectFpcBuildProfile(const CpuOptions, FpuOptions: string;
  HardwareLevel: Byte; out Profile: TFpcBuildProfile;
  out ErrorText: string): Boolean;
var
  StandardName, LegacyCpu, LegacyFpu: string;
begin
  FillChar(Profile, SizeOf(Profile), 0);
  ErrorText := '';
  Result := False;
  if (HardwareLevel < 1) or (HardwareLevel > 4) then
  begin
    ErrorText := 'апаратний рівень має бути v1..v4';
    Exit;
  end;

  StandardName := 'X86-64-V' + IntToStr(HardwareLevel);
  if ProfileTargets(CpuOptions, FpuOptions, HardwareLevel,
    StandardName, StandardName, Profile) then
    Exit(True);

  { Сумісні назви старого x86_64 backend FPC 3.2.x.
    Їхня наявність все одно перевіряється по -ic/-if поточного компілятора. }
  case HardwareLevel of
    1:
      begin
        LegacyCpu := 'ATHLON64';
        LegacyFpu := 'SSE64';
      end;
    2:
      begin
        LegacyCpu := 'COREI';
        LegacyFpu := 'SSE42';
      end;
    3:
      begin
        LegacyCpu := 'COREAVX2';
        LegacyFpu := 'AVX2';
      end;
  else
    begin
      ErrorText := 'цей FPC не надає підтверджену x86-64-v4 ціль; ' +
        'потрібна пара X86-64-V4 у fpc -ic та fpc -if';
      Exit;
    end;
  end;

  if ProfileTargets(CpuOptions, FpuOptions, HardwareLevel,
    LegacyCpu, LegacyFpu, Profile) then
    Exit(True);

  ErrorText := 'FPC не має підтвердженої пари -Cp/-Op/-Cf для v' +
    IntToStr(HardwareLevel) + '; перевірте fpc -ic та fpc -if';
end;

function IsSafeStem(const S: string): Boolean;
var
  I: Integer;
begin
  Result := (S <> '') and (Length(S) <= 127) and (S[1] <> '.');
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '+', '-']) then
      Exit(False);
end;

function IsHexDigest(const S: string): Boolean;
var
  I: Integer;
begin
  Result := Length(S) = 64;
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not (UpCase(S[I]) in ['0'..'9', 'A'..'F']) then
      Exit(False);
end;

function IsSafeAtom(const S: string): Boolean;
var
  I: Integer;
begin
  Result := (S <> '') and (Length(S) <= 32);
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['a'..'z', 'A'..'Z', '0'..'9', '-', '_']) then
      Exit(False);
end;

function FpcBuildCacheKey(const PackageStem, SourceHash, FpcVersion: string;
  const Profile: TFpcBuildProfile): string;
var
  Material, Digest: string;
begin
  if not IsSafeStem(PackageStem) then
    raise Exception.Create('недопустиме ім''я пакета для cache key');
  if not IsHexDigest(SourceHash) then
    raise Exception.Create('source SHA-256 має містити рівно 64 hex-літери');
  if not IsSafeVersion(FpcVersion) then
    raise Exception.Create('недопустима версія FPC для cache key');
  if (Profile.HardwareLevel < 1) or (Profile.HardwareLevel > 4) then
    raise Exception.Create('недопустимий апаратний рівень у build profile');
  if not IsSafeAtom(Profile.CpuTarget) or
     not IsSafeAtom(Profile.OptimizationTarget) or
     not IsSafeAtom(Profile.FpuTarget) then
    raise Exception.Create('недопустима ціль компілятора у build profile');

  Material := 'bazar-fpc-build-v1' + #10 +
    PackageStem + #10 +
    LowerCase(SourceHash) + #10 +
    FpcVersion + #10 +
    'v' + IntToStr(Profile.HardwareLevel) + #10 +
    Profile.CpuTarget + #10 +
    Profile.OptimizationTarget + #10 +
    Profile.FpuTarget + #10 +
    '-Mobjfpc -Sh -O2';
  Digest := Sha256String(Material);
  Result := 'v' + IntToStr(Profile.HardwareLevel) + '-' + Digest;
end;

end.
