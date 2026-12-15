{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Хостова реалізація шару vy_os: Linux, звичайна збірка, тести.

  Тут можна SysUtils — це не ядро. Заборона на SysUtils стосується
  vy_os_kernel.pas, і саме тому обидві реалізації розведені по різних
  юнітах: інакше одне {$IFDEF} всередині спільного файлу зробило б
  неможливим перевірити, що ядрова гілка не тягне SysUtils.

  Імена з префіксом Impl, щоб не зіткнутись із SysUtils у тому самому
  `uses`.
}

unit vy_os_host;

{$mode objfpc}{$H+}{$codepage UTF8}

interface

uses
  vy_os_types;

function ImplIntToStr(Value: LongInt): string;
function ImplIntToStr64(Value: Int64): string;
function ImplTrim(const S: string): string;
function ImplTrimLeft(const S: string): string;
function ImplTrimRight(const S: string): string;
function ImplLowerCase(const S: string): string;
function ImplUpperCase(const S: string): string;
function ImplFormat(const Fmt: string; const Args: array of const): string;

function ImplTicks: Int64;
function ImplTicksResult: TOsResult;
procedure ImplSleep(Ms: LongInt);

function ImplFileExists(const Path: string): TOsResult;
function ImplDirExists(const Path: string): TOsResult;
function ImplDeleteFile(const Path: string): TOsResult;
function ImplForceDirs(const Path: string): TOsResult;

implementation

uses
  SysUtils;

function ImplIntToStr(Value: LongInt): string;
begin
  Result := SysUtils.IntToStr(Value);
end;

function ImplIntToStr64(Value: Int64): string;
begin
  Result := SysUtils.IntToStr(Value);
end;

function ImplTrim(const S: string): string;
begin
  Result := SysUtils.Trim(S);
end;

function ImplTrimLeft(const S: string): string;
begin
  Result := SysUtils.TrimLeft(S);
end;

function ImplTrimRight(const S: string): string;
begin
  Result := SysUtils.TrimRight(S);
end;

function ImplLowerCase(const S: string): string;
begin
  Result := SysUtils.LowerCase(S);
end;

function ImplUpperCase(const S: string): string;
begin
  Result := SysUtils.UpperCase(S);
end;

function ImplFormat(const Fmt: string; const Args: array of const): string;
begin
  Result := SysUtils.Format(Fmt, Args);
end;

function ImplTicks: Int64;
begin
  Result := SysUtils.GetTickCount64;
end;

function ImplTicksResult: TOsResult;
begin
  Result := osOk;
end;

procedure ImplSleep(Ms: LongInt);
begin
  SysUtils.Sleep(Ms);
end;

function ImplFileExists(const Path: string): TOsResult;
begin
  if SysUtils.FileExists(Path) then
    Result := osOk
  else
    Result := osNotFound;
end;

function ImplDirExists(const Path: string): TOsResult;
begin
  if SysUtils.DirectoryExists(Path) then
    Result := osOk
  else
    Result := osNotFound;
end;

function ImplDeleteFile(const Path: string): TOsResult;
begin
  if not SysUtils.FileExists(Path) then
    Exit(osNotFound);
  if SysUtils.DeleteFile(Path) then
    Result := osOk
  else
    Result := osFailed;
end;

function ImplForceDirs(const Path: string): TOsResult;
begin
  if Path = '' then
    Exit(osFailed);
  if SysUtils.DirectoryExists(Path) then
    Exit(osOk);
  if SysUtils.ForceDirectories(Path) then
    Result := osOk
  else
    Result := osFailed;
end;

end.
