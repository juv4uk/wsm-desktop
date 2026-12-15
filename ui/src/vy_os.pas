{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Вузький шар над системою (K3, #1326).

  Модулі ui/src звикли до SysUtils і Classes. У вільному середовищі
  їх немає, тому все, що справді потрібне, зібрано тут під іменами з
  префіксом Os. Префікс не косметика: коли в тому самому `uses`
  стоять і SysUtils, і vy_os, голе ім'я вибирає SysUtils — і шар
  непомітно перестає бути шаром.

  Обсяг узято не з голови, а з інвентаря docs/K3-DEPENDENCIES.md:
  поза System в ui/src лишається 16 імен, і 60% з них це OsIntToStr
  та OsTrim. Тут саме вони, а не «все, що може знадобитись».

  Дві реалізації, одна API:
    vy_os_host.pas    — Linux, тести, звичайна збірка;
    vy_os_kernel.pas  — ядро (K0-K2), без SysUtils.

  Вибір — дефініцією WSM_KERNEL, а не втіканням у модулі-споживачі.
}

unit vy_os;

{$mode objfpc}{$H+}{$codepage UTF8}

interface

uses
  vy_os_types;

const
  { Мінімальний набір специфікаторів: в ui/src уживаються лише ці два.
    Ширина й точність не підтримуються навмисно — їх ніхто не просив,
    а мовчазна підтримка «на всяк випадок» це те, від чого шар має
    захищати. }
  OsFormatMaxArgs = 8;

{ --- група 1: чисті перетворення, обидві реалізації ідентичні --- }

function OsIntToStr(Value: LongInt): string;
function OsIntToStr64(Value: Int64): string;
function OsTrim(const S: string): string;
function OsTrimLeft(const S: string): string;
function OsTrimRight(const S: string): string;
function OsLowerCase(const S: string): string;
function OsUpperCase(const S: string): string;

{ Підтримує лише %d і %s. На іншому специфікаторі лишає його як є,
  щоб помилка була видима у виводі, а не ковталась. }
function OsFormat(const Fmt: string; const Args: array of const): string;

{ --- група 2: час --- }

{ Мілісекунди від запуску. У ядрі — з PIT/TSC (K1, #1324).
  До того ядрова реалізація повертає 0 і ставить osNotSupported. }
function OsTicks: Int64;
function OsTicksResult: TOsResult;

procedure OsSleep(Ms: LongInt);

{ --- група 3: ресурси --- }

function OsFileExists(const Path: string): TOsResult;
function OsDirExists(const Path: string): TOsResult;
function OsDeleteFile(const Path: string): TOsResult;
function OsForceDirs(const Path: string): TOsResult;

{ Чи шар зібрано в ядровій конфігурації. Потрібно тестам, щоб вони
  могли пропустити те, чого в цій конфігурації немає, і сказати про це
  вголос, а не вдавати, що перевірили. }
function OsIsKernel: Boolean;

implementation

{$IFDEF WSM_KERNEL}
uses
  vy_os_kernel;
{$ELSE}
uses
  vy_os_host;
{$ENDIF}

function OsIntToStr(Value: LongInt): string;
begin
  Result := ImplIntToStr(Value);
end;

function OsIntToStr64(Value: Int64): string;
begin
  Result := ImplIntToStr64(Value);
end;

function OsTrim(const S: string): string;
begin
  Result := ImplTrim(S);
end;

function OsTrimLeft(const S: string): string;
begin
  Result := ImplTrimLeft(S);
end;

function OsTrimRight(const S: string): string;
begin
  Result := ImplTrimRight(S);
end;

function OsLowerCase(const S: string): string;
begin
  Result := ImplLowerCase(S);
end;

function OsUpperCase(const S: string): string;
begin
  Result := ImplUpperCase(S);
end;

function OsFormat(const Fmt: string; const Args: array of const): string;
begin
  Result := ImplFormat(Fmt, Args);
end;

function OsTicks: Int64;
begin
  Result := ImplTicks;
end;

function OsTicksResult: TOsResult;
begin
  Result := ImplTicksResult;
end;

procedure OsSleep(Ms: LongInt);
begin
  ImplSleep(Ms);
end;

function OsFileExists(const Path: string): TOsResult;
begin
  Result := ImplFileExists(Path);
end;

function OsDirExists(const Path: string): TOsResult;
begin
  Result := ImplDirExists(Path);
end;

function OsDeleteFile(const Path: string): TOsResult;
begin
  Result := ImplDeleteFile(Path);
end;

function OsForceDirs(const Path: string): TOsResult;
begin
  Result := ImplForceDirs(Path);
end;

function OsIsKernel: Boolean;
begin
{$IFDEF WSM_KERNEL}
  Result := True;
{$ELSE}
  Result := False;
{$ENDIF}
end;

end.
