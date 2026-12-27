{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Хостова реалізація шару vy_os: Linux, звичайна збірка, тести.

  Тут можна SysUtils - це не ядро. Заборона на SysUtils стосується
  vy_os_kernel.pas, і саме тому обидві реалізації розведені по різних
  юнітах: інакше одне $IFDEF всередині спільного файлу зробило б
  неможливим перевірити, що ядрова гілка не тягне SysUtils.

  Імена з префіксом Impl, щоб не зіткнутись із SysUtils у тому самому
  `uses`.
}

unit vy_os_host;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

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
function ImplFormat(const Fmt: string; const Args: array of string): string;
function ImplStrToIntDef(const S: string; Def: LongInt): LongInt;
function ImplIntToHex(Value: LongInt; Digits: LongInt): string;


procedure ImplSetClockHook(H: TOsClockHook);
function ImplClockNow(var Y, Mo, D, H, Mi, S: LongInt): Boolean;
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
  var Rec: TOsSearchRec): TOsResult;
function ImplFindNext(var Rec: TOsSearchRec): TOsResult;
procedure ImplFindClose(var Rec: TOsSearchRec);


function ImplRenameFile(const Src, Dst: string): TOsResult;

function ImplFileOpen(var H: File; const Path: string; var Size: Int64): TOsResult;
function ImplFileReadAll(var H: File; Size: Int64; var Data: string): TOsResult;
function ImplFileReadUpTo(var H: File; Size, Max: Int64; var Data: string): TOsResult;
procedure ImplFileClose(var H: File);


implementation

uses
  SysUtils;


var
  ClockHook: TOsClockHook = nil;

function ImplIntToStr(Value: LongInt): string;
begin
  ImplIntToStr := SysUtils.IntToStr(Value);
end;

function ImplIntToStr64(Value: Int64): string;
begin
  ImplIntToStr64 := SysUtils.IntToStr(Value);
end;

function ImplTrim(const S: string): string;
begin
  ImplTrim := SysUtils.Trim(S);
end;

function ImplTrimLeft(const S: string): string;
begin
  ImplTrimLeft := SysUtils.TrimLeft(S);
end;

function ImplTrimRight(const S: string): string;
begin
  ImplTrimRight := SysUtils.TrimRight(S);
end;

function ImplLowerCase(const S: string): string;
begin
  ImplLowerCase := SysUtils.LowerCase(S);
end;

function ImplUpperCase(const S: string): string;
begin
  ImplUpperCase := SysUtils.UpperCase(S);
end;

{ Не делегує SysUtils.Format навмисно: SysUtils кидає виняток на
  невідомому специфікаторі, а контракт шару - лишити його видимим у
  виводі. Дві реалізації мусять поводитись однаково, інакше шар не
  шар, а два різні шари зі спільним ім'ям. Тому алгоритм той самий, що
  в ядровій версії. }
{ Дописати рівно один БАЙТ. Fmt - UTF-8, і конкатенація Result + Char
  перекодовує байт $D0 у два байти C3 90, тобто псує кожну кириличну
  літеру: 'Вікно: %s.' перетворювалось на сміття ще до підстановки. }
procedure AppendByte(var S: string; B: Byte);
var
  N: LongInt;
begin
  N := Length(S);
  SetLength(S, N + 1);
  S[N + 1] := AnsiChar(B);
end;

function ImplFormat(const Fmt: string; const Args: array of string): string;
var
  I, A: LongInt;
  C: Char;
begin
  ImplFormat := '';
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
        ImplFormat := ImplFormat + '%'
      else if (C = 's') or (C = 'd') then
      begin
        { Аргумент - уже готовий рядок: число виклик переказує через
          ImplIntToStr64. Раніше тут були гілки за VType (vtAnsiString,
          vtUnicodeString, vtWideString, vtString, vtPChar, vtChar,
          vtInteger, vtInt64, vtQWord) - їх дав FPC `array of const`. }
        if A <= High(Args) then
        begin
          ImplFormat := ImplFormat + Args[A];
          Inc(A);
        end
        else
          ImplFormat := ImplFormat + '%' + C;
      end
      else
        ImplFormat := ImplFormat + '%' + C;
    end
    else
      AppendByte(ImplFormat, Ord(C));
    Inc(I);
  end;
end;

function ImplStrToIntDef(const S: string; Def: LongInt): LongInt;
begin
  ImplStrToIntDef := SysUtils.StrToIntDef(S, Def);
end;

function ImplTicks: Int64;
begin
  ImplTicks := SysUtils.GetTickCount64;
end;

function ImplTicksResult: TOsResult;
begin
  ImplTicksResult := osOk;
