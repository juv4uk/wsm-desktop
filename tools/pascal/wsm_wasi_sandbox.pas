{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Пісочниця шляхів для WASI-хоста (#1659).

  Чужа програма бачить лише теку, видану карткою. Усе, що веде за неї,
  відмовляє ДО відкриття файлу - не після.

  Відмова вважається за:
    - абсолютний шлях ("/etc/passwd");
    - будь-який ".." у запиті;
    - шлях, що після нормалізації виходить за корінь;
    - порожній шлях або корінь-не-тека.

  Посилання не розв'язуємо: якщо компонент - символьне посилання,
  відмовляємо. Краще відмова, ніж тихе розкриття цілі. }

unit wsm_wasi_sandbox;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

type
  TSandboxResult = (sbOk, sbEmptyPath, sbAbsolute, sbDotDot, sbEscapes,
                    sbRootMissing, sbSymlink);

{ Розв'язує Requested відносно Root. True лише якщо результат
  гарантовано всередині Root. Resolved - без завершального слеша,
  з нормалізованими "." та подвійними слешами. }
function ResolveInRoot(const Root, Requested: string;
  var Resolved: string; var Why: TSandboxResult): Boolean;

function SandboxReasonName(R: TSandboxResult): string;

implementation

uses
  SysUtils
  {$ifndef WSM_WASI}
  , BaseUnix
  {$endif}
  ;

function SandboxReasonName(R: TSandboxResult): string;
begin
  case R of
    sbOk: SandboxReasonName := 'ok';
    sbEmptyPath: SandboxReasonName := 'порожній шлях';
    sbAbsolute: SandboxReasonName := 'абсолютний шлях';
    sbDotDot: SandboxReasonName := 'містить ..';
    sbEscapes: SandboxReasonName := 'виходить за корінь';
    sbRootMissing: SandboxReasonName := 'корінь не є текою';
    sbSymlink: SandboxReasonName := 'символьне посилання';
  end;
end;

function IsSymlink(const Path: string): Boolean;
{$ifdef WSM_WASI}
begin
  { У WASI без path_symlink посилань немає взагалі, тому й перевіряти
    нічого. Модуль потрапляє в цю збірку через vy_wasi, а BaseUnix
    там недоступний. }
  IsSymlink := False;
end;
{$else}
var
  St: Stat;
begin
  SandboxReasonName := False;
  if fpLStat(Path, St) = 0 then
    SandboxReasonName := (St.st_mode and S_IFMT) = S_IFLNK;
end;
{$endif}

function ResolveInRoot(const Root, Requested: string;
  var Resolved: string; var Why: TSandboxResult): Boolean;
var
  Parts: TStringArray;
  I: LongInt;
  Acc: string;
begin
  Resolved := '';
  Why := sbOk;
  ResolveInRoot := False;

  if Requested = '' then
  begin
    Why := sbEmptyPath;
    Exit;
  end;
  if not DirectoryExists(Root) then
  begin
    Why := sbRootMissing;
    Exit;
  end;

  { Абсолютний шлях - відмова одразу, ще до нормалізації. }
  if (Requested[1] = '/') or ((Length(Requested) > 1) and
     (Requested[2] = ':')) then
  begin
    Why := sbAbsolute;
    Exit;
  end;

  Parts := Requested.Split(['/']);
  Acc := IncludeTrailingPathDelimiter(ExpandFileName(Root));

  for I := 0 to High(Parts) do
  begin
    if (Parts[I] = '') or (Parts[I] = '.') then Continue;
    if Parts[I] = '..' then
    begin
      Why := sbDotDot;
      Exit;
    end;
    Acc := Acc + Parts[I];
    if IsSymlink(Acc) then
    begin
      Why := sbSymlink;
      Exit;
    end;
    Acc := Acc + '/';
  end;

  Acc := ExcludeTrailingPathDelimiter(Acc);
  { Остання перевірка: результат справді під коренем. }
  if Pos(IncludeTrailingPathDelimiter(ExpandFileName(Root)), Acc + '/') <> 1 then
  begin
    Why := sbEscapes;
    Exit;
  end;

  Resolved := Acc;
  ResolveInRoot := True;
end;

end.
