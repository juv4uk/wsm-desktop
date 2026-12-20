{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Ядрова реал╕зац╕я шару vy_os: без SysUtils ╕ без Classes.

  Коли цей файл збира╓ться: лише п╕д $IFDEF WSM_KERNEL у vy_os.
  Дефайн ставить kernel/build-uefi-image.sh (рядок 29) - тобто файл
  входить в образ ядра. Але довго НЕ входив у св╕док
  ui/tests/vy_kernel_dependency_compile.lpr: той збирався без
  -dWSM_KERNEL, тобто перев╕ряв хазову г╕лку vy_os, а не ту, що в образ╕.

  Правило цього файлу просте: у `uses` не може бути н╕чого, кр╕м System.
  Якщо колись знадобиться щось ╕нше - це означа╓, що шар прот╕к, ╕
  правити треба API, а не тягнути юн╕т.

  Що вже працю╓ тут: перетворення чисел, обр╕зання проб╕л╕в, рег╕стр
  (лише ASCII - кирилиця потребу╓ таблиц╕, ╖╖ ще нема╓), Format для
  %d ╕ %s.

  Що НЕ працю╓ й каже про це вголос: час ╕ файли. Це не "заглушки, як╕
  колись допишемо" - вони повертають osNotSupported, щоб споживач не
  отримав нуль ╕ не вир╕шив, що все гаразд. Час приходить ╕з K1
  (#1324), файли - з K5 (#1328).
}

unit vy_os_kernel;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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
function ImplStrToIntDef(const S: string; Def: LongInt): LongInt;
function ImplIntToHex(Value: LongInt; Digits: LongInt): string;



procedure ImplSetClockHook(H: TOsClockHook);
function ImplClockNow(out Y, Mo, D, H, Mi, S: LongInt): Boolean;
function ImplTicks: Int64;
function ImplTicksResult: TOsResult;
procedure ImplSleep(Ms: LongInt);

function ImplFileExists(const Path: string): TOsResult;
function ImplDirExists(const Path: string): TOsResult;
function ImplDeleteFile(const Path: string): TOsResult;
function ImplForceDirs(const Path: string): TOsResult;
function ImplExtractFileDir(const Path: string): string;
function ImplExtractFileName(const Path: string): string;
function ImplGetEnv(const Name: string): string;
function ImplIncludeTrailingPathDelimiter(const Path: string): string;
function ImplFindFirst(const Pattern: string; Attr: LongInt;
  out Rec: TOsSearchRec): TOsResult;
function ImplFindNext(var Rec: TOsSearchRec): TOsResult;
procedure ImplFindClose(var Rec: TOsSearchRec);


function ImplRenameFile(const Src, Dst: string): TOsResult;

function ImplFileOpen(var H: File; const Path: string; out Size: Int64): TOsResult;
function ImplFileReadAll(var H: File; Size: Int64; out Data: string): TOsResult;
function ImplFileReadUpTo(var H: File; Size, Max: Int64; out Data: string): TOsResult;
procedure ImplFileClose(var H: File);


implementation

var
  ClockHook: TOsClockHook = nil;

function IsSpace(C: Char): Boolean;
begin
  Result := (C = ' ') or (C = #9) or (C = #10) or (C = #13);
end;

function ImplIntToStr64(Value: Int64): string;
var
  Buf: array[0..23] of Char;
  N, I: LongInt;
  Neg: Boolean;
  U: QWord;
begin
  if Value < 0 then
  begin
    Neg := True;
    U := QWord(-(Value + 1)) + 1;   { -Low(Int64) не переповню╓ }
  end
  else
  begin
    Neg := False;
    U := QWord(Value);
  end;

  N := 0;
  repeat
    Buf[N] := Chr(Ord('0') + LongInt(U mod 10));
    U := U div 10;
    Inc(N);
  until U = 0;
  if Neg then
  begin
    Buf[N] := '-';
    Inc(N);
  end;

  SetLength(Result, N);
  for I := 0 to N - 1 do
    Result[I + 1] := Buf[N - 1 - I];
end;

function ImplIntToStr(Value: LongInt): string;
begin
  Result := ImplIntToStr64(Value);
end;

function ImplTrimLeft(const S: string): string;
var
  I: LongInt;
begin
  I := 1;
  while (I <= Length(S)) and IsSpace(S[I]) do
    Inc(I);
  Result := Copy(S, I, Length(S) - I + 1);
end;

function ImplTrimRight(const S: string): string;
var
  N: LongInt;
begin
  N := Length(S);
  while (N >= 1) and IsSpace(S[N]) do
    Dec(N);
  Result := Copy(S, 1, N);
end;

function ImplTrim(const S: string): string;
begin
  Result := ImplTrimLeft(ImplTrimRight(S));
end;

{ Лише ASCII. Кирилиця потребу╓ таблиц╕ в╕дпов╕дност╕, ╕ робити
  вигляд, що вона тут ╓, не можна: мовчазно неправильний рег╕стр
  г╕рший за в╕дсутн╕й. }
function ImplLowerCase(const S: string): string;
var
  I: LongInt;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if (Result[I] >= 'A') and (Result[I] <= 'Z') then
      Result[I] := Chr(Ord(Result[I]) + 32);
end;

function ImplUpperCase(const S: string): string;
var
  I: LongInt;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if (Result[I] >= 'a') and (Result[I] <= 'z') then
      Result[I] := Chr(Ord(Result[I]) - 32);
end;

function ImplFormat(const Fmt: string; const Args: array of const): string;
var
  I, A: LongInt;
  C: Char;
begin
  Result := '';
  A := 0;
  I := 1;
  while I <= Length(Fmt) do
  begin
    C := Fmt[I];
    if (C = '%') and (I < Length(Fmt)) then
    begin
      Inc(I);
      C := Fmt[I];
      if C = '%' then
        Result := Result + '%'
      else if C = 's' then
      begin
        if A <= High(Args) then
        begin
          if Args[A].VType = vtAnsiString then
            Result := Result + AnsiString(Args[A].VAnsiString)
          else if Args[A].VType = vtString then
            Result := Result + AnsiString(Args[A].VString^)
          else if Args[A].VType = vtPChar then
            Result := Result + AnsiString(Args[A].VPChar)
          else if Args[A].VType = vtChar then
            Result := Result + Args[A].VChar;
          Inc(A);
        end
        else
          Result := Result + '%s';   { аргумент╕в менше - лиша╓мо видимим }
      end
      else if C = 'd' then
      begin
        if A <= High(Args) then
        begin
          if Args[A].VType = vtInteger then
            Result := Result + ImplIntToStr64(Args[A].VInteger)
          else if Args[A].VType = vtInt64 then
            Result := Result + ImplIntToStr64(Args[A].VInt64^)
          else if Args[A].VType = vtQWord then
            Result := Result + ImplIntToStr64(Int64(Args[A].VQWord^));
          Inc(A);
        end
        else
          Result := Result + '%d';
      end
      else
      begin
        { Нев╕домий специф╕катор лиша╓мо як ╓: помилка ма╓ бути
          видима у вивод╕, а не проковтнута. }
        Result := Result + '%' + C;
      end;
    end
    else
      Result := Result + C;
    Inc(I);
  end;
end;

function ImplTicks: Int64;
begin
  Result := 0;
end;

function ImplTicksResult: TOsResult;
begin
  Result := osNotSupported;   { час приходить ╕з K1, #1324 }
end;

procedure ImplSleep(Ms: LongInt);
begin
  { Н╕чого не робимо: у ядр╕ сон це оч╕кування переривання, ╕ воно
    з'явиться разом ╕з K1. Порожн╓ т╕ло тут чесн╕ше за зайняте
    оч╕кування, яке з'╖ло б процесор. }
end;

function ImplFileExists(const Path: string): TOsResult;
begin
  Result := osNotSupported;   { файли приходять ╕з K5, #1328 }
end;

function ImplDirExists(const Path: string): TOsResult;
begin
  Result := osNotSupported;
end;

function ImplDeleteFile(const Path: string): TOsResult;
begin
  Result := osNotSupported;
end;

function ImplForceDirs(const Path: string): TOsResult;
begin
  Result := osNotSupported;
end;

function ImplFileOpen(var H: File; const Path: string; out Size: Int64): TOsResult;
begin
  Size := 0;
  Result := osNotSupported;   { файли приходять ╕з K5, #1328 }
end;

function ImplFileReadAll(var H: File; Size: Int64; out Data: string): TOsResult;
begin
  Data := '';
  Result := osNotSupported;
end;

procedure ImplFileClose(var H: File);
begin
end;

function ImplRenameFile(const Src, Dst: string): TOsResult;
begin
  Result := osNotSupported;   { файли приходять ╕з K5, #1328 }
end;

function ImplFileReadUpTo(var H: File; Size, Max: Int64; out Data: string): TOsResult;
begin
  Data := '';
  Result := osNotSupported;
end;

function ImplStrToIntDef(const S: string; Def: LongInt): LongInt;
var
  I, Sign, Acc, D: LongInt;
  Digits: Boolean;
begin
  Result := Def;
  if S = '' then
    Exit;
  I := 1;
  Sign := 1;
  if S[1] = '-' then
  begin
    Sign := -1;
    Inc(I);
  end
  else if S[1] = '+' then
    Inc(I);
  if I > Length(S) then
    Exit;

  { Преф╕кс $ або 0x - ш╕стнадцяткове, як у StrToInt з SysUtils.
    Без цього код л╕тери "$41" не роз╕брався б у ядр╕, хоч на хост╕
    розбира╓ться: дв╕ реал╕зац╕╖ роз╕йшлися б. }
  if (S[I] = '$') or ((S[I] = '0') and (I < Length(S)) and
     ((S[I + 1] = 'x') or (S[I + 1] = 'X'))) then
  begin
    if S[I] = '$' then
      Inc(I)
    else
      Inc(I, 2);
    Acc := 0;
    Digits := False;
    while I <= Length(S) do
    begin
      if (S[I] >= '0') and (S[I] <= '9') then
        D := Ord(S[I]) - Ord('0')
      else if (S[I] >= 'A') and (S[I] <= 'F') then
        D := Ord(S[I]) - Ord('A') + 10
      else if (S[I] >= 'a') and (S[I] <= 'f') then
        D := Ord(S[I]) - Ord('a') + 10
      else
        Exit;
      if Acc > (High(LongInt) - D) div 16 then
        Exit;
      Acc := Acc * 16 + D;
      Digits := True;
      Inc(I);
    end;
    if not Digits then
      Exit;
    Result := Sign * Acc;
    Exit;
  end;
  Acc := 0;
  Digits := False;
  while I <= Length(S) do
  begin
    if (S[I] < '0') or (S[I] > '9') then
      Exit;                       { не число - поверта╓мо запас }
    { переповнення: Acc * 10 + d > High(LongInt) }
    if Acc > (High(LongInt) - (Ord(S[I]) - Ord('0'))) div 10 then
      Exit;
    Acc := Acc * 10 + (Ord(S[I]) - Ord('0'));
    Digits := True;
    Inc(I);
  end;
  if not Digits then
    Exit;
  Result := Sign * Acc;
end;

function ImplExtractFileName(const Path: string): string;
var
  I: LongInt;
begin
  for I := Length(Path) downto 1 do
    if (Path[I] = '/') or (Path[I] = '\') then
      Exit(Copy(Path, I + 1, Length(Path) - I));
  Result := Path;
end;

function ImplExtractFileDir(const Path: string): string;
var
  I: LongInt;
begin
  Result := '';
  for I := Length(Path) downto 1 do
    if (Path[I] = '/') or (Path[I] = '\') then
    begin
      Result := Copy(Path, 1, I - 1);
      Exit;
    end;
end;

function ImplFindFirst(const Pattern: string; Attr: LongInt;
  out Rec: TOsSearchRec): TOsResult;
begin
  Rec.Name := '';
  Rec.Size := 0;
  Rec.Attr := 0;
  Rec.Handle := -1;
  Result := osNotSupported;   { теки прийдуть ╕з K5, #1328 }
end;

function ImplFindNext(var Rec: TOsSearchRec): TOsResult;
begin
  Result := osNotSupported;
end;

procedure ImplFindClose(var Rec: TOsSearchRec);
begin
  Rec.Handle := -1;
end;

function ImplIntToHex(Value: LongInt; Digits: LongInt): string;
const
  HexDigits: array[0..15] of Char = '0123456789ABCDEF';
var
  Buf: array[0..15] of Char;
  N: LongInt;
  U: LongWord;
begin
  U := LongWord(Value);
  N := 0;
  repeat
    Buf[N] := HexDigits[U and $F];
    U := U shr 4;
    Inc(N);
  until (U = 0) and (N >= Digits);
  SetLength(Result, N);
  for N := 0 to Length(Result) - 1 do
    Result[N + 1] := Buf[Length(Result) - 1 - N];
end;

function ImplGetEnv(const Name: string): string;
begin
  { В ядр╕ оточення нема╓. Порожн╕й рядок - не помилка: той, хто
    пита╓, просто не отрима╓ п╕дказки ззовн╕. }
  Result := '';
end;

function ImplIncludeTrailingPathDelimiter(const Path: string): string;
begin
  if Path = '' then
    Exit('');
  if (Path[Length(Path)] = '/') or (Path[Length(Path)] = '\\') then
    Result := Path
  else
    Result := Path + '/';
end;

procedure ImplSetClockHook(H: TOsClockHook);
begin
  ClockHook := H;
end;

function ImplClockNow(out Y, Mo, D, H, Mi, S: LongInt): Boolean;
begin
  if Assigned(ClockHook) then
    Exit(ClockHook(Y, Mo, D, H, Mi, S));
  { Годинника ще не завели: ядро п╕дставить WsmRtcRead. Нул╕ тут чесн╕ш╕
    за вигадану дату. }
  Y := 0; Mo := 0; D := 0; H := 0; Mi := 0; S := 0;
  Result := False;
end;

end.
