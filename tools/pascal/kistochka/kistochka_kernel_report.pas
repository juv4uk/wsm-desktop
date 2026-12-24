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
  { Скануємо .pas та .lpr; фільтр є в CollectFiles. }
  { Скільки імен приймає власний список звіту: файли каталогу, імена з uses,
    імена, яких немає в дереві. Більше за корпус ядра з запасом. }
  MaxReportItems = 4096;
  O_RDONLY = 0;
  O_DIRECTORY = 65536;
  DirEntryReclenOffset = 16;
  DirEntryTypeOffset = 18;
  DirEntryNameOffset = 19;
  DtDir = 4;
  DirBufferBytes = 8192;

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
  { Імена з uses, яких немає в дереві. Збираються на один файл під тестом
    і друкуються в NOT_YET, щоб причина була зрозуміла. }

  MissingItems: TReportList;
  MissingCount: LongInt;
  FileItems: TReportList;
  FileCount: LongInt;
  { Межі на цей прогін. Корпус ядра і власні модулі Кісточки мають різні
    межі, тож виклик задає їх змінними середовища, а не перезбиранням. }
  MinParse, MinCodegen: LongInt;

{ Межа зі змінної середовища: порожньо - лишити усталену, '-' - вимкнути
  перевірку (серія самозбору міряє рух, а не абсолютну межу). }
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
  байт за байтом, латинські a-z згортаються в A-Z (так AnsiCompareText з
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


{ Ті самі Linux-системні виклики, які вже використовує
  kistochka_koi8u_literals.pas. }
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

function StripTrailingSlash(const Value: string): string;
begin
  Result := Value;
  while (Length(Result) > 1) and (Result[Length(Result)] = '/') do
    SetLength(Result, Length(Result) - 1);
end;

function AddTrailingSlash(const Value: string): string;
begin
  Result := Value;
  if Result = '' then
    Exit('/');
  if Result[Length(Result)] <> '/' then
    Result := Result + '/';
end;

function DirectoryPart(const Path: string): string;
var
  I: LongInt;
begin
  Result := '';
  for I := Length(Path) downto 1 do
    if Path[I] = '/' then
    begin
      Result := Copy(Path, 1, I);
      Exit;
    end;
end;

function FileNameOnly(const Path: string): string;
var
  I: LongInt;
begin
  Result := Path;
  for I := Length(Path) downto 1 do
    if Path[I] = '/' then
    begin
      Result := Copy(Path, I + 1, Length(Path) - I);
      Exit;
    end;
end;

function TrimText(const Value: AnsiString): AnsiString;
var
  First, Last: LongInt;
begin
  First := 1;
  Last := Length(Value);
  while (First <= Last) and (Value[First] <= ' ') do Inc(First);
  while (Last >= First) and (Value[Last] <= ' ') do Dec(Last);
  TrimText := Copy(Value, First, Last - First + 1);
end;

function FileExists(const Path: string): Boolean;
var
  Fd: LongInt;
begin
  Fd := OpenSyscall(PChar(Path), O_RDONLY, 0);
  FileExists := Fd >= 0;
  if Fd >= 0 then CloseSyscall(Fd);
end;

function IsPascalSource(const Name: AnsiString): Boolean;
var
  N: LongInt;
begin
  N := Length(Name);
  IsPascalSource := False;
  if N < 4 then Exit;
  IsPascalSource := (Copy(Name, N - 3, 4) = '.pas') or
    (Copy(Name, N - 3, 4) = '.lpr');
end;

procedure WritePadded(const Value: string; Width: LongInt);
var
  I: LongInt;
begin
  Write(Value);
  for I := Length(Value) + 1 to Width do Write(' ');
end;

procedure CollectFiles(const Directory: string);
var
  Buffer: TDirBuffer;
  Base: PByte;
  Fd, Got, Position, Reclen, NameLength, I: LongInt;
  EntryType: Byte;
  Name, Path: AnsiString;
begin
  Fd := OpenSyscall(PChar(Directory), O_RDONLY or O_DIRECTORY, 0);
  if Fd < 0 then Exit;
  Base := @Buffer[0];
  repeat
    Got := GetDentsSyscall(Fd, @Buffer[0], DirBufferBytes);
    if Got <= 0 then Break;
    Position := 0;
    while Position < Got do
    begin
      Reclen := LongInt(Base[Position + DirEntryReclenOffset]) +
        LongInt(Base[Position + DirEntryReclenOffset + 1]) * 256;
      if (Reclen <= DirEntryNameOffset) or (Position + Reclen > Got) then Break;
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
      if (EntryType <> DtDir) and IsPascalSource(Name) then
      begin
        Path := AddTrailingSlash(Directory) + Name;
        ListAdd(FileItems, FileCount, Path);
      end;
      Inc(Position, Reclen);
    end;
  until False;
  CloseSyscall(Fd);
end;


{ Читаємо блоками; якщо рядок виріс, отримуємо його адресу заново. }
function ReadWholeFile(const Path: string): AnsiString;
const
  ChunkBytes = 65536;
var
  Fd, Got, Total: LongInt;
  Buf: array[0..ChunkBytes - 1] of Byte;
  Dest: PChar;
begin
  Result := '';
  Fd := OpenSyscall(PChar(Path), O_RDONLY, 0);
  if Fd < 0 then Exit;
  Total := 0;
  SetLength(Result, ChunkBytes);
  repeat
    Got := ReadSyscall(Fd, @Buf[0], ChunkBytes);
    if Got < 0 then
    begin
      Total := 0;
      Break;
    end;
    if Got = 0 then Break;
    if Total + Got > Length(Result) then
      SetLength(Result, (Total + Got) * 2);
    Dest := PChar(Result);
    Move(Buf[0], Dest[Total], Got);
    Inc(Total, Got);
  until False;
  CloseSyscall(Fd);
  SetLength(Result, Total);
end;

{ Джерело модуля з розгорнутими `⟨$I файл.inc⟩` з тієї самої теки: драйвер
  Кісточки включає їх так само, а без цього звіт бачив би неповний модуль.
  Рядки збираються вручну: кожен рядок джерела плюс #10, як давав Lines.Text. }
function ReadSource(const Path: string): AnsiString;
var
  Text, Line, Included, Trimmed: AnsiString;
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
    Trimmed := TrimText(Line);
    if (Length(Trimmed) >= 9) and
       (Copy(Trimmed, 1, 4) = '{$I ') and
       (Copy(Trimmed, Length(Trimmed) - 4, 5) = '.inc}') then
    begin
      IncPath := DirectoryPart(Path) + Copy(Trimmed, 5, Length(Trimmed) - 5);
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

{ Inherited Linux environment: NUL-separated NAME=VALUE records. }
function EnvironmentValue(const Name: string): string;
var
  EnvironmentText: AnsiString;
  StartPos, EndPos, NameLength: LongInt;
begin
  Result := '';
  EnvironmentText := ReadWholeFile('/proc/self/environ');
  NameLength := Length(Name);
  StartPos := 1;
  while StartPos <= Length(EnvironmentText) do
  begin
    EndPos := StartPos;
    while (EndPos <= Length(EnvironmentText)) and
      (EnvironmentText[EndPos] <> #0) do Inc(EndPos);
    if EndPos - StartPos > NameLength then
      if Copy(EnvironmentText, StartPos, NameLength) = Name then
        if EnvironmentText[StartPos + NameLength] = '=' then
        begin
          Result := Copy(EnvironmentText, StartPos + NameLength + 1,
            EndPos - StartPos - NameLength - 1);
          Exit;
        end;
    StartPos := EndPos + 1;
  end;
end;

function FloorFromEnv(const Name: string; Default: LongInt): LongInt;
var
  Raw: string;
  Value, Code: LongInt;
begin
  Result := Default;
  Raw := TrimText(EnvironmentValue(Name));
  if Raw = '' then Exit;
  if Raw = '-' then Exit(-1);
  Val(Raw, Value, Code);
  if (Code = 0) and (Value >= 0) then Result := Value;
end;

function CodeErrorName(Code: TCodeError): ShortString;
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
  Result := '';
  Candidate := AddTrailingSlash(Dir) + Name + '.pas';
  if FileExists(Candidate) then
    Exit(Candidate);
  for I := 0 to ExtraCount - 1 do
  begin
    Candidate := AddTrailingSlash(ExtraDirs[I]) + Name + '.pas';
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
          { Модуль не знайдено в каталогах пошуку: це справжня межа.
            Запам'ятовуємо ім'я, щоб рядок NOT_YET назвав причину. }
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
            DepFailedName := FileNameOnly(DepPath);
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
  Name := FileNameOnly(Path);
  SourceText := ReadSource(Path);
  if not ParseSourceWithAst(PChar(SourceText), Length(SourceText), ReportArena,
    Root, ParseError) then
  begin
    Inc(ParseBad);
    if Ord(ParseError.Code) <= High(ParseByCode) then
      Inc(ParseByCode[Ord(ParseError.Code)]);
    Write('  parse NOT_YET '); WritePadded(Name, 24); Write(' код ');
    Write(Ord(ParseError.Code)); Write(', рядок '); WriteLn(ParseError.Line);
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
    Write('  codegen PASS    '); WritePadded(Name, 24); WriteLn;
  end
  else
  begin
    Inc(CodegenBad);
    Inc(CodegenByCode[CodeError]);
    if (CodeError = ceUnknownName) and (DepFailedName <> '') then
    begin
      Inc(DepBlockedModules);
      Write('  codegen DEP_BLOCKED '); WritePadded(Name, 20);
      Write(' залежність '); Write(DepFailedName);
      Write(' не розібрано, рядок '); WriteLn(DepFailedLine);
    end
    else if ErrorSource <> '' then
    begin
      Write('  codegen NOT_YET '); WritePadded(Name, 24); Write(' ');
      Write(CodeErrorName(CodeError)); Write(', '); Write(FileNameOnly(ErrorSource));
      Write(': рядок '); Write(ErrorLine); Write(', байт '); Write(ErrorOffset);
      Write(' (модуль '); Write(ErrorModule); Write(')');
      Write(MissingSuffix); WriteLn;
    end
    else
      { Зсув належить модулю-залежності, а не файлу під тестом. Друкувати
        його як "байт" без позначки означало б посилати читача шукати
        місце в чужому файлі: саме так байт 8435 лягав за кінець
        wsm.kheap.pas. }
      begin
        Write('  codegen NOT_YET '); WritePadded(Name, 24); Write(' ');
        Write(CodeErrorName(CodeError)); Write(', байт '); Write(ErrorOffset);
        Write(' у залежності '); Write(ErrorModule); Write(MissingSuffix); WriteLn;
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
    ExtraDirs[ExtraCount] := StripTrailingSlash(ParamStr(I));
    Inc(ExtraCount);
    Inc(I);
  end;

  Directory := StripTrailingSlash(ParamStr(1));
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
    { Збираємо .pas і .lpr через getdents64; сортування нижче фіксує порядок. }
    CollectFiles(Directory);
    ListSort(FileItems, FileCount);
    WriteLn('== Покриття Кісточки: ', Directory, ' ==');
    for I := 0 to FileCount - 1 do
      OneFile(Directory, FileItems[I]);
  end;

  WriteLn;
  Write('parse:   '); Write(ParseOk); Write('/'); Write(ParseOk + ParseBad);
  Write(' (відмов: '); Write(ParseBad); WriteLn(')');
  Write('codegen: '); Write(CodegenOk); Write('/'); Write(ParseOk + ParseBad);
  Write(' (не згенеровано: '); Write(CodegenBad + ParseBad); WriteLn(')');
  Write('  parse peLexical='); Write(ParseByCode[1]); Write(' peForbidden=');
  Write(ParseByCode[2]); Write(' peUnexpected='); WriteLn(ParseByCode[3]);
  Write('  codegen ceUnsupported='); Write(CodegenByCode[ceUnsupported]);
  Write(' ceUnknownName='); Write(CodegenByCode[ceUnknownName]);
  Write(' ceTypeMismatch='); WriteLn(CodegenByCode[ceTypeMismatch]);
  if (DepParseFailed > 0) or (DepMissing > 0) or (DepBlockedModules > 0) then
  begin
    Write('  deps: не розібрано '); Write(DepParseFailed); Write(', не знайдено ');
    Write(DepMissing); Write('; через це ceUnknownName у ');
    Write(DepBlockedModules); WriteLn(' модулів');
  end;
  Write('KISTOCHKA_KERNEL_COVERAGE parse='); Write(ParseOk); Write('/');
  Write(ParseOk + ParseBad); Write(' codegen='); Write(CodegenOk); Write('/');
  WriteLn(ParseOk + ParseBad);

  MinParse := FloorFromEnv('KISTOCHKA_COVERAGE_MIN_PARSE', MinimumParsed);
  MinCodegen := FloorFromEnv('KISTOCHKA_COVERAGE_MIN_CODEGEN', MinimumCodegen);
  if ((MinParse >= 0) and (ParseOk < MinParse)) or
     ((MinCodegen >= 0) and (CodegenOk < MinCodegen)) then
  begin
    WriteLn(StdErr, 'Kistochka kernel coverage fell below the accepted floor');
    Halt(1);
  end;
end.
