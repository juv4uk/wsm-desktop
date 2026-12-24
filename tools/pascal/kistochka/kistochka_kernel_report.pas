{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Звіт покриття джерел ядра Кісточкою.

  Рахує окремо синтаксичний розбір і генерацію ELF64 для кожного unit.
  Unit перевіряється разом із мінімальною програмою-споживачем: так
  GenerateElfModules проходить справжній шлях backend, а не відмовляє
  лише тому, що окремий unit не є програмою.

  Використання: kistochka-kernel-report КАТАЛОГ }
program kistochka_kernel_report;

{$mode objfpc}{$H+}{$J-}{$CODEPAGE UTF8}{$asmmode intel}

uses
  kistochka_ast, kistochka_parser, kistochka_codegen;
  { Без SysUtils і cwstring (#2204): це власне джерело Кісточки, тож воно
    мусить лишатися в тій підмножині, яку Кісточка збирає сама. Файли,
    каталоги, середовище й числа - власними засобами, як у
    kistochka_koi8u_literals і драйвері: open(2), read(0), close(3),
    getdents64(217). Кириличні підписи - байтами #$HH: без cwstring літерал,
    відданий просто в WriteLn, FPC перекодовує в системну сторінку і під
    LC_ALL=C друкує '?' замість тексту. }

const
  { Нижня межа на main: 38/39 unit розбираються, 20/39 проходять backend.
    Зменшення будь-якого числа блокує повний kistochka-selftest.
    Codegen піднято з 2 до 20 після того, як вкладена підпрограма дістала
    var/out-параметр обвідної: wsm.gop_surface.pas і wsm.crash_screen.pas
    перестали відмовляти, і за ними відкрилися ще шість модулів ядра. }
  MinimumParsed = 24;
  MinimumCodegen = 20;
  { Типізована стала: нетипізований рядковий літерал Кісточка ще не
    присвоює AnsiString-змінній (ceTypeMismatch). }
  ProbeProgramText: AnsiString = 'program KistochkaKernelCoverage; begin end.';
  { Скільки додаткових каталогів пошуку unit-ів приймаємо. }
  MaxExtraDirs = 8;
  { Скільки імен приймає власний список звіту: файли каталогу, імена з uses,
    імена, яких немає в дереві. Більше за корпус ядра з запасом. }
  MaxReportItems = 4096;
  { open(2): O_RDONLY і O_DIRECTORY (040000 вісімкове). }
  O_RDONLY = 0;
  O_DIRECTORY = 65536;
  { linux_dirent64: d_ino(8) d_off(8) d_reclen(2) d_type(1) d_name[].
    Тому зміщення в записі - сталі, і record не потрібен. }
  DirEntryReclenOffset = 16;
  DirEntryTypeOffset = 18;
  DirEntryNameOffset = 19;
  DtDir = 4;
  DirBufferBytes = 8192;
  MaxPathBytes = 1024;
  EnvironBytes = 65536;
  { Спільний буфер розгорнутого джерела: конкатенація AnsiString у Кісточки
    вкладається в 231 байт (README, objfpc_ansistring_concat), а джерело
    модуля - десятки кілобайт. Тому рядки дописуються в буфер через Move,
    а не склеюються в AnsiString. }
  MaxSourceBytes = 1048576;

type
  TParseErrorCounts = array[0..7] of LongInt;
  TCodeErrorCounts = array[TCodeError] of LongInt;
  { Власний список рядків замість TStringList: звіт мусить лишатися в тій
    підмножині, яку Кісточка збирає сама, а Classes у ній немає (#2204).
    Порядок і пошук - ті самі, що давав TStringList: сортування без
    урахування регістру, IndexOf - точний збіг. }
  TReportList = array[0..MaxReportItems - 1] of AnsiString;
  TDirBuffer = array[0..DirBufferBytes - 1] of Byte;

var
  { Буфери сисколів: шлях для open(2) і environ для змінних середовища. }
  PathBuffer: array[0..MaxPathBytes + 1] of Char;
  EnvironBuffer: array[0..EnvironBytes - 1] of Char;
  SourceBuffer: array[0..MaxSourceBytes - 1] of Char;
  { Буфер getdents64 - теж поза стеком: локальний масив у ListDirectory
    з'їдав параметр Dir (Кісточка віддавала порожній рядок замість теки),
    а з глобальним буфером тека читається. Так само в kistochka.lpr
    великі буфери лежать у .bss. }
  DirBuffer: TDirBuffer;
  { Каталоги, де шукати unit-и поза каталогом під тестом. }
  ExtraDirs: array[0..MaxExtraDirs - 1] of string;
  ExtraCount: LongInt;
  ParseOk, ParseBad, CodegenOk, CodegenBad: LongInt;
  ParseByCode: TParseErrorCounts;
  CodegenByCode: TCodeErrorCounts;
  { Скільки залежностей не розібралося і скільки модулів через це
    отримали ceUnknownName. Без цього числа звіт показував відмову
    кодогенерації там, де насправді бракувало розібраного unit-а. }
  DepParseFailed: LongInt;
  DepMissing: LongInt;
  DepBlockedModules: LongInt;
  DepFailedName: string;
  DepFailedLine: LongInt;
  { Імена з uses, яких немає в дереві (SysUtils, BaseUnix...).
    Збираються на один файл під тестом і друкуються в рядку NOT_YET, щоб
    причина називалася словом, а не лише байтом у чужому файлі. }
  MissingItems: TReportList;
  MissingCount: LongInt;
  FileItems: TReportList;
  FileCount: LongInt;
  { Межі на цей прогін. Корпус ядра і власні модулі Кісточки мають різні
    межі, тож виклик задає їх змінними середовища, а не перезбиранням. }
  MinParse, MinCodegen: LongInt;

{ Межа зі змінної середовища: порожньо - лишити усталену, '-' - вимкнути
  перевірку (серія самозбору міряє рух, а не абсолютну межу). }
{ --- Заміна SysUtils: усе, що звіт брав із нього, має власну роботу ---- }

function OpenSyscall(Path: PChar; Flags, Mode: LongInt): LongInt;
  assembler; nostackframe;
asm
  mov rax, 2
  syscall
  ret
end;

function ReadSyscall(Fd: LongInt; Buffer: Pointer; Count: LongInt): LongInt;
  assembler; nostackframe;
asm
  mov rax, 0
  syscall
  ret
end;

function CloseSyscall(Fd: LongInt): LongInt;
  assembler; nostackframe;
asm
  mov rax, 3
  syscall
  ret
end;

{ getdents64(2): номер 217. Той самий виклик, що його робить libc, тільки
  без struct dirent і без TSearchRec. }
function GetDentsSyscall(Fd: LongInt; Buffer: Pointer; Count: LongInt): LongInt;
  assembler; nostackframe;
asm
  mov rax, 217
  syscall
  ret
end;

{ AnsiString не гарантує нуля в кінці, а open(2) читає шлях до нуля. }
function PathZ(const Path: AnsiString): PChar;
var
  K, N: LongInt;
begin
  N := Length(Path);
  if N > MaxPathBytes then
    N := MaxPathBytes;
  for K := 1 to N do
    PathBuffer[K - 1] := Path[K];
  PathBuffer[N] := #0;
  PathZ := @PathBuffer[0];
end;

{ SysUtils.FileExists: те саме питання "чи відкривається шлях". }
function FileExistsS(const Path: AnsiString): Boolean;
var
  Fd: LongInt;
begin
  Fd := OpenSyscall(PathZ(Path), O_RDONLY, 0);
  if Fd < 0 then
  begin
    FileExistsS := False;
    Exit;
  end;
  CloseSyscall(Fd);
  FileExistsS := True;
end;

{ SysUtils.Trim прибирає з обох кінців усе, що <= пробілу. }
function TrimS(const S: AnsiString): AnsiString;
var
  A, B: LongInt;
begin
  A := 1;
  B := Length(S);
  while (A <= B) and (S[A] <= ' ') do Inc(A);
  while (B >= A) and (S[B] <= ' ') do Dec(B);
  TrimS := Copy(S, A, B - A + 1);
end;

{ SysUtils.ExtractFilePath: усе до останнього '/', разом із ним. }
function ExtractDirPart(const Path: AnsiString): AnsiString;
var
  I: LongInt;
begin
  I := Length(Path);
  while (I >= 1) and (Path[I] <> '/') do Dec(I);
  ExtractDirPart := Copy(Path, 1, I);
end;

{ SysUtils.ExtractFileName: усе після останнього '/'. }
function ExtractNamePart(const Path: AnsiString): AnsiString;
var
  I: LongInt;
begin
  I := Length(Path);
  while (I >= 1) and (Path[I] <> '/') do Dec(I);
  ExtractNamePart := Copy(Path, I + 1, Length(Path) - I);
end;

function IncludeDelim(const Path: AnsiString): AnsiString;
begin
  if (Length(Path) > 0) and (Path[Length(Path)] = '/') then
    IncludeDelim := Path
  else
    IncludeDelim := Path + '/';
end;

function ExcludeDelim(const Path: AnsiString): AnsiString;
var
  N: LongInt;
begin
  N := Length(Path);
  while (N > 1) and (Path[N] = '/') do Dec(N);
  ExcludeDelim := Copy(Path, 1, N);
end;

{ SysUtils.IntToStr для додатних і від'ємних LongInt. }
function NumStr(Value: LongInt): AnsiString;
var
  Digits: array[0..11] of Char;
  Count, V: LongInt;
  Negative: Boolean;
  { Окрема змінна: Кісточка ще не додає до AnsiString елемент масиву Char
    напряму (AnsiString + Char-змінна - додає). }
  Ch: Char;
begin
  NumStr := '';
  Negative := Value < 0;
  if Negative then
    V := -Value
  else
    V := Value;
  Count := 0;
  repeat
    Digits[Count] := Chr(Ord('0') + (V mod 10));
    Inc(Count);
    V := V div 10;
  until V = 0;
  if Negative then
  begin
    Digits[Count] := '-';
    Inc(Count);
  end;
  while Count > 0 do
  begin
    Dec(Count);
    Ch := Digits[Count];
    NumStr := NumStr + Ch;
  end;
end;

{ Формат '%-24s': те саме вирівнювання, що давав Format. }
function PadRight(const S: AnsiString; Width: LongInt): AnsiString;
begin
  PadRight := S;
  while Length(PadRight) < Width do
    PadRight := PadRight + ' ';
end;

{ SysUtils.GetEnvironmentVariable: /proc/self/environ - записи NAME=value,
  розділені #0. Значення коротке, тож збираємо його по символу. }
function GetEnvS(const Name: AnsiString): AnsiString;
var
  Fd, Total, Got, I, Start, Len, NameLen, K: LongInt;
  Same: Boolean;
  Ch: Char;
begin
  GetEnvS := '';
  Fd := OpenSyscall('/proc/self/environ', O_RDONLY, 0);
  if Fd < 0 then Exit;
  Total := 0;
  repeat
    Got := ReadSyscall(Fd, @EnvironBuffer[Total], EnvironBytes - Total);
    if Got <= 0 then Break;
    Inc(Total, Got);
  until Total >= EnvironBytes;
  CloseSyscall(Fd);
  NameLen := Length(Name);
  I := 0;
  while I < Total do
  begin
    Start := I;
    while (I < Total) and (EnvironBuffer[I] <> #0) do Inc(I);
    Len := I - Start;
    if (Len > NameLen) and (EnvironBuffer[Start + NameLen] = '=') then
    begin
      Same := True;
      for K := 1 to NameLen do
        if EnvironBuffer[Start + K - 1] <> Name[K] then
          Same := False;
      if Same then
      begin
        for K := NameLen + 1 to Len - 1 do
        begin
          Ch := EnvironBuffer[Start + K];
          GetEnvS := GetEnvS + Ch;
        end;
        Exit;
      end;
    end;
    Inc(I);
  end;
end;

{ Той самий байтовий список, що давав TStringList, але без Classes. }
procedure ListAdd(var Items: TReportList; var Count: LongInt; const Value: AnsiString);
begin
  if Count >= MaxReportItems then Exit;
  Items[Count] := Value;
  Inc(Count);
end;

function ListIndexOf(const Items: TReportList; Count: LongInt;
  const Value: AnsiString): LongInt;
var
  I: LongInt;
begin
  ListIndexOf := -1;
  for I := 0 to Count - 1 do
    if Items[I] = Value then
    begin
      ListIndexOf := I;
      Exit;
    end;
end;

{ TStringList.Sort порівнює через AnsiCompareText - повторюємо саме його,
  інакше порядок файлів у звіті поїхав би. Власне порівняння без SysUtils:
  байт за байтом, латинські a-z згортаються в A-Z (так AnsiCompareText з
  cwstring у C.UTF-8 ставить Aa, Bb, ..., Zz між @ і [). Імена в дереві -
  ASCII, тож порядок той самий, що давав AnsiCompareText. }
function CompareNames(const A, B: AnsiString): LongInt;
var
  I, N, CA, CB: LongInt;
begin
  N := Length(A);
  if Length(B) < N then N := Length(B);
  for I := 1 to N do
  begin
    CA := Ord(A[I]);
    CB := Ord(B[I]);
    if (CA >= 97) and (CA <= 122) then Dec(CA, 32);
    if (CB >= 97) and (CB <= 122) then Dec(CB, 32);
    if CA < CB then
    begin
      CompareNames := -1;
      Exit;
    end;
    if CA > CB then
    begin
      CompareNames := 1;
      Exit;
    end;
  end;
  if Length(A) < Length(B) then
    CompareNames := -1
  else if Length(A) > Length(B) then
    CompareNames := 1
  else
    CompareNames := 0;
end;

procedure ListSort(var Items: TReportList; Count: LongInt);
var
  I, J: LongInt;
  Tmp: AnsiString;
begin
  for I := 1 to Count - 1 do
  begin
    Tmp := Items[I];
    J := I - 1;
    while (J >= 0) and (CompareNames(Items[J], Tmp) > 0) do
    begin
      Items[J + 1] := Items[J];
      Dec(J);
    end;
    Items[J + 1] := Tmp;
  end;
end;

{ Імена файлів каталогу: getdents64 замість TSearchRec і FindFirst. Каталоги,
  '.', '..' і все, що не кінчається на .pas/.lpr, пропускаємо - рівно те, що
  давали маски *.pas і *.lpr. Порядок обходу не важливий: ListSort нижче все
  одно сортує список. }
function HasPascalSuffix(const Name: AnsiString): Boolean;
var
  N: LongInt;

  function Lower(C: Char): Char;
  begin
    if (C >= 'A') and (C <= 'Z') then
      Lower := Chr(Ord(C) + 32)
    else
      Lower := C;
  end;

begin
  N := Length(Name);
  HasPascalSuffix := False;
  if N > 4 then
    if Name[N - 3] = '.' then
    begin
      { .pas і .lpr - дві маски, які раніше перебиралися окремо. }
      if (Lower(Name[N - 2]) = 'p') and (Lower(Name[N - 1]) = 'a') and
         (Lower(Name[N]) = 's') then
        HasPascalSuffix := True;
      if (Lower(Name[N - 2]) = 'l') and (Lower(Name[N - 1]) = 'p') and
         (Lower(Name[N]) = 'r') then
        HasPascalSuffix := True;
    end;
end;

procedure ListDirectory(const Dir: AnsiString; var Items: TReportList;
  var Count: LongInt);
var
  Base: PByte;
  Fd, Got, Position, NameLength, Reclen, I: LongInt;
  EntryType: Byte;
  Name: AnsiString;
begin
  Fd := OpenSyscall(PathZ(Dir), O_RDONLY or O_DIRECTORY, 0);
  if Fd < 0 then Exit;
  Base := @DirBuffer[0];
  repeat
    Got := GetDentsSyscall(Fd, @DirBuffer[0], DirBufferBytes);
    if Got <= 0 then Break;
    Position := 0;
    while Position < Got do
    begin
      Reclen := LongInt(Base[Position + DirEntryReclenOffset]) +
        LongInt(Base[Position + DirEntryReclenOffset + 1]) * 256;
      if Reclen <= DirEntryNameOffset then Break;
      EntryType := Base[Position + DirEntryTypeOffset];
      NameLength := Reclen - DirEntryNameOffset;
      Name := '';
      I := 0;
      while (I < NameLength) and
        (Base[Position + DirEntryNameOffset + I] <> 0) do
      begin
        Name := Name + Chr(Base[Position + DirEntryNameOffset + I]);
        Inc(I);
      end;
      if (EntryType <> DtDir) and (Name <> '.') and (Name <> '..') and
         HasPascalSuffix(Name) then
        ListAdd(Items, Count, IncludeDelim(Dir) + Name);
      Inc(Position, Reclen);
    end;
  until False;
  CloseSyscall(Fd);
end;

{ Весь файл одним AnsiString. FileExistsS - свій, як і читання. }
function ReadWholeFile(const Path: string): AnsiString;
const
  ChunkBytes = 65536;
var
  F: file;
  Buf: array[0..ChunkBytes - 1] of Byte;
  Got, Total: LongInt;
  { Окремий покажчик: Кісточка ще не бере PChar(S)[i] як приймач Move. }
  Dest: PChar;
begin
  Result := '';
  Total := 0;
  AssignFile(F, Path);
  {$I-} Reset(F, 1); {$I+}
  if IOResult <> 0 then Exit;
  SetLength(Result, ChunkBytes);
  repeat
    BlockRead(F, Buf, ChunkBytes, Got);
    if Got > 0 then
    begin
      if Total + Got > Length(Result) then
        SetLength(Result, (Total + Got) * 2);
      Dest := PChar(Result);
      Move(Buf[0], Dest[Total], Got);
      Inc(Total, Got);
    end;
  until Got = 0;
  CloseFile(F);
  SetLength(Result, Total);
end;

{ Джерело модуля з розгорнутими `⟨$I файл.inc⟩` з тієї самої теки: драйвер
  Кісточки включає їх так само, а без цього звіт бачив би неповний модуль.
  Рядки збираються вручну: кожен рядок джерела плюс #10, як давав Lines.Text.

  Не в AnsiString: конкатенація в Кісточки вкладається в 231 байт, а джерело
  модуля - десятки кілобайт. Тому рядки дописуються в спільний буфер через
  Move, і довжина повертається числом. Той, кому рядок потрібен довше за
  виклик, копіює його звідси через BufferToString. }
function ReadSource(const Path: string): LongInt;
var
  Text, Included, Trimmed: AnsiString;
  StartPos, EndPos, TextLen, Total, LineLen, N: LongInt;
  Src, IncPtr: PChar;
  IncPath: string;
begin
  Total := 0;
  Text := ReadWholeFile(Path);
  TextLen := Length(Text);
  Src := PChar(Text);
  StartPos := 1;
  while StartPos <= TextLen do
  begin
    EndPos := StartPos;
    while (EndPos <= TextLen) and (Src[EndPos - 1] <> #10) do Inc(EndPos);
    LineLen := EndPos - StartPos;
    { `{$I ...}` - короткий рядок. Довші рядки не перевіряємо на директиву:
      Copy над AnsiString у Кісточки обрізає до 231 байта, а директива
      включення в такий рядок не вклалася б і в FPC-збірці. }
    if (LineLen > 0) and (LineLen < 200) then
    begin
      Trimmed := TrimS(Copy(Text, StartPos, LineLen));
      if (Copy(Trimmed, 1, 4) = '{$I ') and
         (Copy(Trimmed, Length(Trimmed) - 4, 5) = '.inc}') then
      begin
        IncPath := ExtractDirPart(Path) +
          Copy(Trimmed, 5, Length(Trimmed) - 5);
        if FileExistsS(IncPath) then
        begin
          Included := ReadWholeFile(IncPath);
          N := Length(Included);
          if Total + N + 2 > MaxSourceBytes then Exit(Total);
          if N > 0 then
          begin
            IncPtr := PChar(Included);
            Move(IncPtr[0], SourceBuffer[Total], N);
            Inc(Total, N);
          end;
          { Так само, як рядок вище: порожній .inc дає лише #10, а .inc без
            #10 у кінці - Included, #10 і ще #10. }
          if (N > 0) and (SourceBuffer[Total - 1] <> #10) then
          begin
            SourceBuffer[Total] := #10;
            Inc(Total);
          end;
          SourceBuffer[Total] := #10;
          Inc(Total);
          StartPos := EndPos + 1;
          Continue;
        end;
      end;
    end;
    if Total + LineLen + 1 > MaxSourceBytes then Exit(Total);
    if LineLen > 0 then
    begin
      Move(Src[StartPos - 1], SourceBuffer[Total], LineLen);
      Inc(Total, LineLen);
    end;
    SourceBuffer[Total] := #10;
    Inc(Total);
    StartPos := EndPos + 1;
  end;
  ReadSource := Total;
end;

{ Копія буфера джерела в AnsiString: SetLength плюс Move, без конкатенації,
  тож стеля 231 байт тут не діє. }
function BufferToString(Length: LongInt): AnsiString;
var
  Dest: PChar;
begin
  Result := '';
  if Length <= 0 then Exit;
  SetLength(Result, Length);
  Dest := PChar(Result);
  Move(SourceBuffer[0], Dest[0], Length);
end;

{ Val без Val: Кісточка його не знає (ceUnknownName), а потрібне лише
  десяткове невід'ємне число. Хвіст, що не є цифрою, - та сама відмова,
  що давав Code <> 0. }
function ParseNonNegative(const S: AnsiString; var Value: LongInt): Boolean;
var
  I, Digit: LongInt;
begin
  ParseNonNegative := False;
  Value := 0;
  if Length(S) = 0 then Exit;
  for I := 1 to Length(S) do
  begin
    if (S[I] < '0') or (S[I] > '9') then Exit;
    Digit := Ord(S[I]) - Ord('0');
    if Value > 100000000 then Exit;
    Value := Value * 10 + Digit;
  end;
  ParseNonNegative := True;
end;

function FloorFromEnv(const Name: string; Default: LongInt): LongInt;
var
  Raw: string;
  Value: LongInt;
begin
  Result := Default;
  Raw := TrimS(GetEnvS(Name));
  if Raw = '' then Exit;
  if Raw = '-' then Exit(-1);
  if ParseNonNegative(Raw, Value) then
    Result := Value;
end;

{ AnsiString, а не ShortString: ім'я коду тепер склеюється з рядком звіту,
  а ShortString + AnsiString Кісточка не додає (ceTypeMismatch). }
function CodeErrorName(Code: TCodeError): AnsiString;
begin
  case Code of
    ceNotProgram: Result := 'ceNotProgram';
    ceUnsupported: Result := 'ceUnsupported';
    ceUnknownName: Result := 'ceUnknownName';
    ceDuplicateName: Result := 'ceDuplicateName';
    ceTypeMismatch: Result := 'ceTypeMismatch';
    ceNumberRange: Result := 'ceNumberRange';
    ceTooLarge: Result := 'ceTooLarge';
  else
    Result := 'ceNone';
  end;
end;

type
  TDepArenas = array[0..KISTOCHKA_MAX_MODULES - 1] of TAstArena;

var
  { Великі арени звіту мають жити поза стеком; одна використовується
    для файла під тестом, друга - для синтетичної програми-споживача. }
  DepArenas: TDepArenas;
  DepRoots: array[0..KISTOCHKA_MAX_MODULES - 1] of TAstNodeId;
  DepSources: array[0..KISTOCHKA_MAX_MODULES - 1] of AnsiString;
  ReportArena: TAstArena;
  ProgramArena: TAstArena;

{ Імена з `uses` бере той самий сканер, що й драйвер (NextUsedUnit з
  кодогенератора): він іде лексером, а не пошуком слова в рядку. Старий
  спосіб ловив `uses` усередині `InUses := False` і додавав "модуль" InUses -
  доки звіт читав лише перший рівень, це коштувало кількох хибних "не
  знайдено", а з рекурсією дало б сміття на кожному модулі замикання. }
procedure UsedNames(Source: PChar; SourceLength: LongInt;
  var Names: TReportList; var NameCount: LongInt);
var
  Cursor, NameOffset, NameLength, K: LongInt;
  Qualified: Boolean;
  Name: AnsiString;
  Ch: Char;
begin
  NameCount := 0;
  Cursor := 0;
  while NextUsedUnit(Source, SourceLength, Cursor, NameOffset, NameLength,
    Qualified) do
  begin
    Name := '';
    for K := 1 to NameLength do
    begin
      Ch := Source[NameOffset + K - 1];
      Name := Name + Ch;
    end;
    if Name <> '' then
      ListAdd(Names, NameCount, Name);
  end;
end;

{ Додаткові каталоги пошуку unit-ів: передаються після основного.
  Без них unit поза каталогом під тестом (kernel/wsm_block.pas,
  ui/src/vy_frame.pas) не знаходився, і `uses wsm_block` ставало
  ceUnknownName - це не відмова кодогенерації, а незнайдений файл. }
function DepFileFor(const Dir, Name: string): string;
var
  I: LongInt;
  Candidate: string;
begin
  Result := '';
  Candidate := IncludeDelim(Dir) + Name + '.pas';
  if FileExistsS(Candidate) then
    Exit(Candidate);
  for I := 0 to ExtraCount - 1 do
  begin
    Candidate := IncludeDelim(ExtraDirs[I]) + Name + '.pas';
    if FileExistsS(Candidate) then
      Exit(Candidate);
  end;
end;

function SourceLineAt(Source: PChar; SourceLength, Offset: LongInt): LongInt;
var
  I, Limit: LongInt;
begin
  Result := 0;
  if (Source = nil) or (Offset < 0) then
    Exit;
  Limit := Offset;
  if Limit > SourceLength then
    Limit := SourceLength;
  Result := 1;
  I := 0;
  while I < Limit do
  begin
    if Source[I] = #10 then
      Inc(Result);
    Inc(I);
  end;
end;

function ProbeCodegen(const Dir, SourcePath: string; Source: PChar;
  SourceLength: LongInt;
  var Arena: TAstArena; Root: TAstNodeId; IsProgram: Boolean;
  out Error: TCodeError; out ErrorOffset, ErrorModule: LongInt;
  out ErrorSource: string; out ErrorLine: LongInt): Boolean;
var
  Modules: TModuleList;
  ProgramRoot: TAstNodeId;
  ProgramError: TParseError;
  ProgramSource: AnsiString;
  Image: TImage;
  ImageLength: LongInt;
  { Імена вже оброблених залежностей: без цього два модулі, що вживають
    один третій, поклали б його двічі, і звіт зламався б на дублікаті. }
  Loaded: array[0..KISTOCHKA_MAX_MODULES - 1] of AnsiString;
  ModuleSources: array[0..KISTOCHKA_MAX_MODULES - 1] of string;
  ModuleTexts: array[0..KISTOCHKA_MAX_MODULES - 1] of PChar;
  ModuleLengths: array[0..KISTOCHKA_MAX_MODULES - 1] of LongInt;
  LoadedCount: LongInt;
  Count, Main: LongInt;

  { Залежності вкладаються. kistochka_parser уживає
    kistochka_expression_parser, тож без цього кроку батько потрапляв у
    Modules ПЕРЕД власним замиканням. Шлюз uses дивиться лише на попередні
    модулі, не бачив імені й писав ceUnknownName - тобто звіт показував
    відмову кодогенерації там, де бракувало лише порядку. Драйвер
    (LoadModule) завантажує так само: спершу все, що потрібно модулю, потім
    сам модуль. }
  { Текст приходить покажчиком і довжиною: AnsiString(Source) як приведення
    PChar->AnsiString Кісточка ще не знає (ceUnknownName), а рядка тут
    однаково не потрібно - UsedNames бере саме пару (PChar, довжина). }
  procedure LoadDeps(const Dir: string; Text: PChar; TextLength: LongInt;
    Depth: LongInt);
  var
    Names: TReportList;
    NameCount: LongInt;
    DepPath: string;
    DepSource: AnsiString;
    DepError: TParseError;
    Name: AnsiString;
    Known: Boolean;
    I, J: LongInt;
  begin
    { Цикл uses (a вживає b, b вживає a) не має крутитися до кінця пам'яті. }
    if Depth > KISTOCHKA_MAX_MODULES then Exit;
    begin
      UsedNames(Text, TextLength, Names, NameCount);
      for I := 0 to NameCount - 1 do
      begin
        Name := Names[I];
        Known := False;
        for J := 0 to LoadedCount - 1 do
          if Loaded[J] = Name then Known := True;
        if Known then Continue;
        if LoadedCount >= KISTOCHKA_MAX_MODULES then Exit;
        { Позначаємо ДО рекурсії - саме це й розриває цикл uses. }
        Loaded[LoadedCount] := Name;
        Inc(LoadedCount);
        DepPath := DepFileFor(Dir, Names[I]);
        if DepPath = '' then
        begin
          { SysUtils і Classes лежать поза деревом: це не помилка звіту, а
            справжня межа. Запам'ятовуємо ім'я, щоб рядок NOT_YET назвав
            причину. }
          Inc(DepMissing);
          if ListIndexOf(MissingItems, MissingCount, Names[I]) < 0 then
            ListAdd(MissingItems, MissingCount, Names[I]);
          Continue;
        end;
        if Count >= KISTOCHKA_MAX_MODULES - 2 then Exit;
        { ReadSource пише в спільний буфер, тож копіюємо його в рядок до
          рекурсії: інакше вкладений виклик перезаписав би джерело батька. }
        DepSource := BufferToString(ReadSource(DepPath));
        LoadDeps(Dir, PChar(DepSource), Length(DepSource), Depth + 1);
        if Count >= KISTOCHKA_MAX_MODULES - 2 then Exit;
        DepSources[Count] := DepSource;
        if not ParseSourceWithAst(PChar(DepSources[Count]),
          Length(DepSources[Count]), DepArenas[Count], DepRoots[Count],
          DepError) then
        begin
          Inc(DepParseFailed);
          if DepFailedName = '' then
          begin
            DepFailedName := ExtractNamePart(DepPath);
            DepFailedLine := DepError.Line;
          end;
          Continue;
        end;
        Modules[Count].Source := PChar(DepSources[Count]);
        Modules[Count].SourceLength := Length(DepSources[Count]);
        Modules[Count].Arena := @DepArenas[Count];
        Modules[Count].Root := DepRoots[Count];
        ModuleSources[Count] := DepPath;
        ModuleTexts[Count] := Modules[Count].Source;
        ModuleLengths[Count] := Modules[Count].SourceLength;
        Inc(Count);
      end;
    end;
  end;

begin
  Result := False;
  Error := ceNone;
  ErrorOffset := 0;
  ErrorModule := -1;
  ErrorSource := '';
  ErrorLine := 0;
  { Для unit-а потрібна синтетична програма-споживач: сам unit програмою
    не є. Для .lpr навпаки - він уже програма, і обгортка зіпсувала б
    справжній заголовок. }
  ProgramSource := ProbeProgramText;
  if not IsProgram then
    if not ParseSourceWithAst(PChar(ProgramSource), Length(ProgramSource),
      ProgramArena, ProgramRoot, ProgramError) then
      Exit;

  { Залежності йдуть ПЕРЕД файлом під тестом: шлюз uses дивиться лише
    на Modules[0..Index-1], тож при Index = 0 він не бачив нічого і
    будь-яке ім'я в uses ставало "невідомим". Через це звіт показував
    ceUnknownName там, де його немає. }
  Count := 0;
  LoadedCount := 0;
  LoadDeps(Dir, Source, SourceLength, 0);

  Main := Count;
  Modules[Main].Source := Source;
  Modules[Main].SourceLength := SourceLength;
  Modules[Main].Arena := @Arena;
  Modules[Main].Root := Root;
  ModuleSources[Main] := SourcePath;
  ModuleTexts[Main] := Modules[Main].Source;
  ModuleLengths[Main] := Modules[Main].SourceLength;
  Inc(Count);

  if not IsProgram then
  begin
    Modules[Count].Source := PChar(ProgramSource);
    Modules[Count].SourceLength := Length(ProgramSource);
    Modules[Count].Arena := @ProgramArena;
    Modules[Count].Root := ProgramRoot;
    ModuleSources[Count] := '<synthetic probe>';
    ModuleTexts[Count] := Modules[Count].Source;
    ModuleLengths[Count] := Modules[Count].SourceLength;
    Inc(Count);
  end;

  Result := GenerateElfModules(Modules, Count, Image, ImageLength, Error,
    ErrorOffset, ErrorModule);
  if (ErrorModule >= 0) and (ErrorModule < Count) then
  begin
    ErrorSource := ModuleSources[ErrorModule];
    ErrorLine := SourceLineAt(ModuleTexts[ErrorModule],
      ModuleLengths[ErrorModule], ErrorOffset);
  end;
end;

{ Хвіст до рядка NOT_YET: які імена з uses не знайшлися в дереві. }
function MissingSuffix: string;
var
  I: LongInt;
begin
  Result := '';
  if MissingCount = 0 then Exit;
  Result := ' ('#$D0#$BD#$D0#$B5#$D0#$BC#$D0#$B0#$D1#$94' '#$D0#$B2' '#$D0#$B4#$D0#$B5#$D1#$80#$D0#$B5#$D0#$B2#$D1#$96': ';
  for I := 0 to MissingCount - 1 do
  begin
    if I > 0 then Result := Result + ', ';
    Result := Result + MissingItems[I];
  end;
  Result := Result + ')';
end;

procedure OneFile(const Dir, Path: string);
var
  SourceText: AnsiString;
  Root: TAstNodeId;
  ParseError: TParseError;
  CodeError: TCodeError;
  ErrorOffset, ErrorModule, ErrorLine: LongInt;
  Name, ErrorSource: string;
begin
  Name := ExtractNamePart(Path);
  { ProbeCodegen нижче кличе LoadDeps, а той - ReadSource, тож джерело
    копіюється з буфера в рядок одразу. }
  SourceText := BufferToString(ReadSource(Path));
  if not ParseSourceWithAst(PChar(SourceText), Length(SourceText), ReportArena,
    Root, ParseError) then
  begin
    Inc(ParseBad);
    if Ord(ParseError.Code) <= High(ParseByCode) then
      Inc(ParseByCode[Ord(ParseError.Code)]);
    WriteLn('  parse NOT_YET ' + PadRight(Name, 24) + ' '#$D0#$BA#$D0#$BE#$D0#$B4' ' +
      NumStr(Ord(ParseError.Code)) + ', '#$D1#$80#$D1#$8F#$D0#$B4#$D0#$BE#$D0#$BA' ' + NumStr(ParseError.Line));
    Exit;
  end;
  Inc(ParseOk);
  DepFailedName := '';
  DepFailedLine := 0;
  MissingCount := 0;
  if ProbeCodegen(Dir, Path, PChar(SourceText), Length(SourceText), ReportArena, Root,
    (ReportArena.Nodes[Root].Kind = akProgram),
    CodeError, ErrorOffset, ErrorModule, ErrorSource, ErrorLine) then
  begin
    Inc(CodegenOk);
    WriteLn('  codegen PASS    ' + PadRight(Name, 24));
  end
  else
  begin
    Inc(CodegenBad);
    Inc(CodegenByCode[CodeError]);
    if (CodeError = ceUnknownName) and (DepFailedName <> '') then
    begin
      Inc(DepBlockedModules);
      WriteLn('  codegen DEP_BLOCKED ' + PadRight(Name, 20) + ' '#$D0#$B7#$D0#$B0#$D0#$BB#$D0#$B5#$D0#$B6#$D0#$BD#$D1#$96#$D1#$81#$D1#$82#$D1#$8C' ' +
        DepFailedName + ' '#$D0#$BD#$D0#$B5' '#$D1#$80#$D0#$BE#$D0#$B7#$D1#$96#$D0#$B1#$D1#$80#$D0#$B0#$D0#$BD#$D0#$BE', '#$D1#$80#$D1#$8F#$D0#$B4#$D0#$BE#$D0#$BA' ' + NumStr(DepFailedLine));
    end
    else if ErrorSource <> '' then
      WriteLn('  codegen NOT_YET ' + PadRight(Name, 24) + ' ' +
        CodeErrorName(CodeError) + ', ' + ExtractNamePart(ErrorSource) + ': '#$D1#$80#$D1#$8F#$D0#$B4#$D0#$BE#$D0#$BA' ' +
        NumStr(ErrorLine) + ', '#$D0#$B1#$D0#$B0#$D0#$B9#$D1#$82' ' + NumStr(ErrorOffset) + ' ('#$D0#$BC#$D0#$BE#$D0#$B4#$D1#$83#$D0#$BB#$D1#$8C' ' +
        NumStr(ErrorModule) + ')' + MissingSuffix)
    else
      { Зсув належить модулю-залежності, а не файлу під тестом. Друкувати
        його як "байт" без позначки означало б посилати читача шукати
        місце в чужому файлі: саме так байт 8435 лягав за кінець
        wsm.kheap.pas. }
      WriteLn('  codegen NOT_YET ' + PadRight(Name, 24) + ' ' +
        CodeErrorName(CodeError) + ', '#$D0#$B1#$D0#$B0#$D0#$B9#$D1#$82' ' + NumStr(ErrorOffset) + ' '#$D1#$83' '#$D0#$B7#$D0#$B0#$D0#$BB#$D0#$B5#$D0#$B6#$D0#$BD#$D0#$BE#$D1#$81#$D1#$82#$D1#$96' ' +
        NumStr(ErrorModule) + MissingSuffix);
  end;
end;

var
  I: LongInt;
  Directory: string;
begin
  if ParamCount < 1 then
  begin
    WriteLn(#$D0#$92#$D0#$B8#$D0#$BA#$D0#$BE#$D1#$80#$D0#$B8#$D1#$81#$D1#$82#$D0#$B0#$D0#$BD#$D0#$BD#$D1#$8F': kistochka-kernel-report '#$D0#$9A#$D0#$90#$D0#$A2#$D0#$90#$D0#$9B#$D0#$9E#$D0#$93' ['#$D0#$A9#$D0#$95'_'#$D0#$9A#$D0#$90#$D0#$A2#$D0#$90#$D0#$9B#$D0#$9E#$D0#$93' ...]');
    Halt(2);
  end;

  { Додаткові каталоги - тим, хто викликає: звіт не має вгадувати
    структуру дерева. }
  ExtraCount := 0;
  I := 2;
  while I <= ParamCount do
  begin
    if ExtraCount >= MaxExtraDirs then
    begin
      WriteLn(#$D0#$97#$D0#$B0#$D0#$B1#$D0#$B0#$D0#$B3#$D0#$B0#$D1#$82#$D0#$BE' '#$D0#$BA#$D0#$B0#$D1#$82#$D0#$B0#$D0#$BB#$D0#$BE#$D0#$B3#$D1#$96#$D0#$B2' '#$D0#$BF#$D0#$BE#$D1#$88#$D1#$83#$D0#$BA#$D1#$83' ('#$D0#$BC#$D0#$B5#$D0#$B6#$D0#$B0' ' + NumStr(MaxExtraDirs) + ')');
      Halt(2);
    end;
    ExtraDirs[ExtraCount] := ExcludeDelim(ParamStr(I));
    Inc(ExtraCount);
    Inc(I);
  end;

  Directory := ExcludeDelim(ParamStr(1));
  ParseOk := 0;
  ParseBad := 0;
  CodegenOk := 0;
  CodegenBad := 0;
  for I := Low(ParseByCode) to High(ParseByCode) do
    ParseByCode[I] := 0;
  for I := Ord(Low(TCodeError)) to Ord(High(TCodeError)) do
    CodegenByCode[TCodeError(I)] := 0;

  MissingCount := 0;
  FileCount := 0;
  begin
    { Не лише *.pas: драйвер Кісточки - kistochka.lpr, і саме він
      справжня ціль самозбірки. Без .lpr звіт показував зелене замикання
      юнітів, хоч драйвер не збирався. }
    ListDirectory(Directory, FileItems, FileCount);
    ListSort(FileItems, FileCount);
    WriteLn('== '#$D0#$9F#$D0#$BE#$D0#$BA#$D1#$80#$D0#$B8#$D1#$82#$D1#$82#$D1#$8F' '#$D0#$9A#$D1#$96#$D1#$81#$D1#$82#$D0#$BE#$D1#$87#$D0#$BA#$D0#$B8': ' + Directory + ' ==');
    for I := 0 to FileCount - 1 do
      OneFile(Directory, FileItems[I]);
  end;

  WriteLn;
  WriteLn('parse:   ' + NumStr(ParseOk) + '/' + NumStr(ParseOk + ParseBad) +
    ' ('#$D0#$B2#$D1#$96#$D0#$B4#$D0#$BC#$D0#$BE#$D0#$B2': ' + NumStr(ParseBad) + ')');
  WriteLn('codegen: ' + NumStr(CodegenOk) + '/' + NumStr(ParseOk + ParseBad) +
    ' ('#$D0#$BD#$D0#$B5' '#$D0#$B7#$D0#$B3#$D0#$B5#$D0#$BD#$D0#$B5#$D1#$80#$D0#$BE#$D0#$B2#$D0#$B0#$D0#$BD#$D0#$BE': ' + NumStr(CodegenBad + ParseBad) + ')');
  WriteLn('  parse peLexical=' + NumStr(ParseByCode[1]) +
    ' peForbidden=' + NumStr(ParseByCode[2]) +
    ' peUnexpected=' + NumStr(ParseByCode[3]));
  WriteLn('  codegen ceUnsupported=' + NumStr(CodegenByCode[ceUnsupported]) +
    ' ceUnknownName=' + NumStr(CodegenByCode[ceUnknownName]) +
    ' ceTypeMismatch=' + NumStr(CodegenByCode[ceTypeMismatch]));
  if (DepParseFailed > 0) or (DepMissing > 0) or (DepBlockedModules > 0) then
    WriteLn('  deps: '#$D0#$BD#$D0#$B5' '#$D1#$80#$D0#$BE#$D0#$B7#$D1#$96#$D0#$B1#$D1#$80#$D0#$B0#$D0#$BD#$D0#$BE' ' + NumStr(DepParseFailed) + ', '#$D0#$BD#$D0#$B5' '#$D0#$B7#$D0#$BD#$D0#$B0#$D0#$B9#$D0#$B4#$D0#$B5#$D0#$BD#$D0#$BE' ' +
      NumStr(DepMissing) + '; '#$D1#$87#$D0#$B5#$D1#$80#$D0#$B5#$D0#$B7' '#$D1#$86#$D0#$B5' ceUnknownName '#$D1#$83' ' + NumStr(DepBlockedModules) + ' '#$D0#$BC#$D0#$BE#$D0#$B4#$D1#$83#$D0#$BB#$D1#$96#$D0#$B2);
  WriteLn('KISTOCHKA_KERNEL_COVERAGE parse=' + NumStr(ParseOk) + '/' +
    NumStr(ParseOk + ParseBad) + ' codegen=' + NumStr(CodegenOk) + '/' +
    NumStr(ParseOk + ParseBad));

  MinParse := FloorFromEnv('KISTOCHKA_COVERAGE_MIN_PARSE', MinimumParsed);
  MinCodegen := FloorFromEnv('KISTOCHKA_COVERAGE_MIN_CODEGEN', MinimumCodegen);
  if ((MinParse >= 0) and (ParseOk < MinParse)) or
     ((MinCodegen >= 0) and (CodegenOk < MinCodegen)) then
  begin
    WriteLn(StdErr, 'Kistochka kernel coverage fell below the accepted floor');
    Halt(1);
  end;
end.
