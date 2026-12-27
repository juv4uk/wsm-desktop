{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Ядрова реалізація шару vy_os: без SysUtils і без Classes.

  Коли цей файл збирається: лише під $IFDEF WSM_KERNEL у vy_os.
  Дефайн ставить kernel/build-uefi-image.sh (рядок 29) - тобто файл
  входить в образ ядра. Але довго НЕ входив у свідок
  ui/tests/vy_kernel_dependency_compile.lpr: той збирався без
  -dWSM_KERNEL, тобто перевіряв хазову гілку vy_os, а не ту, що в образі.

  Правило цього файлу просте: у `uses` не може бути нічого, крім System.
  Якщо колись знадобиться щось інше - це означає, що шар протік, і
  правити треба API, а не тягнути юніт.

  Що вже працює тут: перетворення чисел, обрізання пробілів, регістр
  (лише ASCII - кирилиця потребує таблиці, її ще немає), Format для
  %d і %s.

  Що НЕ працює й каже про це вголос: час і файли. Це не "заглушки, які
  колись допишемо" - вони повертають osNotSupported, щоб споживач не
  отримав нуль і не вирішив, що все гаразд. Час приходить із K1
  (#1324), файли - з K5 (#1328).
}

unit vy_os_kernel;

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

const
  { Цифри шістнадцяткового запису. Раніше це була типізована стала-масив
    `array[0..15] of Char` усередині ImplIntToHex; Кісточка такий
    ініціалізатор не бере (ceTypeMismatch), а рядкова стала з індексом дає
    ті самі літери. }
  HexDigitsText = '0123456789ABCDEF';

var
  ClockHook: TOsClockHook = nil;

function IsSpace(C: Char): Boolean;
begin
  IsSpace := (C = ' ') or (C = #9) or (C = #10) or (C = #13);
end;

function ImplIntToStr64(Value: Int64): string;
var
  Buf: array[0..23] of Char;
  N, I: LongInt;
  Neg: Boolean;
  U: QWord;
  P: PChar;
begin
  if Value < 0 then
  begin
    Neg := True;
    U := QWord(-(Value + 1)) + 1;   { -Low(Int64) не переповнює }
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

  { Байти рядка пишемо через PChar: запис в елемент AnsiString Кісточка
    відмовляє (блок у пулі спільний), а PChar(ImplIntToStr64) після SetLength
    вказує на власний, щойно виділений блок. }
  SetLength(ImplIntToStr64, N);
  P := PChar(ImplIntToStr64);
  for I := 0 to N - 1 do
    P[I] := Buf[N - 1 - I];
end;

function ImplIntToStr(Value: LongInt): string;
begin
  ImplIntToStr := ImplIntToStr64(Value);
end;

function ImplTrimLeft(const S: string): string;
var
  I: LongInt;
begin
  I := 1;
  while (I <= Length(S)) and IsSpace(S[I]) do
    Inc(I);
  ImplTrimLeft := Copy(S, I, Length(S) - I + 1);
end;

function ImplTrimRight(const S: string): string;
var
  N: LongInt;
begin
  N := Length(S);
  while (N >= 1) and IsSpace(S[N]) do
    Dec(N);
  ImplTrimRight := Copy(S, 1, N);
end;

function ImplTrim(const S: string): string;
begin
  ImplTrim := ImplTrimLeft(ImplTrimRight(S));
end;

{ Лише ASCII. Кирилиця потребує таблиці відповідності, і робити
  вигляд, що вона тут є, не можна: мовчазно неправильний регістр
  гірший за відсутній. }
function ImplLowerCase(const S: string): string;
var
  I: LongInt;
  P: PChar;
begin
  { Copy, а не ImplLowerCase := S: у FPC присвоєння ділить блок (лічильник
    посилань), і запис через PChar зіпсував би S. Copy дає власний блок
    в обох компіляторах. }
  ImplLowerCase := Copy(S, 1, Length(S));
  P := PChar(ImplLowerCase);
  for I := 0 to Length(ImplLowerCase) - 1 do
    if (P[I] >= 'A') and (P[I] <= 'Z') then
      P[I] := Chr(Ord(P[I]) + 32);
end;

function ImplUpperCase(const S: string): string;
var
  I: LongInt;
  P: PChar;
begin
  ImplUpperCase := Copy(S, 1, Length(S));
  P := PChar(ImplUpperCase);
  for I := 0 to Length(ImplUpperCase) - 1 do
    if (P[I] >= 'a') and (P[I] <= 'z') then
      P[I] := Chr(Ord(P[I]) - 32);
end;

procedure AppendUtf8CodePoint(var Dest: string; CodePoint: LongInt);
var
  Bytes: array[0..3] of AnsiChar;
  Count, Start, I: LongInt;
  P: PChar;
begin
  if (CodePoint < 0) or (CodePoint > $10FFFF) or
     ((CodePoint >= $D800) and (CodePoint <= $DFFF)) then
    CodePoint := $FFFD;
  if CodePoint <= $7F then
  begin
    Count := 1;
    Bytes[0] := AnsiChar(CodePoint);
  end
  else if CodePoint <= $7FF then
  begin
    Count := 2;
    Bytes[0] := AnsiChar($C0 or (CodePoint shr 6));
    Bytes[1] := AnsiChar($80 or (CodePoint and $3F));
  end
  else if CodePoint <= $FFFF then
  begin
    Count := 3;
    Bytes[0] := AnsiChar($E0 or (CodePoint shr 12));
    Bytes[1] := AnsiChar($80 or ((CodePoint shr 6) and $3F));
    Bytes[2] := AnsiChar($80 or (CodePoint and $3F));
  end
  else
  begin
    Count := 4;
    Bytes[0] := AnsiChar($F0 or (CodePoint shr 18));
    Bytes[1] := AnsiChar($80 or ((CodePoint shr 12) and $3F));
    Bytes[2] := AnsiChar($80 or ((CodePoint shr 6) and $3F));
    Bytes[3] := AnsiChar($80 or (CodePoint and $3F));
  end;
  Start := Length(Dest);
  SetLength(Dest, Start + Count);
  P := PChar(Dest);
  for I := 0 to Count - 1 do
    P[Start + I] := Bytes[I];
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
          ImplIntToStr64. Раніше тут були гілки за VType - їх дав FPC
          `array of const`, якого Кісточка не знає. }
        if A <= High(Args) then
        begin
          ImplFormat := ImplFormat + Args[A];
          Inc(A);
        end
        else
          ImplFormat := ImplFormat + '%' + C;   { аргументів менше - лишаємо видимим }
      end
      else
      begin
        { Невідомий специфікатор лишаємо як є: помилка має бути
          видима у виводі, а не проковтнута. }
        ImplFormat := ImplFormat + '%' + C;
      end;
    end
    else
      ImplFormat := ImplFormat + C;
    Inc(I);
  end;
end;

function ImplTicks: Int64;
begin
  ImplTicks := 0;
end;

function ImplTicksResult: TOsResult;
begin
  ImplTicksResult := osNotSupported;   { час приходить із K1, #1324 }
end;

procedure ImplSleep(Ms: LongInt);
begin
  { Нічого не робимо: у ядрі сон це очікування переривання, і воно
    з'явиться разом із K1. Порожнє тіло тут чесніше за зайняте
    очікування, яке з'їло б процесор. }
end;

function ImplFileExists(const Path: string): TOsResult;
begin
  ImplFileExists := osNotSupported;   { файли приходять із K5, #1328 }
end;

function ImplDirExists(const Path: string): TOsResult;
begin
  ImplDirExists := osNotSupported;
end;

function ImplDeleteFile(const Path: string): TOsResult;
begin
  ImplDeleteFile := osNotSupported;
end;

function ImplForceDirs(const Path: string): TOsResult;
begin
  ImplForceDirs := osNotSupported;
end;

function ImplFileOpen(var H: File; const Path: string; var Size: Int64): TOsResult;
begin
  Size := 0;
  ImplFileOpen := osNotSupported;   { файли приходять із K5, #1328 }
end;

function ImplFileReadAll(var H: File; Size: Int64; var Data: string): TOsResult;
begin
  Data := '';
  ImplFileReadAll := osNotSupported;
end;

procedure ImplFileClose(var H: File);
begin
end;

function ImplRenameFile(const Src, Dst: string): TOsResult;
begin
  ImplRenameFile := osNotSupported;   { файли приходять із K5, #1328 }
end;

function ImplFileReadUpTo(var H: File; Size, Max: Int64; var Data: string): TOsResult;
begin
  Data := '';
  ImplFileReadUpTo := osNotSupported;
end;

function ImplStrToIntDef(const S: string; Def: LongInt): LongInt;
var
  I, Sign, Acc, D: LongInt;
  Digits: Boolean;
begin
  ImplStrToIntDef := Def;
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

  { Префікс $ або 0x - шістнадцяткове, як у StrToInt з SysUtils.
    Без цього код літери "$41" не розібрався б у ядрі, хоч на хості
    розбирається: дві реалізації розійшлися б. }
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
    ImplStrToIntDef := Sign * Acc;
    Exit;
  end;
  Acc := 0;
  Digits := False;
  while I <= Length(S) do
  begin
    if (S[I] < '0') or (S[I] > '9') then
      Exit;                       { не число - повертаємо запас }
    { переповнення: Acc * 10 + d > High(LongInt) }
    if Acc > (High(LongInt) - (Ord(S[I]) - Ord('0'))) div 10 then
      Exit;
    Acc := Acc * 10 + (Ord(S[I]) - Ord('0'));
    Digits := True;
    Inc(I);
  end;
  if not Digits then
    Exit;
  ImplStrToIntDef := Sign * Acc;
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

function ImplFindFirst(const Pattern: string; Attr: LongInt;
  var Rec: TOsSearchRec): TOsResult;
begin
  Rec.Name := '';
  Rec.Size := 0;
  Rec.Attr := 0;
  Rec.Handle := -1;
  ImplFindFirst := osNotSupported;   { теки прийдуть із K5, #1328 }
end;

function ImplFindNext(var Rec: TOsSearchRec): TOsResult;
begin
  ImplFindNext := osNotSupported;
end;

procedure ImplFindClose(var Rec: TOsSearchRec);
begin
  Rec.Handle := -1;
end;

function ImplIntToHex(Value: LongInt; Digits: LongInt): string;
var
  Buf: array[0..15] of Char;
  N: LongInt;
  U: LongWord;
  P: PChar;
begin
  U := LongWord(Value);
  N := 0;
  repeat
    Buf[N] := HexDigitsText[(U and $F) + 1];
    U := U shr 4;
    Inc(N);
  until (U = 0) and (N >= Digits);
  SetLength(ImplIntToHex, N);
  P := PChar(ImplIntToHex);
  for N := 0 to Length(ImplIntToHex) - 1 do
    P[N] := Buf[Length(ImplIntToHex) - 1 - N];
end;

function ImplGetEnv(const Name: string): string;
begin
  { В ядрі оточення немає. Порожній рядок - не помилка: той, хто
    питає, просто не отримає підказки ззовні. }
  ImplGetEnv := '';
end;

function ImplIncludeTrailingPathDelimiter(const Path: string): string;
begin
  if Path = '' then
    begin ImplIncludeTrailingPathDelimiter := ''; Exit; end;
  { '\' у Pascal - два символи, а не один: FPC порівнював Char із
    двосимвольним рядком і завжди давав False (перевірка зворотного слеша
    була мертва), а Кісточка таку форму відмовляє ceTypeMismatch. Один
    слеш - те, що тут і малося на увазі. }
  if (Path[Length(Path)] = '/') or (Path[Length(Path)] = '\') then
    ImplIncludeTrailingPathDelimiter := Path
  else
    ImplIncludeTrailingPathDelimiter := Path + '/';
end;

procedure ImplSetClockHook(H: TOsClockHook);
begin
  ClockHook := H;
end;

function ImplClockNow(var Y, Mo, D, H, Mi, S: LongInt): Boolean;
begin
  if Assigned(ClockHook) then
    begin ImplClockNow := ClockHook(Y, Mo, D, H, Mi, S); Exit; end;
  { Годинника ще не завели: ядро підставить WsmRtcRead. Нулі тут чесніші
    за вигадану дату. }
  Y := 0; Mo := 0; D := 0; H := 0; Mi := 0; S := 0;
  ImplClockNow := False;
end;

end.
