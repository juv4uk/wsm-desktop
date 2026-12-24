{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Звіт покриття джерел ядра Кісточкою.

  Рахує окремо синтаксичний розбір і генерацію ELF64 для кожного unit.
  Unit перевіряється разом із мінімальною програмою-споживачем: так
  GenerateElfModules проходить справжній шлях backend, а не відмовляє
  лише тому, що окремий unit не є програмою.

  Використання: kistochka-kernel-report КАТАЛОГ }
program kistochka_kernel_report;

{ Без директиви CODEPAGE UTF8: без cwstring рядкові літерали CP_UTF8
  перекодовувалися б у системну сторінку й кирилиця ставала '?'. Тут
  літерали лишаються байтами джерела (UTF-8), і write(2) виводить їх як є. }
{$mode objfpc}{$H+}{$J-}{$asmmode intel}

uses
  kistochka_ast, kistochka_parser, kistochka_codegen;

const
  { Нижня межа на main: 38/39 unit розбираються, 20/39 проходять backend.
    Зменшення будь-якого числа блокує повний kistochka-selftest.
    Codegen піднято з 2 до 20 після того, як вкладена підпрограма дістала
    var/out-параметр обвідної: wsm.gop_surface.pas і wsm.crash_screen.pas
    перестали відмовляти, і за ними відкрилися ще шість модулів ядра. }
  MinimumParsed = 24;
  MinimumCodegen = 20;
  { Скільки додаткових каталогів пошуку unit-ів приймаємо. }
  MaxExtraDirs = 8;
  { Скільки імен приймає власний список звіту: файли каталогу, імена з uses,
    імена, яких немає в дереві. Більше за корпус ядра з запасом. }
  MaxReportItems = 4096;

