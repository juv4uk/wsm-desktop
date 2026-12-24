{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Звіт покриття джерел ядра Кісточкою.

  Рахує окремо синтаксичний розбір і генерацію ELF64 для кожного unit.
  Unit перевіряється разом із мінімальною програмою-споживачем: так
  GenerateElfModules проходить справжній шлях backend, а не відмовляє
  лише тому, що окремий unit не є програмою.

  Використання: kistochka-kernel-report КАТАЛОГ }
program kistochka_kernel_report;

{$mode fpc}{$H+}{$J-}{$asmmode intel}{$CODEPAGE UTF8}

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
  ProbeProgramText = 'program KistochkaKernelCoverage; begin end.';
  { Скільки додаткових каталогів пошуку unit-ів приймаємо. }
  MaxExtraDirs = 8;
  { Скільки імен приймає власний список звіту: файли каталогу, імена з uses,
    імена, яких немає в дереві. Більше за корпус ядра з запасом. }
  MaxReportItems = 4096;
  O_RDONLY = 0;
  O_DIRECTORY = 65536;
  DirBufferBytes = 8192;
  EnvBufferBytes = 32768;
  DirEntryReclenOffset = 16;
  DirEntryTypeOffset = 18;
  DirEntryNameOffset = 19;
  DtDirectory = 4;

type
  TDirBuffer = array[0..DirBufferBytes - 1] of Byte;
  TEnvBuffer = array[0..EnvBufferBytes - 1] of Char;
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
  DirBuffer: TDirBuffer;
  EnvBuffer: TEnvBuffer;

{ Межа зі змінної середовища: порожньо - лишити усталену, '-' - вимкнути
  перевірку (серія самозбору міряє рух, а не абсолютну межу). }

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

function GetDentsSyscall(Fd: LongInt; Buffer: Pointer; Count: LongInt): LongInt;
  assembler; nostackframe;
asm
  mov rax, 217
  syscall
  ret
end;

function PathExists(const Path: string): Boolean;
var
  Fd: LongInt;
begin
  PathExists := False;
  Fd := OpenSyscall(PChar(Path), O_RDONLY, 0);
  if Fd >= 0 then
  begin
    CloseSyscall(Fd);
    PathExists := True;
  end;
end;

function IncludeTrailingPathDelimiter(const Path: string): string;
begin
  IncludeTrailingPathDelimiter := Path;
  if Length(IncludeTrailingPathDelimiter) = 0 then
    IncludeTrailingPathDelimiter := '/'
  else if IncludeTrailingPathDelimiter[Length(IncludeTrailingPathDelimiter)] <> '/' then
    IncludeTrailingPathDelimiter := IncludeTrailingPathDelimiter + '/';
end;

function ExcludeTrailingPathDelimiter(const Path: string): string;
begin
  ExcludeTrailingPathDelimiter := Path;
  while Length(ExcludeTrailingPathDelimiter) > 1 do
  begin
    if ExcludeTrailingPathDelimiter[Length(ExcludeTrailingPathDelimiter)] <> '/' then Break;
    SetLength(ExcludeTrailingPathDelimiter, Length(ExcludeTrailingPathDelimiter) - 1);
  end;
end;

function ExtractFilePath(const Path: string): string;
var I: LongInt;
begin
  ExtractFilePath := '';
  I := Length(Path);
  while I > 0 do
  begin
    if Path[I] = '/' then
    begin
      ExtractFilePath := Copy(Path, 1, I);
      Exit;
    end;
    Dec(I);
  end;
end;

function ExtractFileName(const Path: string): string;
var I: LongInt;
begin
  ExtractFileName := Path;
  I := Length(Path);
  while I > 0 do
  begin
    if Path[I] = '/' then
    begin
      ExtractFileName := Copy(Path, I + 1, Length(Path) - I);
      Exit;
    end;
    Dec(I);
  end;
end;