end;

procedure ImplSleep(Ms: LongInt);
begin
  SysUtils.Sleep(Ms);
end;

function ImplFileExists(const Path: string): TOsResult;
begin
  if SysUtils.FileExists(Path) then
    ImplFileExists := osOk
  else
    ImplFileExists := osNotFound;
end;

function ImplDirExists(const Path: string): TOsResult;
begin
  if SysUtils.DirectoryExists(Path) then
    ImplDirExists := osOk
  else
    ImplDirExists := osNotFound;
end;

function ImplDeleteFile(const Path: string): TOsResult;
begin
  if not SysUtils.FileExists(Path) then
    begin ImplDeleteFile := osNotFound; Exit; end;
  if SysUtils.DeleteFile(Path) then
    ImplDeleteFile := osOk
  else
    ImplDeleteFile := osFailed;
end;

function ImplForceDirs(const Path: string): TOsResult;
begin
  if Path = '' then
    begin ImplForceDirs := osFailed; Exit; end;
  if SysUtils.DirectoryExists(Path) then
    begin ImplForceDirs := osOk; Exit; end;
  if SysUtils.ForceDirectories(Path) then
    ImplForceDirs := osOk
  else
    ImplForceDirs := osFailed;
end;

function ImplFileOpen(var H: File; const Path: string; var Size: Int64): TOsResult;
begin
  Size := 0;
  if not SysUtils.FileExists(Path) then
    begin ImplFileOpen := osNotFound; Exit; end;
  Assign(H, Path);
  {$I-}
  Reset(H, 1);
  {$I+}
  if IOResult <> 0 then
    begin ImplFileOpen := osFailed; Exit; end;
  Size := FileSize(H);
  ImplFileOpen := osOk;
end;

function ImplFileReadAll(var H: File; Size: Int64; var Data: string): TOsResult;
var
  N: LongInt;
begin
  Data := '';
  if Size <= 0 then
    begin ImplFileReadAll := osOk; Exit; end;
  if Size > High(LongInt) then
    begin ImplFileReadAll := osFailed; Exit; end;
  SetLength(Data, Size);
  { Читання мусить бути повторюваним: без перемотування другий
    виклик читав би з місця, де спинився перший. }
  {$I-}
  Seek(H, 0);
  BlockRead(H, Data[1], Size, N);
  {$I+}
  if IOResult <> 0 then
  begin
    Data := '';
    ImplFileReadAll := osFailed; Exit;
  end;
  if N <> Size then
    SetLength(Data, N);
  ImplFileReadAll := osOk;
end;

procedure ImplFileClose(var H: File);
begin
  {$I-}
  Close(H);
  {$I+}
  { IOResult треба зняти, інакше він вплине на наступну перевірку
    помилки в тому самому потоці. }
  IOResult;
end;

function ImplRenameFile(const Src, Dst: string): TOsResult;
begin
  if not SysUtils.FileExists(Src) then
    begin ImplRenameFile := osNotFound; Exit; end;
  if SysUtils.RenameFile(Src, Dst) then
    ImplRenameFile := osOk
  else
    ImplRenameFile := osFailed;
end;

function ImplFileReadUpTo(var H: File; Size, Max: Int64; var Data: string): TOsResult;
var
  Want: Int64;
  N: LongInt;
begin
  Data := '';
  if Size <= 0 then
    begin ImplFileReadUpTo := osOk; Exit; end;
  { Want мусить бути Int64: Max приходить як High(Int64), і присвоєння
    його LongInt-у дало б -1, тобто "прочитати нуль байтів". Це вже
    ловилось тестом ReadUpTo(over size). }
  Want := Max;
  if Want > Size then
    Want := Size;
  if Want <= 0 then
    begin ImplFileReadUpTo := osOk; Exit; end;
  SetLength(Data, Want);
  { Читання мусить бути повторюваним: без перемотування другий
    виклик читав би з місця, де спинився перший. }
  {$I-}
  Seek(H, 0);
  BlockRead(H, Data[1], LongInt(Want), N);
  {$I+}
  if IOResult <> 0 then
  begin
    Data := '';
    ImplFileReadUpTo := osFailed; Exit;
  end;
  if N <> Want then
    SetLength(Data, N);
  ImplFileReadUpTo := osOk;
end;

function ImplExtractFileName(const Path: string): string;
var
  I: LongInt;
