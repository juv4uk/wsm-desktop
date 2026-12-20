{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ П╕сочниця шлях╕в для WASI-хоста (#1659).

  Чужа програма бачить лише теку, видану карткою. Усе, що веде за не╖,
  в╕дмовля╓ ДО в╕дкриття файлу - не п╕сля.

  В╕дмова вважа╓ться за:
    - абсолютний шлях ("/etc/passwd");
    - будь-який ".." у запит╕;
    - шлях, що п╕сля нормал╕зац╕╖ виходить за кор╕нь;
    - порожн╕й шлях або кор╕нь-не-тека.

  Посилання не розв'язу╓мо: якщо компонент - символьне посилання,
  в╕дмовля╓мо. Краще в╕дмова, н╕ж тихе розкриття ц╕л╕. }

unit wsm_wasi_sandbox;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

type
  TSandboxResult = (sbOk, sbEmptyPath, sbAbsolute, sbDotDot, sbEscapes,
                    sbRootMissing, sbSymlink);

{ Розв'язу╓ Requested в╕дносно Root. True лише якщо результат
  гарантовано всередин╕ Root. Resolved - без завершального слеша,
  з нормал╕зованими "." та подв╕йними слешами. }
function ResolveInRoot(const Root, Requested: string;
  out Resolved: string; out Why: TSandboxResult): Boolean;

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
    sbOk: Result := 'ok';
    sbEmptyPath: Result := 'порожн╕й шлях';
    sbAbsolute: Result := 'абсолютний шлях';
    sbDotDot: Result := 'м╕стить ..';
    sbEscapes: Result := 'виходить за кор╕нь';
    sbRootMissing: Result := 'кор╕нь не ╓ текою';
    sbSymlink: Result := 'символьне посилання';
  end;
end;

function IsSymlink(const Path: string): Boolean;
{$ifdef WSM_WASI}
begin
  { У WASI без path_symlink посилань нема╓ взагал╕, тому й перев╕ряти
    н╕чого. Модуль потрапля╓ в цю зб╕рку через vy_wasi, а BaseUnix
    там недоступний. }
  Result := False;
end;
{$else}
var
  St: Stat;
begin
  Result := False;
  if fpLStat(Path, St) = 0 then
    Result := (St.st_mode and S_IFMT) = S_IFLNK;
end;
{$endif}

function ResolveInRoot(const Root, Requested: string;
  out Resolved: string; out Why: TSandboxResult): Boolean;
var
  Parts: TStringArray;
  I: LongInt;
  Acc: string;
begin
  Resolved := '';
  Why := sbOk;
  Result := False;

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

  { Абсолютний шлях - в╕дмова одразу, ще до нормал╕зац╕╖. }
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
  { Остання перев╕рка: результат справд╕ п╕д коренем. }
  if Pos(IncludeTrailingPathDelimiter(ExpandFileName(Root)), Acc + '/') <> 1 then
  begin
    Why := sbEscapes;
    Exit;
  end;

  Resolved := Acc;
  Result := True;
end;

end.