function TrimText(const Value: string): string;
var First, Last: LongInt;
begin
  First := 1;
  Last := Length(Value);
  while First <= Last do
  begin
    if (Value[First] <> ' ') and (Value[First] <> #9) and
       (Value[First] <> #10) and (Value[First] <> #13) then Break;
    Inc(First);
  end;
  while Last >= First do
  begin
    if (Value[Last] <> ' ') and (Value[Last] <> #9) and
       (Value[Last] <> #10) and (Value[Last] <> #13) then Break;
    Dec(Last);
  end;
  TrimText := Copy(Value, First, Last - First + 1);
end;

function ReadEnvironmentValue(const Name: string): string;
var Fd, Total, Got, StartPos, EndPos, I, NameLength, ValueLength: LongInt;
  Match: Boolean;
  ValuePtr: PChar;
begin
  ReadEnvironmentValue := '';
  Fd := OpenSyscall(PChar('/proc/self/environ'), O_RDONLY, 0);
  if Fd < 0 then Exit;
  Total := 0;
  repeat
    Got := ReadSyscall(Fd, @EnvBuffer[Total], EnvBufferBytes - Total);
    if Got < 0 then
    begin
      CloseSyscall(Fd);
      Exit;
    end;
    if Got = 0 then Break;
    Inc(Total, Got);
    if Total >= EnvBufferBytes then
    begin
      CloseSyscall(Fd);
      Halt(2);
    end;
  until False;
  CloseSyscall(Fd);
  NameLength := Length(Name);
  StartPos := 0;
  while StartPos < Total do
  begin
    EndPos := StartPos;
    while (EndPos < Total) and (EnvBuffer[EndPos] <> #0) do Inc(EndPos);
    if EndPos - StartPos > NameLength then
    begin
      Match := True;
      for I := 1 to NameLength do
        if EnvBuffer[StartPos + I - 1] <> Name[I] then Match := False;
      if Match and (EnvBuffer[StartPos + NameLength] = '=') then
      begin
        ValueLength := EndPos - StartPos - NameLength - 1;
        SetLength(ReadEnvironmentValue, ValueLength);
        if ValueLength > 0 then
        begin
          ValuePtr := PChar(ReadEnvironmentValue);
          Move(EnvBuffer[StartPos + NameLength + 1], ValuePtr^, ValueLength);
        end;
        Exit;
      end;
    end;
    StartPos := EndPos + 1;
  end;
end;

function HasSuffix(const Value, Suffix: string): Boolean;
begin
  HasSuffix := False;
  if Length(Value) < Length(Suffix) then Exit;
  HasSuffix := Copy(Value, Length(Value) - Length(Suffix) + 1, Length(Suffix)) = Suffix;
end;

procedure WritePadded(const Value: string; Width: LongInt);
var I: LongInt;
begin
  Write(Value);
  for I := Length(Value) + 1 to Width do Write(' ');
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


function ScanFiles(const Directory: string): Boolean;
var Fd, Got, Offset, RecordLength, NamePos: LongInt;
  EntryName, FullPath: string;
begin
  ScanFiles := False;
  FileCount := 0;
  Fd := OpenSyscall(PChar(IncludeTrailingPathDelimiter(Directory)),
    O_RDONLY or O_DIRECTORY, 0);
  if Fd < 0 then Exit;
  ScanFiles := True;
  repeat
    Got := GetDentsSyscall(Fd, @DirBuffer[0], DirBufferBytes);
    if Got < 0 then
    begin
      ScanFiles := False;
      Break;
    end;
    if Got = 0 then Break;
    Offset := 0;
    while Offset < Got do
    begin
      if Offset + DirEntryNameOffset >= Got then
      begin
        ScanFiles := False;
        Break;
      end;
      RecordLength := LongInt(DirBuffer[Offset + DirEntryReclenOffset]) +
        (LongInt(DirBuffer[Offset + DirEntryReclenOffset + 1]) shl 8);
      if (RecordLength < DirEntryNameOffset + 1) or
         (Offset + RecordLength > Got) then
      begin
        ScanFiles := False;
        Break;
      end;
      EntryName := '';
      NamePos := Offset + DirEntryNameOffset;
      while (NamePos < Offset + RecordLength) and (DirBuffer[NamePos] <> 0) do
      begin
        EntryName := EntryName + Chr(DirBuffer[NamePos]);
        Inc(NamePos);
      end;
      if (DirBuffer[Offset + DirEntryTypeOffset] <> DtDirectory) and
         (HasSuffix(EntryName, '.pas') or HasSuffix(EntryName, '.lpr')) then
      begin
        FullPath := IncludeTrailingPathDelimiter(Directory) + EntryName;
        ListAdd(FileItems, FileCount, FullPath);
      end;
      Inc(Offset, RecordLength);
    end;
    if not ScanFiles then Break;
  until Got = 0;
  CloseSyscall(Fd);
end;

{ Весь файл одним AnsiString. Читання й перевірка шляху - без SysUtils. }
function ReadWholeFile(const Path: string): AnsiString;
const
  ChunkBytes = 65536;
var
  F: file;
  Buf: array[0..ChunkBytes - 1] of Byte;
  Got, Total: LongInt;
begin
  ReadWholeFile := '';
  Total := 0;
  Assign(F, Path);
  {$I-} Reset(F, 1); {$I+}
  if IOResult <> 0 then Exit;
  SetLength(ReadWholeFile, ChunkBytes);
  repeat
    BlockRead(F, Buf, ChunkBytes, Got);
    if Got > 0 then
    begin
      if Total + Got > Length(ReadWholeFile) then
        SetLength(ReadWholeFile, (Total + Got) * 2);
      Move(Buf[0], PChar(ReadWholeFile)[Total], Got);
      Inc(Total, Got);
    end;
  until Got = 0;
  Close(F);
  SetLength(ReadWholeFile, Total);
end;

{ Джерело модуля з розгорнутими `⟨$I файл.inc⟩` з тієї самої теки: драйвер
  Кісточки включає їх так само, а без цього звіт бачив би неповний модуль.
  Рядки збираються вручну: кожен рядок джерела плюс #10, як давав Lines.Text. }
function ReadSource(const Path: string): AnsiString;
var
  Text, Line, Included, CleanLine: AnsiString;
  StartPos, EndPos, TextLen: LongInt;
  IncPath: string;
begin
  ReadSource := '';
  Text := ReadWholeFile(Path);
  TextLen := Length(Text);
  StartPos := 1;
  while StartPos <= TextLen do
  begin
    EndPos := StartPos;
    while (EndPos <= TextLen) and (Text[EndPos] <> #10) do Inc(EndPos);
    Line := Copy(Text, StartPos, EndPos - StartPos);
    StartPos := EndPos + 1;
    CleanLine := TrimText(Line);
    if (Length(CleanLine) >= 9) and (Copy(CleanLine, 1, 4) = '{$I ') and
       (Copy(CleanLine, Length(CleanLine) - 4, 5) = '.inc}') then
    begin
      IncPath := ExtractFilePath(Path) + Copy(CleanLine, 5, Length(CleanLine) - 5);
      if PathExists(IncPath) then
      begin
        Included := ReadWholeFile(IncPath);
        if (Included <> '') and (Included[Length(Included)] <> #10) then
          Included := Included + #10;
        ReadSource := ReadSource + Included + #10;
        Continue;
      end;
    end;
    ReadSource := ReadSource + Line + #10;
  end;
end;

function FloorFromEnv(const Name: string; Default: LongInt): LongInt;
var
  Raw: string;
  Value, Code: LongInt;
begin
  FloorFromEnv := Default;
  Raw := TrimText(ReadEnvironmentValue(Name));
  if Raw = '' then Exit;
  if Raw = '-' then begin FloorFromEnv := -1; Exit; end;
  Val(Raw, Value, Code);
  if (Code = 0) and (Value >= 0) then
    FloorFromEnv := Value;
end;

function CodeErrorName(Code: TCodeError): ShortString;
begin
  case Code of
    ceNotProgram: CodeErrorName := 'ceNotProgram';
    ceUnsupported: CodeErrorName := 'ceUnsupported';
    ceUnknownName: CodeErrorName := 'ceUnknownName';
    ceDuplicateName: CodeErrorName := 'ceDuplicateName';
    ceTypeMismatch: CodeErrorName := 'ceTypeMismatch';
    ceNumberRange: CodeErrorName := 'ceNumberRange';
    ceTooLarge: CodeErrorName := 'ceTooLarge';
  else
    CodeErrorName := 'ceNone';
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
begin
  NameCount := 0;
  Cursor := 0;
  while NextUsedUnit(Source, SourceLength, Cursor, NameOffset, NameLength,
    Qualified) do
  begin
    Name := '';
    for K := 1 to NameLength do
      Name := Name + Source[NameOffset + K - 1];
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
  DepFileFor := '';
  Candidate := IncludeTrailingPathDelimiter(Dir) + Name + '.pas';
  if PathExists(Candidate) then
    begin DepFileFor := Candidate; Exit; end;
  for I := 0 to ExtraCount - 1 do
  begin
    Candidate := IncludeTrailingPathDelimiter(ExtraDirs[I]) + Name + '.pas';
    if PathExists(Candidate) then
      begin DepFileFor := Candidate; Exit; end;
  end;
end;

function SourceLineAt(Source: PChar; SourceLength, Offset: LongInt): LongInt;
var
  I, Limit: LongInt;
begin
  SourceLineAt := 0;
  if (Source = nil) or (Offset < 0) then
    Exit;
  Limit := Offset;
  if Limit > SourceLength then
    Limit := SourceLength;
  SourceLineAt := 1;
  I := 0;
  while I < Limit do
  begin
    if Source[I] = #10 then
      Inc(SourceLineAt);
    Inc(I);
  end;
end;

function ProbeCodegen(const Dir, SourcePath: string; Source: PChar;
  SourceLength: LongInt;
  var Arena: TAstArena; Root: TAstNodeId; IsProgram: Boolean;
  var Error: TCodeError; var ErrorOffset, ErrorModule: LongInt;
  var ErrorSource: string; var ErrorLine: LongInt): Boolean;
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
      UsedNames(PChar(Text), Length(Text), Names, NameCount);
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
  ProbeCodegen := False;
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
  LoadDeps(Dir, AnsiString(Source), 0);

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

  ProbeCodegen := GenerateElfModules(Modules, Count, Image, ImageLength, Error,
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
  MissingSuffix := '';
  if MissingCount = 0 then Exit;
  MissingSuffix := ' (немає в дереві: ';
  for I := 0 to MissingCount - 1 do
  begin
    if I > 0 then MissingSuffix := MissingSuffix + ', ';
    MissingSuffix := MissingSuffix + MissingItems[I];
  end;
  MissingSuffix := MissingSuffix + ')';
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
    Write('  parse NOT_YET ');
    WritePadded(Name, 24);
    WriteLn(' код ', Ord(ParseError.Code), ', рядок ', ParseError.Line);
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
    Write('  codegen PASS    ');
    WritePadded(Name, 24);
    WriteLn;
  end
  else
  begin
    Inc(CodegenBad);
    Inc(CodegenByCode[CodeError]);
    if (CodeError = ceUnknownName) and (DepFailedName <> '') then
    begin
      Inc(DepBlockedModules);
      Write('  codegen DEP_BLOCKED ');
      WritePadded(Name, 20);
      WriteLn(' залежність ', DepFailedName, ' не розібрано, рядок ', DepFailedLine);
    end
    else if ErrorSource <> '' then
    begin
      Write('  codegen NOT_YET ');
      WritePadded(Name, 24);
      WriteLn(' ', CodeErrorName(CodeError), ', ', ExtractFileName(ErrorSource),
        ': рядок ', ErrorLine, ', байт ', ErrorOffset, ' (модуль ', ErrorModule,
        ')', MissingSuffix);
    end
    else
    begin
      Write('  codegen NOT_YET ');
      WritePadded(Name, 24);
      WriteLn(' ', CodeErrorName(CodeError), ', байт ', ErrorOffset,
        ' у залежності ', ErrorModule, MissingSuffix);
    end;
  end;
end;

var
  I: LongInt;
  Directory: string;
begin
  if ParamCount < 1 then
  begin
    WriteLn('Використання: kistochka-kernel-report КАТАЛОГ [ЩЕ_КАТАЛОГ ...]');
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
      WriteLn('Забагато каталогів пошуку (межа ', MaxExtraDirs, ')');
      Halt(2);
    end;
    ExtraDirs[ExtraCount] := ExcludeTrailingPathDelimiter(ParamStr(I));
    Inc(ExtraCount);
    Inc(I);
  end;

  Directory := ExcludeTrailingPathDelimiter(ParamStr(1));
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
    if not ScanFiles(Directory) then
    begin
      WriteLn(StdErr, 'Не вдалося прочитати каталог: ', Directory);
      Halt(2);
    end;
    ListSort(FileItems, FileCount);
    WriteLn('== Покриття Кісточки: ', Directory, ' ==');
    for I := 0 to FileCount - 1 do
      OneFile(Directory, FileItems[I]);
  end;

  WriteLn;
  WriteLn('parse:   ', ParseOk, '/', ParseOk + ParseBad, ' (відмов: ', ParseBad, ')');
  WriteLn('codegen: ', CodegenOk, '/', ParseOk + ParseBad,
    ' (не згенеровано: ', CodegenBad + ParseBad, ')');
  WriteLn('  parse peLexical=', ParseByCode[1], ' peForbidden=', ParseByCode[2],
    ' peUnexpected=', ParseByCode[3]);
  WriteLn('  codegen ceUnsupported=', CodegenByCode[ceUnsupported],
    ' ceUnknownName=', CodegenByCode[ceUnknownName],
    ' ceTypeMismatch=', CodegenByCode[ceTypeMismatch]);
  if (DepParseFailed > 0) or (DepMissing > 0) or (DepBlockedModules > 0) then
    WriteLn('  deps: не розібрано ', DepParseFailed, ', не знайдено ', DepMissing,
      '; через це ceUnknownName у ', DepBlockedModules, ' модулів');
  WriteLn('KISTOCHKA_KERNEL_COVERAGE parse=', ParseOk, '/',
    ParseOk + ParseBad, ' codegen=', CodegenOk, '/', ParseOk + ParseBad);

  MinParse := FloorFromEnv('KISTOCHKA_COVERAGE_MIN_PARSE', MinimumParsed);
  MinCodegen := FloorFromEnv('KISTOCHKA_COVERAGE_MIN_CODEGEN', MinimumCodegen);
  if ((MinParse >= 0) and (ParseOk < MinParse)) or
     ((MinCodegen >= 0) and (CodegenOk < MinCodegen)) then
  begin
    WriteLn(StdErr, 'Kistochka kernel coverage fell below the accepted floor');
    Halt(1);
  end;
end.
