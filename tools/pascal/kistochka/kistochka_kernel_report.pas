{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$H+}{$J-}{$asmmode intel}{$CODEPAGE UTF8}
{ Звіт покриття джерел ядра Кісточкою.

  Рахує окремо синтаксичний розбір та кодогенерацію для кожного unit.
  Unit перевіряється разом із мінімальною програмою-споживачем: так
  GenerateElfModules проходить справжній шлях вибраного backend, а не
  відмовляє лише тому, що окремий unit не є програмою.

  Використання:
    kistochka-kernel-report КАТАЛОГ [ДОДАТКОВІ_КАТАЛОГИ ...]
    kistochka-kernel-report --uefi КАТАЛОГ [ДОДАТКОВІ_КАТАЛОГИ ...]
  Перший режим - ELF64/Linux, другий - PE32+/UEFI. Ціль встановлюється
  явно перед проходом, а не успадковується від попередньої компіляції. }
program kistochka_kernel_report;



{ Без SysUtils і cwstring (#2204): звіт - власне джерело Кісточки, тож він
  мусить лишатися в тій підмножині, яку Кісточка збирає сама. Файли
  читає open(2)/read(0)/close(3), каталог - getdents64(217), середовище -
  /proc/self/environ, як драйвер kistochka.lpr і kistochka.lpr.
  Кириличні підписи - UTF-8 байтами літералів: WriteLn пише їх напряму, без
  менеджера рядків cwstring. }
uses
  kistochka_ast, kistochka_lexer, kistochka_parser, kistochka_codegen;

const
  { Нижня межа на main: 38/39 unit розбираються, 20/39 проходять backend.
    Зменшення будь-якого числа блокує повний kistochka-selftest.
    Codegen піднято з 2 до 20 після того, як вкладена підпрограма дістала
    var/out-параметр обвідної: wsm.gop_surface.pas і wsm.crash_screen.pas
    перестали відмовляти, і за ними відкрилися ще шість модулів ядра. }
  MinimumParsed = 24;
  MinimumCodegen = 20;
  ProbeProgramText: string = 'program KistochkaKernelCoverage; begin end.';
  { Скільки додаткових каталогів пошуку unit-ів приймаємо. }
  MaxExtraDirs = 8;
  { Що сканувати: юніти й програми/драйвери. }
  ScanMasks: array[0..1] of string = ('*.pas', '*.lpr');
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
  PathBufferBytes = 1024;
  EnvironBytes = 65536;

type
  TParseErrorCounts = array[0..7] of LongInt;
  TCodeErrorCounts = array[TCodeError] of LongInt;
  TDirBuffer = array[0..DirBufferBytes - 1] of Byte;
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
  { Буфери сисколів: шлях із нулем у кінці та вміст /proc/self/environ. }
  PathBuffer: array[0..PathBufferBytes - 1] of Char;
  EnvironBuffer: array[0..EnvironBytes - 1] of Char;
  { Межі на цей прогін. Корпус ядра і власні модулі Кісточки мають різні
    межі, тож виклик задає їх змінними середовища, а не перезбиранням. }
  MinParse, MinCodegen: LongInt;

{ Межа зі змінної середовища: порожньо - лишити усталену, '-' - вимкнути
  перевірку (серія самозбору міряє рух, а не абсолютну межу). }
{ ---------- власний малий RTL замість SysUtils ---------- }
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

{ getdents64(2): номер 217. Той самий виклик, що й у kistochka.lpr. }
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
  if N > PathBufferBytes - 1 then
    N := PathBufferBytes - 1;
  for K := 1 to N do
    PathBuffer[K - 1] := Path[K];
  PathBuffer[N] := #0;
  PathZ := @PathBuffer[0];
end;

{ Конкатенація й Copy кладуть результат у тимчасову арену рамки, а вона
  зникає разом із рамкою: збережений такий рядок читав би вже чужі байти.
  Рядок, що живе довше за виклик (результат функції, елемент списку),
  мусить мати власний блок - його дає SetLength із купи. }
function Owned(const S: AnsiString): AnsiString;
var
  SP, DP: PChar;
begin
  Owned := '';
  SetLength(Owned, Length(S));
  if Length(S) = 0 then Exit;
  SP := PChar(S);
  DP := PChar(Owned);
  Move(SP[0], DP[0], Length(S));
end;

{ SysUtils.FileExists: шлях існує, якщо його вдається відкрити на читання. }
function FileExistsText(const Path: AnsiString): Boolean;
var
  Fd: LongInt;
begin
  Fd := OpenSyscall(PathZ(Path), O_RDONLY, 0);
  FileExistsText := Fd >= 0;
  if Fd >= 0 then CloseSyscall(Fd);
end;

{ SysUtils.Trim: відрізає байти <= пробілу з обох кінців. }
function TrimText(const S: AnsiString): AnsiString;
var
  First, Last: LongInt;
begin
  First := 1;
  Last := Length(S);
  while (First <= Last) and (S[First] <= ' ') do Inc(First);
  while (Last >= First) and (S[Last] <= ' ') do Dec(Last);
  TrimText := Owned(Copy(S, First, Last - First + 1));
end;

function ExtractFilePathText(const Path: AnsiString): AnsiString;
var
  I: LongInt;
begin
  ExtractFilePathText := '';
  for I := Length(Path) downto 1 do
    if Path[I] = '/' then
    begin
      ExtractFilePathText := Owned(Copy(Path, 1, I));
      Exit;
    end;
end;

function ExtractFileNameText(const Path: AnsiString): AnsiString;
var
  I: LongInt;
begin
  ExtractFileNameText := Owned(Path);
  for I := Length(Path) downto 1 do
    if Path[I] = '/' then
    begin
      ExtractFileNameText := Owned(Copy(Path, I + 1, Length(Path) - I));
      Exit;
    end;
end;

function IncludeSlash(const Path: AnsiString): AnsiString;
begin
  if (Length(Path) > 0) and (Path[Length(Path)] <> '/') then
    IncludeSlash := Owned(Path + '/')
  else
    IncludeSlash := Owned(Path);
end;

function ExcludeSlash(const Path: AnsiString): AnsiString;
begin
  ExcludeSlash := Owned(Path);
  while (Length(ExcludeSlash) > 1) and (ExcludeSlash[Length(ExcludeSlash)] = '/') do
    ExcludeSlash := Owned(Copy(ExcludeSlash, 1, Length(ExcludeSlash) - 1));
end;

{ SysUtils.GetEnvironmentVariable без SysUtils: /proc/self/environ - це
  записи NAME=VALUE, розділені #0. }
function EnvText(const Name: AnsiString): AnsiString;
var
  Fd, Total, Got, I, J, Start, PrefixLength: LongInt;
  Prefix: AnsiString;
  Match: Boolean;
  Ch: Char;
begin
  EnvText := '';
  Fd := OpenSyscall('/proc/self/environ', O_RDONLY, 0);
  if Fd < 0 then Exit;
  Total := 0;
  repeat
    Got := ReadSyscall(Fd, @EnvironBuffer[Total], EnvironBytes - Total);
    if Got <= 0 then Break;
    Inc(Total, Got);
  until Total >= EnvironBytes;
  CloseSyscall(Fd);
  Prefix := Name + '=';
  PrefixLength := Length(Prefix);
  I := 0;
  while I < Total do
  begin
    Start := I;
    while (I < Total) and (EnvironBuffer[I] <> #0) do Inc(I);
    if I - Start > PrefixLength then
    begin
      Match := True;
      for J := 1 to PrefixLength do
        if EnvironBuffer[Start + J - 1] <> Prefix[J] then Match := False;
      if Match then
      begin
        for J := Start + PrefixLength to I - 1 do
        begin
          Ch := EnvironBuffer[J];
          EnvText := EnvText + Ch;
        end;
        EnvText := Owned(EnvText);
        Exit;
      end;
    end;
    Inc(I);
  end;
end;

{ Val(Raw, Value, Code) для десяткового без знака: інших значень межі з
  середовища не мають. }
function ParseIntText(const Text: AnsiString; var Value: LongInt): Boolean;
var
  I: LongInt;
begin
  ParseIntText := False;
  Value := 0;
  if Length(Text) = 0 then Exit;
  for I := 1 to Length(Text) do
  begin
    if (Text[I] < '0') or (Text[I] > '9') then Exit;
    Value := Value * 10 + Ord(Text[I]) - Ord('0');
  end;
  ParseIntText := True;
end;

{ Заміна Format('%-Ns') для одного рядка: імена файлів - ASCII, тож ширина
  в байтах дорівнює ширині в символах. }
procedure WritePadded(const Text: AnsiString; Width: LongInt);
var
  K: LongInt;
begin
  Write(Text);
  for K := Length(Text) + 1 to Width do
    Write(' ');
end;

procedure WriteNumber(Value: LongInt);
begin
  if Value < 0 then
  begin
    Write('-');
    Value := -Value;
  end;
  if Value >= 10 then
    WriteNumber(Value div 10);
  Write(Chr(Ord('0') + Value mod 10));
end;

{ Чи кінчається ім'я на суфікс маски ('*.pas' -> '.pas'). }
function EndsWith(const Text, Suffix: AnsiString): Boolean;
var
  N, M: LongInt;
begin
  EndsWith := False;
  N := Length(Text);
  M := Length(Suffix);
  if N < M then Exit;
  EndsWith := Copy(Text, N - M + 1, M) = Suffix;
end;

function HasScanMask(const Name: AnsiString): Boolean;
var
  M: LongInt;
begin
  HasScanMask := False;
  for M := Low(ScanMasks) to High(ScanMasks) do
    if EndsWith(Name, Copy(ScanMasks[M], 2, Length(ScanMasks[M]) - 1)) then
    begin
      HasScanMask := True;
      Exit;
    end;
end;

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

{ Заміна FindFirst/FindNext/FindClose: один прохід getdents64 по каталогу.
  Імена збираються в FileItems, як раніше, і сортуються після сканування. }
procedure CollectDirectory(const Dir: AnsiString);
var
  Buffer: TDirBuffer;
  Base: PByte;
  Fd, Got, Position, NameLength, Reclen, I: LongInt;
  EntryType: Byte;
  Name: AnsiString;
begin
  Fd := OpenSyscall(PathZ(Dir), O_RDONLY or O_DIRECTORY, 0);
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
      if Reclen <= DirEntryNameOffset then Break;
      EntryType := Base[Position + DirEntryTypeOffset];
      NameLength := Reclen - DirEntryNameOffset;
      Name := '';
      I := 0;
      while (I < NameLength) and (Base[Position + DirEntryNameOffset + I] <> 0) do
      begin
        Name := Name + Chr(Base[Position + DirEntryNameOffset + I]);
        Inc(I);
      end;
      if (Name <> '.') and (Name <> '..') and (EntryType <> DtDir) and
         HasScanMask(Name) then
        ListAdd(FileItems, FileCount, Owned(IncludeSlash(Dir) + Name));
      Inc(Position, Reclen);
    end;
  until False;
  CloseSyscall(Fd);
end;

{ Той самий байтовий список, що давав TStringList, але без Classes. }

{ Весь файл одним AnsiString: FileExists - власний, читання - файлове RTL. }
function ReadWholeFile(const Path: string): AnsiString;
const
  ChunkBytes = 65536;
var
  F: file;
  Buf: array[0..ChunkBytes - 1] of Byte;
  Got, Total: LongInt;
  Data: PChar;
begin
  ReadWholeFile := '';
  Total := 0;
  Assign(F, Path);
  {$I-} Reset(F, 1); {$I+}
  if IOResult <> 0 then Exit;
  SetLength(ReadWholeFile, 4096);
  repeat
    BlockRead(F, Buf, ChunkBytes, Got);
    if Got > 0 then
    begin
      if Total + Got > Length(ReadWholeFile) then
        SetLength(ReadWholeFile, (Total + Got) * 2);
      Data := PChar(ReadWholeFile);
      Move(Buf[0], Data[Total], Got);
      Inc(Total, Got);
    end;
  until Got = 0;
  Close(F);
  SetLength(ReadWholeFile, Total);
end;

{ Джерело модуля з розгорнутими `⟨$I файл.inc⟩` з тієї самої теки: драйвер
  Кісточки включає їх так само, а без цього звіт бачив би неповний модуль.
  Рядки збираються вручну: кожен рядок джерела плюс #10, як давав Lines.Text.

  Два проходи: перший рахує довжину, другий пише в один блок SetLength.
  Конкатенація ріже AnsiString на 231 байті, а SetLength на кожен рядок
  з'їв би купу звіту (вона не звільняється), тож блок один на файл. }
function ReadSource(const Path: string): AnsiString;
var
  Text, Line, Included: AnsiString;
  StartPos, EndPos, TextLen, Total, OutPos: LongInt;
  IncPath: string;
  DP, SP: PChar;
begin
  ReadSource := '';
  Text := ReadWholeFile(Path);
  TextLen := Length(Text);

  Total := 0;
  StartPos := 1;
  while StartPos <= TextLen do
  begin
    EndPos := StartPos;
    while (EndPos <= TextLen) and (Text[EndPos] <> #10) do Inc(EndPos);
    Line := Copy(Text, StartPos, EndPos - StartPos);
    IncPath := '';
    if (Copy(TrimText(Line), 1, 4) = '{$I ') and
       (Copy(TrimText(Line), Length(TrimText(Line)) - 4, 5) = '.inc}') then
    begin
      IncPath := ExtractFilePathText(Path) +
        Copy(TrimText(Line), 5, Length(TrimText(Line)) - 5);
      if not FileExistsText(IncPath) then
        IncPath := '';
    end;
    if IncPath <> '' then
    begin
      Included := ReadWholeFile(IncPath);
      Inc(Total, Length(Included));
      if (Length(Included) > 0) and (Included[Length(Included)] <> #10) then
        Inc(Total);
      Inc(Total);
    end
    else
    begin
      Inc(Total, EndPos - StartPos);
      Inc(Total);
    end;
    StartPos := EndPos + 1;
  end;

  SetLength(ReadSource, Total);
  if Total = 0 then Exit;
  DP := PChar(ReadSource);
  OutPos := 0;
  StartPos := 1;
  while StartPos <= TextLen do
  begin
    EndPos := StartPos;
    while (EndPos <= TextLen) and (Text[EndPos] <> #10) do Inc(EndPos);
    Line := Copy(Text, StartPos, EndPos - StartPos);
    IncPath := '';
    if (Copy(TrimText(Line), 1, 4) = '{$I ') and
       (Copy(TrimText(Line), Length(TrimText(Line)) - 4, 5) = '.inc}') then
    begin
      IncPath := ExtractFilePathText(Path) +
        Copy(TrimText(Line), 5, Length(TrimText(Line)) - 5);
      if not FileExistsText(IncPath) then
        IncPath := '';
    end;
    if IncPath <> '' then
    begin
      Included := ReadWholeFile(IncPath);
      if Length(Included) > 0 then
      begin
        SP := PChar(Included);
        Move(SP[0], DP[OutPos], Length(Included));
        Inc(OutPos, Length(Included));
      end;
      if (Length(Included) > 0) and (Included[Length(Included)] <> #10) then
      begin
        DP[OutPos] := #10;
        Inc(OutPos);
      end;
      DP[OutPos] := #10;
      Inc(OutPos);
    end
    else
    begin
      if EndPos > StartPos then
      begin
        SP := PChar(Text);
        Move(SP[StartPos - 1], DP[OutPos], EndPos - StartPos);
        Inc(OutPos, EndPos - StartPos);
      end;
      DP[OutPos] := #10;
      Inc(OutPos);
    end;
    StartPos := EndPos + 1;
  end;
end;

function FloorFromEnv(const Name: string; Default: LongInt): LongInt;
var
  Raw: string;
  Value: LongInt;
begin
  FloorFromEnv := Default;
  Raw := TrimText(EnvText(Name));
  if Raw = '' then Exit;
  if Raw = '-' then
  begin
    FloorFromEnv := -1;
    Exit;
  end;
  if ParseIntText(Raw, Value) and (Value >= 0) then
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
      ListAdd(Names, NameCount, Owned(Name));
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
  Candidate := IncludeSlash(Dir) + Name + '.pas';
  if FileExistsText(Candidate) then
    begin
      DepFileFor := Owned(Candidate);
      Exit;
    end;
  for I := 0 to ExtraCount - 1 do
  begin
    Candidate := IncludeSlash(ExtraDirs[I]) + Name + '.pas';
    if FileExistsText(Candidate) then
      begin
      DepFileFor := Owned(Candidate);
      Exit;
    end;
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
        DepSource := ReadSource(DepPath);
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
            DepFailedName := ExtractFileNameText(DepPath);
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
  MissingSuffix := ' ('#$D0#$BD#$D0#$B5#$D0#$BC#$D0#$B0#$D1#$94' '#$D0#$B2' '#$D0#$B4#$D0#$B5#$D1#$80#$D0#$B5#$D0#$B2#$D1#$96': ';
  for I := 0 to MissingCount - 1 do
  begin
    if I > 0 then MissingSuffix := MissingSuffix + ', ';
    MissingSuffix := MissingSuffix + MissingItems[I];
  end;
  MissingSuffix := Owned(MissingSuffix + ')');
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
  Name := ExtractFileNameText(Path);
  SourceText := ReadSource(Path);
  if not ParseSourceWithAst(PChar(SourceText), Length(SourceText), ReportArena,
    Root, ParseError) then
  begin
    Inc(ParseBad);
    if Ord(ParseError.Code) <= High(ParseByCode) then
      Inc(ParseByCode[Ord(ParseError.Code)]);
    Write('  parse NOT_YET ');
    WritePadded(Name, 24);
    Write(' '#$D0#$BA#$D0#$BE#$D0#$B4' ');
    WriteNumber(Ord(ParseError.Code));
    Write(', '#$D1#$80#$D1#$8F#$D0#$B4#$D0#$BE#$D0#$BA' ');
    WriteNumber(ParseError.Line);
    WriteLn;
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
      Write(' '#$D0#$B7#$D0#$B0#$D0#$BB#$D0#$B5#$D0#$B6#$D0#$BD#$D1#$96#$D1#$81#$D1#$82#$D1#$8C' ', DepFailedName, ' '#$D0#$BD#$D0#$B5' '#$D1#$80#$D0#$BE#$D0#$B7#$D1#$96#$D0#$B1#$D1#$80#$D0#$B0#$D0#$BD#$D0#$BE', '#$D1#$80#$D1#$8F#$D0#$B4#$D0#$BE#$D0#$BA' ');
      WriteNumber(DepFailedLine);
      WriteLn;
    end
    else if ErrorSource <> '' then
    begin
      Write('  codegen NOT_YET ');
      WritePadded(Name, 24);
      Write(' ', CodeErrorName(CodeError), ', ',
        ExtractFileNameText(ErrorSource), ': '#$D1#$80#$D1#$8F#$D0#$B4#$D0#$BE#$D0#$BA' ');
      WriteNumber(ErrorLine);
      Write(', '#$D0#$B1#$D0#$B0#$D0#$B9#$D1#$82' ');
      WriteNumber(ErrorOffset);
      Write(' ('#$D0#$BC#$D0#$BE#$D0#$B4#$D1#$83#$D0#$BB#$D1#$8C' ');
      WriteNumber(ErrorModule);
      Write(')');
      Write(MissingSuffix);
      WriteLn;
    end
    else
      { Зсув належить модулю-залежності, а не файлу під тестом. Друкувати
        його як "байт" без позначки означало б посилати читача шукати
        місце в чужому файлі: саме так байт 8435 лягав за кінець
        wsm.kheap.pas. }
    begin
      Write('  codegen NOT_YET ');
      WritePadded(Name, 24);
      Write(' ', CodeErrorName(CodeError), ', '#$D0#$B1#$D0#$B0#$D0#$B9#$D1#$82' ');
      WriteNumber(ErrorOffset);
      Write(' '#$D1#$83' '#$D0#$B7#$D0#$B0#$D0#$BB#$D0#$B5#$D0#$B6#$D0#$BD#$D0#$BE#$D1#$81#$D1#$82#$D1#$96' ');
      WriteNumber(ErrorModule);
      Write(MissingSuffix);
      WriteLn;
    end;
  end;
end;

var
  I, DirectoryIndex: LongInt;
  Directory: string;
  Target: TCodeTarget;
begin
  if ParamCount < 1 then
  begin
    WriteLn('usage: kistochka-kernel-report [--uefi] DIRECTORY [EXTRA_DIR ...]');
    Halt(2);
  end;

  DirectoryIndex := 1;
  Target := ctLinux;
  Directory := ParamStr(1);
  if Directory = '--uefi' then
  begin
    Target := ctUefi;
    DirectoryIndex := 2;
  end;
  if DirectoryIndex > ParamCount then
  begin
    WriteLn('usage: kistochka-kernel-report [--uefi] DIRECTORY [EXTRA_DIR ...]');
    Halt(2);
  end;
  { Явно скидаємо глобальний backend-target перед кожним повним проходом. }
  SetCodeTarget(Target);

  { Додаткові каталоги - тим, хто викликає: звіт не має вгадувати
    структуру дерева. }
  ExtraCount := 0;
  I := DirectoryIndex + 1;
  while I <= ParamCount do
  begin
    if ExtraCount >= MaxExtraDirs then
    begin
      WriteLn(#$D0#$97#$D0#$B0#$D0#$B1#$D0#$B0#$D0#$B3#$D0#$B0#$D1#$82#$D0#$BE' '#$D0#$BA#$D0#$B0#$D1#$82#$D0#$B0#$D0#$BB#$D0#$BE#$D0#$B3#$D1#$96#$D0#$B2' '#$D0#$BF#$D0#$BE#$D1#$88#$D1#$83#$D0#$BA#$D1#$83' ('#$D0#$BC#$D0#$B5#$D0#$B6#$D0#$B0' ', MaxExtraDirs, ')');
      Halt(2);
    end;
    ExtraDirs[ExtraCount] := ExcludeSlash(ParamStr(I));
    Inc(ExtraCount);
    Inc(I);
  end;

  Directory := ExcludeSlash(ParamStr(DirectoryIndex));
  { Корпус ядра збирають із -dWSM_KERNEL (див. kernel/Makefile і крок
    «Зібрати всю систему одним make fpc-system»). Без цього символу
    Кісточка бере гілку vy_os_host, і звіт показував стіну
    «немає в дереві: SysUtils» там, де ядро насправді йде в vy_os_kernel.
    Міряємо ту конфігурацію, яку справді збирають. }
  { Тимчасово вимірюємо першу реальну межу ceTooLarge, без зміни її ліміту. }
  KISTOCHKA_CODEGEN_TRACE := True;
  LexerAddDefine('WSM_KERNEL');
  { ELF - це формат виходу, не ОС ядра. Реальне ядро збирається з -Tembedded,
    де FPC не визначає UNIX; не вмикаємо host-гілки лише через ctLinux. }
  LexerSetTargetUnix(False);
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
    CollectDirectory(Directory);
    ListSort(FileItems, FileCount);
    Write('== '#$D0#$9F#$D0#$BE#$D0#$BA#$D1#$80#$D0#$B8#$D1#$82#$D1#$82#$D1#$8F' '#$D0#$9A#$D1#$96#$D1#$81#$D1#$82#$D0#$BE#$D1#$87#$D0#$BA#$D0#$B8': [');
    if Target = ctUefi then
      Write('PE32+/UEFI')
    else
      Write('ELF64/Linux');
    Write(']: ', Directory, ' ==');
    WriteLn;
    for I := 0 to FileCount - 1 do
      OneFile(Directory, FileItems[I]);
  end;

  WriteLn;
  Write('parse:   ');
  WriteNumber(ParseOk);
  Write('/');
  WriteNumber(ParseOk + ParseBad);
  Write(' ('#$D0#$B2#$D1#$96#$D0#$B4#$D0#$BC#$D0#$BE#$D0#$B2': ');
  WriteNumber(ParseBad);
  WriteLn(')');
  Write('codegen: ');
  WriteNumber(CodegenOk);
  Write('/');
  WriteNumber(ParseOk + ParseBad);
  Write(' ('#$D0#$BD#$D0#$B5' '#$D0#$B7#$D0#$B3#$D0#$B5#$D0#$BD#$D0#$B5#$D1#$80#$D0#$BE#$D0#$B2#$D0#$B0#$D0#$BD#$D0#$BE': ');
  WriteNumber(CodegenBad + ParseBad);
  WriteLn(')');
  Write('  parse peLexical=');
  WriteNumber(ParseByCode[1]);
  Write(' peForbidden=');
  WriteNumber(ParseByCode[2]);
  Write(' peUnexpected=');
  WriteNumber(ParseByCode[3]);
  WriteLn;
  Write('  codegen ceUnsupported=');
  WriteNumber(CodegenByCode[ceUnsupported]);
  Write(' ceUnknownName=');
  WriteNumber(CodegenByCode[ceUnknownName]);
  Write(' ceTypeMismatch=');
  WriteNumber(CodegenByCode[ceTypeMismatch]);
  WriteLn;
  if (DepParseFailed > 0) or (DepMissing > 0) or (DepBlockedModules > 0) then
  begin
    Write('  deps: '#$D0#$BD#$D0#$B5' '#$D1#$80#$D0#$BE#$D0#$B7#$D1#$96#$D0#$B1#$D1#$80#$D0#$B0#$D0#$BD#$D0#$BE' ');
    WriteNumber(DepParseFailed);
    Write(', '#$D0#$BD#$D0#$B5' '#$D0#$B7#$D0#$BD#$D0#$B0#$D0#$B9#$D0#$B4#$D0#$B5#$D0#$BD#$D0#$BE' ');
    WriteNumber(DepMissing);
    Write('; '#$D1#$87#$D0#$B5#$D1#$80#$D0#$B5#$D0#$B7' '#$D1#$86#$D0#$B5' ceUnknownName '#$D1#$83' ');
    WriteNumber(DepBlockedModules);
    WriteLn(' '#$D0#$BC#$D0#$BE#$D0#$B4#$D1#$83#$D0#$BB#$D1#$96#$D0#$B2);
  end;
  Write('KISTOCHKA_KERNEL_COVERAGE target=');
  if Target = ctUefi then
    Write('uefi')
  else
    Write('linux');
  Write(' parse=');
  WriteNumber(ParseOk);
  Write('/');
  WriteNumber(ParseOk + ParseBad);
  Write(' codegen=');
  WriteNumber(CodegenOk);
  Write('/');
  WriteNumber(ParseOk + ParseBad);
  WriteLn;

  MinParse := FloorFromEnv('KISTOCHKA_COVERAGE_MIN_PARSE', MinimumParsed);
  MinCodegen := FloorFromEnv('KISTOCHKA_COVERAGE_MIN_CODEGEN', MinimumCodegen);
  if ((MinParse >= 0) and (ParseOk < MinParse)) or
     ((MinCodegen >= 0) and (CodegenOk < MinCodegen)) then
  begin
    WriteLn(StdErr, 'Kistochka kernel coverage fell below the accepted floor');
    Halt(1);
  end;
end.