begin
  for I := Length(Path) downto 1 do
    if (Path[I] = '/') or (Path[I] = '\') then
      begin ImplExtractFileName := Copy(Path, I + 1, Length(Path) - I); Exit; end;
  ImplExtractFileName := Path;
end;

function ImplExtractFileDir(const Path: string): string;
var
  I: LongInt;
begin
  ImplExtractFileDir := '';
  for I := Length(Path) downto 1 do
    if (Path[I] = '/') or (Path[I] = '\') then
    begin
      ImplExtractFileDir := Copy(Path, 1, I - 1);
      Exit;
    end;
end;

{ --- обхід теки --- }

{ SysUtils веде пошук у своєму TSearchRec, і його не можна покласти в
  спільний тип: він тягне SysUtils у ядро. Тому хост тримає невеликий
  пул своїх записів, а TOsSearchRec.Handle - це індекс у пулі.

  Чотири одночасні пошуки - не довільне число: vy_sysinfo відкриває
  один, vy_realfs один, і більше ніде не потрібно. Хто спробує п'ятий,
  отримає osFailed, а не тихо зіпсований перший. }
const
  OsFindSlots = 4;

var
  FindRecs: array[0..OsFindSlots - 1] of TSearchRec;
  FindUsed: array[0..OsFindSlots - 1] of Boolean;

function ImplFindFirst(const Pattern: string; Attr: LongInt;
  var Rec: TOsSearchRec): TOsResult;
var
  I, R: LongInt;
begin
  Rec.Name := '';
  Rec.Size := 0;
  Rec.Attr := 0;
  Rec.Handle := -1;
  for I := 0 to OsFindSlots - 1 do
    if not FindUsed[I] then
    begin
      R := SysUtils.FindFirst(Pattern, Attr, FindRecs[I]);
      if R <> 0 then
        begin ImplFindFirst := osNotFound; Exit; end;
      FindUsed[I] := True;
      Rec.Name := FindRecs[I].Name;
      Rec.Size := FindRecs[I].Size;
      Rec.Attr := FindRecs[I].Attr;
      Rec.Handle := I;
      ImplFindFirst := osOk; Exit;
    end;
  ImplFindFirst := osFailed;
end;

function ImplFindNext(var Rec: TOsSearchRec): TOsResult;
var
  R: LongInt;
begin
  if (Rec.Handle < 0) or (Rec.Handle >= OsFindSlots) or
     (not FindUsed[Rec.Handle]) then
    begin ImplFindNext := osFailed; Exit; end;
  R := SysUtils.FindNext(FindRecs[Rec.Handle]);
  if R <> 0 then
    begin ImplFindNext := osNotFound; Exit; end;
  Rec.Name := FindRecs[Rec.Handle].Name;
  Rec.Size := FindRecs[Rec.Handle].Size;
  Rec.Attr := FindRecs[Rec.Handle].Attr;
  ImplFindNext := osOk;
end;

procedure ImplFindClose(var Rec: TOsSearchRec);
begin
  if (Rec.Handle >= 0) and (Rec.Handle < OsFindSlots) and
     FindUsed[Rec.Handle] then
  begin
    SysUtils.FindClose(FindRecs[Rec.Handle]);
    FindUsed[Rec.Handle] := False;
  end;
  Rec.Handle := -1;
end;

function ImplIntToHex(Value: LongInt; Digits: LongInt): string;
begin
  ImplIntToHex := SysUtils.IntToHex(Value, Digits);
end;

function ImplGetEnv(const Name: string): string;
begin
  ImplGetEnv := SysUtils.GetEnvironmentVariable(Name);
end;

function ImplIncludeTrailingPathDelimiter(const Path: string): string;
begin
  if Path = '' then
    begin ImplIncludeTrailingPathDelimiter := ''; Exit; end;
  if (Path[Length(Path)] = '/') or (Path[Length(Path)] = '\\') then
    ImplIncludeTrailingPathDelimiter := Path
  else
    ImplIncludeTrailingPathDelimiter := Path + '/';
end;

procedure ImplSetClockHook(H: TOsClockHook);
begin
  { Хостові хук не потрібен: у нього є системний час. Але якщо його
    поставили - поважаємо, бо так роблять перевірки зі сталим часом. }
  ClockHook := H;
end;

function ImplClockNow(var Y, Mo, D, H, Mi, S: LongInt): Boolean;
var
  YY, MM, DD, HH, NN, SS, MS: Word;
begin
  if Assigned(ClockHook) then
    begin ImplClockNow := ClockHook(Y, Mo, D, H, Mi, S); Exit; end;
  DecodeDate(SysUtils.Now, YY, MM, DD);
  DecodeTime(SysUtils.Now, HH, NN, SS, MS);
  Y := YY; Mo := MM; D := DD; H := HH; Mi := NN; S := SS;
  ImplClockNow := True;
end;

end.