type
  TParseErrorCounts = array[0..7] of LongInt;
  TCodeErrorCounts = array[TCodeError] of LongInt;
  { Власний список рядків замість TStringList: звіт мусить лишатися в тій
    підмножині, яку Кісточка збирає сама, а Classes у ній немає (#2204).
    Порядок і пошук - ті самі, що давав TStringList: сортування без
    урахування регістру, IndexOf - точний збіг. }
  TReportList = array[0..MaxReportItems - 1] of AnsiString;

var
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

{ Той самий байтовий список, що давав TStringList, але без Classes. }
procedure ListAdd(var Items: TReportList; var Count: LongInt; const Value: AnsiString);
begin
  if Count >= MaxReportItems then Exit;
  Items[Count] := Value;
  Inc(Count);
end;

{ --- Без SysUtils і cwstring: власні сисколи, шляхи й дрібниці тексту --- }
const
  { open(2): O_RDONLY і O_DIRECTORY (040000 вісімкове). }
  O_RDONLY = 0;
  O_DIRECTORY = 65536;
  { linux_dirent64: d_ino(8) d_off(8) d_reclen(2) d_type(1) d_name[]. }
  DirEntryReclenOffset = 16;
  DirEntryTypeOffset = 18;
  DirEntryNameOffset = 19;
  DirBufferBytes = 8192;
  CommandLineBytes = 8192;
  MaxArguments = 32;
  EnvironBytes = 65536;

var
  CommandLine: string;
  ArgumentOffsets: array[0..MaxArguments - 1] of LongInt;
  ArgumentLengths: array[0..MaxArguments - 1] of LongInt;
  CommandArgCount: LongInt;
  EnvironBuffer: string;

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

{ getdents64(2): номер 217. Той самий виклик, що й у libc, тільки без
  TSearchRec і без FindFirst. }
function GetDentsSyscall(Fd: LongInt; Buffer: Pointer; Count: LongInt): LongInt;
  assembler; nostackframe;
asm
  mov rax, 217
  syscall
  ret
end;

function WriteSyscall(Fd: LongInt; Buffer: Pointer; Count: LongInt): LongInt;
  assembler; nostackframe;
asm
  mov rax, 1
  syscall
  ret
end;

{ Без cwstring WriteLn перекодовує AnsiString у системну сторінку й кирилиця
  стає '?'. Тому виводимо самі байти рядка через write(2): джерело - UTF-8,
  і саме ці байти потрібні в журналі. }
procedure WriteTextTo(Fd: LongInt; const Text: string);
begin
  WriteSyscall(Fd, PChar(Text), Length(Text));
end;

procedure WriteLine(const Text: string);
begin
  WriteTextTo(1, Text);
  WriteTextTo(1, #10);
end;

procedure WriteErrLine(const Text: string);
begin
  WriteTextTo(2, Text);
  WriteTextTo(2, #10);
end;

function DigitStr(D: LongInt): string;
begin
  case D of
    0: DigitStr := '0';
    1: DigitStr := '1';
    2: DigitStr := '2';
    3: DigitStr := '3';
    4: DigitStr := '4';
    5: DigitStr := '5';
    6: DigitStr := '6';
    7: DigitStr := '7';
    8: DigitStr := '8';
    9: DigitStr := '9';
  else
    DigitStr := '?';
  end;
end;

function NumToStr(Value: LongInt): string;
var
  Digits: string;
  Negative: Boolean;
begin
  if Value = 0 then
  begin
    NumToStr := '0';
    Exit;
  end;
  Negative := Value < 0;
  if Negative then
    Value := -Value;
  Digits := '';
  while Value > 0 do
  begin
    Digits := DigitStr(Value mod 10) + Digits;
    Value := Value div 10;
  end;
  if Negative then
    Digits := '-' + Digits;
  NumToStr := Digits;
end;

{ SysUtils.FileExists -> open(2): шлях існує, якщо дескриптор відкрився. }
function FileExists(const Path: string): Boolean;
var
  Fd: LongInt;
begin
  Fd := OpenSyscall(PChar(Path), O_RDONLY, 0);
  FileExists := Fd >= 0;
  if Fd >= 0 then CloseSyscall(Fd);
end;

function Trim(const S: string): string;
var
  First, Last: LongInt;
begin
  First := 1;
  Last := Length(S);
  while (First <= Last) and (S[First] <= ' ') do Inc(First);
  while (Last >= First) and (S[Last] <= ' ') do Dec(Last);
  Trim := Copy(S, First, Last - First + 1);
end;

function ExtractFileName(const Path: string): string;
var
  I: LongInt;
begin
  ExtractFileName := Path;
  for I := Length(Path) downto 1 do
    if Path[I] = '/' then
    begin
      ExtractFileName := Copy(Path, I + 1, Length(Path) - I);
      Exit;
    end;
end;

function ExtractFilePath(const Path: string): string;
var
  I: LongInt;
begin
  ExtractFilePath := '';
  for I := Length(Path) downto 1 do
    if Path[I] = '/' then
    begin
      ExtractFilePath := Copy(Path, 1, I);
      Exit;
    end;
end;

function IncludeTrailingPathDelimiter(const Path: string): string;
begin
  if (Length(Path) > 0) and (Path[Length(Path)] = '/') then
    IncludeTrailingPathDelimiter := Path
  else
    IncludeTrailingPathDelimiter := Path + '/';
end;

function ExcludeTrailingPathDelimiter(const Path: string): string;
begin
  ExcludeTrailingPathDelimiter := Path;
  while (Length(ExcludeTrailingPathDelimiter) > 1) and
        (ExcludeTrailingPathDelimiter[Length(ExcludeTrailingPathDelimiter)] = '/') do
    ExcludeTrailingPathDelimiter := Copy(ExcludeTrailingPathDelimiter, 1,
      Length(ExcludeTrailingPathDelimiter) - 1);
end;

{ Заміна Format('%-24s'): доповнити пробілами до ширини. }
function PadRight(const Text: string; Width: LongInt): string;
begin
  PadRight := Text;
  while Length(PadRight) < Width do
    PadRight := PadRight + ' ';
end;

{ Аргументи - з /proc/self/cmdline: ParamStr/ParamCount живуть у System,
  якого в образі Кісточки немає. }
procedure ReadCommandLine;
var
  Fd, Total, Got, I: LongInt;
  Chunk: string;
begin
  Fd := OpenSyscall('/proc/self/cmdline', O_RDONLY, 0);
  if Fd < 0 then
    Halt(2);
  CommandLine := '';
  repeat
    SetLength(Chunk, CommandLineBytes);
    Got := ReadSyscall(Fd, PChar(Chunk), CommandLineBytes);
    if Got < 0 then
    begin
      CloseSyscall(Fd);
      Halt(2);
    end;
    if Got = 0 then Break;
    SetLength(Chunk, Got);
    CommandLine := CommandLine + Chunk;
    if Length(CommandLine) >= CommandLineBytes then
    begin
      CloseSyscall(Fd);
      Halt(2);
    end;
  until False;
  CloseSyscall(Fd);
  Total := Length(CommandLine);
  CommandArgCount := 0;
  I := 1;
  while I <= Total do
  begin
    if CommandArgCount >= MaxArguments then
      Halt(2);
    ArgumentOffsets[CommandArgCount] := I;
    while (I <= Total) and (CommandLine[I] <> #0) do
      Inc(I);
    ArgumentLengths[CommandArgCount] := I - ArgumentOffsets[CommandArgCount];
    Inc(CommandArgCount);
    Inc(I);
  end;
end;

function ArgumentText(Index: LongInt): string;
begin
  ArgumentText := '';
  if (Index < 0) or (Index >= CommandArgCount) then
    Exit;
  ArgumentText := Copy(CommandLine, ArgumentOffsets[Index],
    ArgumentLengths[Index]);
end;

{ SysUtils.GetEnvironmentVariable -> /proc/self/environ: записи NAME=VALUE
  через #0. }
function GetEnvironmentVariable(const Name: string): string;
var
  Fd, Total, Got, I, Start, Len, NameLen, K: LongInt;
  Chunk: string;
  Matches: Boolean;
begin
  GetEnvironmentVariable := '';
  Fd := OpenSyscall('/proc/self/environ', O_RDONLY, 0);
  if Fd < 0 then
    Exit;
  EnvironBuffer := '';
  repeat
    SetLength(Chunk, EnvironBytes);
    Got := ReadSyscall(Fd, PChar(Chunk), EnvironBytes);
    if Got <= 0 then
      Break;
    SetLength(Chunk, Got);
    EnvironBuffer := EnvironBuffer + Chunk;
    if Length(EnvironBuffer) >= EnvironBytes then
      Break;
  until False;
  CloseSyscall(Fd);
  Total := Length(EnvironBuffer);
  NameLen := Length(Name);
  I := 1;
  while I <= Total do
  begin
    Start := I;
    while (I <= Total) and (EnvironBuffer[I] <> #0) do
      Inc(I);
    Len := I - Start;
    if (Len > NameLen) and (EnvironBuffer[Start + NameLen] = '=') then
    begin
      Matches := True;
      for K := 0 to NameLen - 1 do
        if EnvironBuffer[Start + K] <> Name[K + 1] then
          Matches := False;
      if Matches then
      begin
        GetEnvironmentVariable := Copy(EnvironBuffer, Start + NameLen + 1,
          Len - NameLen - 1);
        Exit;
      end;
    end;
    Inc(I);
  end;
end;

{ SysUtils.FindFirst/FindNext -> getdents64(2): читає каталог і додає до
  FileItems повні шляхи *.pas і *.lpr. }
procedure ListDirectoryFiles(const Directory: string);
var
  Buffer: string;
  Fd, Got, Position, NameLength, Reclen, I: LongInt;
  Name, Tail: string;
begin
  Fd := OpenSyscall(PChar(Directory), O_RDONLY or O_DIRECTORY, 0);
  if Fd < 0 then
    Exit;
  repeat
    SetLength(Buffer, DirBufferBytes);
    Got := GetDentsSyscall(Fd, PChar(Buffer), DirBufferBytes);
    if Got <= 0 then
      Break;
    Position := 1;
    while Position <= Got do
    begin
      Reclen := Ord(Buffer[Position + DirEntryReclenOffset]) +
        Ord(Buffer[Position + DirEntryReclenOffset + 1]) * 256;
      if Reclen <= DirEntryNameOffset then
        Break;
      NameLength := Reclen - DirEntryNameOffset;
      I := 0;
      while (I < NameLength) and
            (Buffer[Position + DirEntryNameOffset + I] <> #0) do
        Inc(I);
      Name := Copy(Buffer, Position + DirEntryNameOffset, I);
      if (Length(Name) > 4) and (Name <> '.') and (Name <> '..') then
      begin
        Tail := Copy(Name, Length(Name) - 3, 4);
        if (Tail = '.pas') or (Tail = '.lpr') then
          ListAdd(FileItems, FileCount, Directory + Name);
      end;
      Inc(Position, Reclen);
    end;
  until False;
  CloseSyscall(Fd);
end;

{ Межа зі змінної середовища: порожньо - лишити усталену, '-' - вимкнути
  перевірку (серія самозбору міряє рух, а не абсолютну межу). }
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

{ Весь файл одним AnsiString: open(2), read(0), close(3) - як у драйвері
  kistochka.lpr і в koi8u_literals. Ні file-змінних, ні BlockRead. }
function ReadWholeFile(const Path: string): AnsiString;
const
  ChunkBytes = 65536;
var
  Fd, Got: LongInt;
  Chunk: string;
begin
  Result := '';
  Fd := OpenSyscall(PChar(Path), O_RDONLY, 0);
  if Fd < 0 then Exit;
  repeat
    SetLength(Chunk, ChunkBytes);
    Got := ReadSyscall(Fd, PChar(Chunk), ChunkBytes);
    if Got <= 0 then Break;
    SetLength(Chunk, Got);
    Result := Result + Chunk;
  until False;
  CloseSyscall(Fd);
end;

{ Джерело модуля з розгорнутими `⟨$I файл.inc⟩` з тієї самої теки: драйвер
  Кісточки включає їх так само, а без цього звіт бачив би неповний модуль.
  Рядки збираються вручну: кожен рядок джерела плюс #10, як давав Lines.Text. }
function ReadSource(const Path: string): AnsiString;
var
  Text, Line, Included: AnsiString;
  StartPos, EndPos, TextLen: LongInt;
  IncPath: string;
begin
  Result := '';
  Text := ReadWholeFile(Path);
  TextLen := Length(Text);
  StartPos := 1;
  while StartPos <= TextLen do
  begin
    EndPos := StartPos;
    while (EndPos <= TextLen) and (Text[EndPos] <> #10) do Inc(EndPos);
    Line := Copy(Text, StartPos, EndPos - StartPos);
    StartPos := EndPos + 1;
    if (Copy(Trim(Line), 1, 4) = '{$I ') and
       (Copy(Trim(Line), Length(Trim(Line)) - 4, 5) = '.inc}') then
    begin
      IncPath := ExtractFilePath(Path) + Copy(Trim(Line), 5, Length(Trim(Line)) - 5);
      if FileExists(IncPath) then
      begin
        Included := ReadWholeFile(IncPath);
        if (Included <> '') and (Included[Length(Included)] <> #10) then
          Included := Included + #10;
        Result := Result + Included + #10;
        Continue;
      end;
    end;
    Result := Result + Line + #10;
  end;
end;

function FloorFromEnv(const Name: string; Default: LongInt): LongInt;
var
  Raw: string;
  Value, I, Digit: LongInt;
  Valid: Boolean;
begin
  Result := Default;
  Raw := Trim(GetEnvironmentVariable(Name));
  if Raw = '' then Exit;
  if Raw = '-' then Exit(-1);
  Valid := Length(Raw) > 0;
  Value := 0;
  for I := 1 to Length(Raw) do
  begin
    Digit := Ord(Raw[I]) - Ord('0');
    if (Digit < 0) or (Digit > 9) then
      Valid := False
    else
      Value := Value * 10 + Digit;
  end;
  if Valid and (Value >= 0) then
    Result := Value;
end;

function CodeErrorName(Code: TCodeError): string;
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
procedure UsedNames(const Text: AnsiString;
  var Names: TReportList; var NameCount: LongInt);
var
  Cursor, NameOffset, NameLength: LongInt;
  Qualified: Boolean;
  Name: AnsiString;
begin
  NameCount := 0;
  Cursor := 0;
  while NextUsedUnit(PChar(Text), Length(Text), Cursor, NameOffset, NameLength,
    Qualified) do
  begin
    Name := Copy(Text, NameOffset + 1, NameLength);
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
  Candidate := IncludeTrailingPathDelimiter(Dir) + Name + '.pas';
  if FileExists(Candidate) then
    Exit(Candidate);
  for I := 0 to ExtraCount - 1 do
  begin
    Candidate := IncludeTrailingPathDelimiter(ExtraDirs[I]) + Name + '.pas';
    if FileExists(Candidate) then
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

function ProbeCodegen(const Dir, SourcePath: string; const SourceText: AnsiString;
  var Arena: TAstArena; Root: TAstNodeId; IsProgram: Boolean;
  out Error: TCodeError; out ErrorOffset, ErrorModule: LongInt;
  out ErrorSource: string; out ErrorLine: LongInt): Boolean;
var
  Source: PChar;
  SourceLength: LongInt;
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
  procedure LoadDeps(const Dir: string; const Text: AnsiString; Depth: LongInt);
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
      UsedNames(Text, Names, NameCount);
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
        DepSource := ReadSource(DepPath);
        LoadDeps(Dir, DepSource, Depth + 1);
        if Count >= KISTOCHKA_MAX_MODULES - 2 then Exit;
        DepSources[Count] := DepSource;
        if not ParseSourceWithAst(PChar(DepSources[Count]),
          Length(DepSources[Count]), DepArenas[Count], DepRoots[Count],
          DepError) then
        begin
          Inc(DepParseFailed);
          if DepFailedName = '' then
          begin
            DepFailedName := ExtractFileName(DepPath);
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
  Source := PChar(SourceText);
  SourceLength := Length(SourceText);
  Error := ceNone;
  ErrorOffset := 0;
  ErrorModule := -1;
  ErrorSource := '';
  ErrorLine := 0;
  { Для unit-а потрібна синтетична програма-споживач: сам unit програмою
    не є. Для .lpr навпаки - він уже програма, і обгортка зіпсувала б
    справжній заголовок. }
  ProgramSource := 'program KistochkaKernelCoverage; begin end.';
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
  LoadDeps(Dir, SourceText, 0);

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
  Result := ' (немає в дереві: ';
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
  Name := ExtractFileName(Path);
  SourceText := ReadSource(Path);
  if not ParseSourceWithAst(PChar(SourceText), Length(SourceText), ReportArena,
    Root, ParseError) then
  begin
    Inc(ParseBad);
    if Ord(ParseError.Code) <= High(ParseByCode) then
      Inc(ParseByCode[Ord(ParseError.Code)]);
    WriteLine('  parse NOT_YET ' + PadRight(Name, 24) + ' код ' +
      NumToStr(Ord(ParseError.Code)) + ', рядок ' + NumToStr(ParseError.Line));
    Exit;
  end;
  Inc(ParseOk);
  DepFailedName := '';
  DepFailedLine := 0;
  MissingCount := 0;
  if ProbeCodegen(Dir, Path, SourceText, ReportArena, Root,
    (ReportArena.Nodes[Root].Kind = akProgram),
    CodeError, ErrorOffset, ErrorModule, ErrorSource, ErrorLine) then
  begin
    Inc(CodegenOk);
    WriteLine('  codegen PASS    ' + PadRight(Name, 24));
  end
  else
  begin
    Inc(CodegenBad);
    Inc(CodegenByCode[CodeError]);
    if (CodeError = ceUnknownName) and (DepFailedName <> '') then
    begin
      Inc(DepBlockedModules);
      WriteLine('  codegen DEP_BLOCKED ' + PadRight(Name, 20) +
        ' залежність ' + DepFailedName + ' не розібрано, рядок ' +
        NumToStr(DepFailedLine));
    end
    else if ErrorSource <> '' then
      WriteLine('  codegen NOT_YET ' + PadRight(Name, 24) + ' ' +
        CodeErrorName(CodeError) + ', ' + ExtractFileName(ErrorSource) +
        ': рядок ' + NumToStr(ErrorLine) + ', байт ' + NumToStr(ErrorOffset) +
        ' (модуль ' + NumToStr(ErrorModule) + ')' + MissingSuffix)
    else
      { Зсув належить модулю-залежності, а не файлу під тестом. Друкувати
        його як "байт" без позначки означало б посилати читача шукати
        місце в чужому файлі: саме так байт 8435 лягав за кінець
        wsm.kheap.pas. }
      WriteLine('  codegen NOT_YET ' + PadRight(Name, 24) + ' ' +
        CodeErrorName(CodeError) + ', байт ' + NumToStr(ErrorOffset) +
        ' у залежності ' + NumToStr(ErrorModule) + MissingSuffix);
  end;
end;

var
  I: LongInt;
  Directory: string;
begin
  ReadCommandLine;
  if CommandArgCount < 2 then
  begin
    WriteLine('Використання: kistochka-kernel-report КАТАЛОГ [ЩЕ_КАТАЛОГ ...]');
    Halt(2);
  end;

  { Додаткові каталоги - тим, хто викликає: звіт не має вгадувати
    структуру дерева. }
  ExtraCount := 0;
  I := 2;
  while I < CommandArgCount do
  begin
    if ExtraCount >= MaxExtraDirs then
    begin
      WriteLine('Забагато каталогів пошуку (межа ' + NumToStr(MaxExtraDirs) + ')');
      Halt(2);
    end;
    ExtraDirs[ExtraCount] := ExcludeTrailingPathDelimiter(ArgumentText(I));
    Inc(ExtraCount);
    Inc(I);
  end;

  Directory := ExcludeTrailingPathDelimiter(ArgumentText(1));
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
    ListDirectoryFiles(IncludeTrailingPathDelimiter(Directory));
    ListSort(FileItems, FileCount);
    WriteLine('== Покриття Кісточки: ' + Directory + ' ==');
    for I := 0 to FileCount - 1 do
      OneFile(Directory, FileItems[I]);
  end;

  WriteLine('');
  WriteLine('parse:   ' + NumToStr(ParseOk) + '/' + NumToStr(ParseOk + ParseBad) +
    ' (відмов: ' + NumToStr(ParseBad) + ')');
  WriteLine('codegen: ' + NumToStr(CodegenOk) + '/' + NumToStr(ParseOk + ParseBad) +
    ' (не згенеровано: ' + NumToStr(CodegenBad + ParseBad) + ')');
  WriteLine('  parse peLexical=' + NumToStr(ParseByCode[1]) + ' peForbidden=' +
    NumToStr(ParseByCode[2]) + ' peUnexpected=' + NumToStr(ParseByCode[3]));
  WriteLine('  codegen ceUnsupported=' + NumToStr(CodegenByCode[ceUnsupported]) +
    ' ceUnknownName=' + NumToStr(CodegenByCode[ceUnknownName]) +
    ' ceTypeMismatch=' + NumToStr(CodegenByCode[ceTypeMismatch]));
  if (DepParseFailed > 0) or (DepMissing > 0) or (DepBlockedModules > 0) then
    WriteLine('  deps: не розібрано ' + NumToStr(DepParseFailed) +
      ', не знайдено ' + NumToStr(DepMissing) +
      '; через це ceUnknownName у ' + NumToStr(DepBlockedModules) + ' модулів');
  WriteLine('KISTOCHKA_KERNEL_COVERAGE parse=' + NumToStr(ParseOk) + '/' +
    NumToStr(ParseOk + ParseBad) + ' codegen=' + NumToStr(CodegenOk) + '/' +
    NumToStr(ParseOk + ParseBad));

  MinParse := FloorFromEnv('KISTOCHKA_COVERAGE_MIN_PARSE', MinimumParsed);
  MinCodegen := FloorFromEnv('KISTOCHKA_COVERAGE_MIN_CODEGEN', MinimumCodegen);
  if ((MinParse >= 0) and (ParseOk < MinParse)) or
     ((MinCodegen >= 0) and (CodegenOk < MinCodegen)) then
  begin
    WriteErrLine('Kistochka kernel coverage fell below the accepted floor');
    Halt(1);
  end;
end.
