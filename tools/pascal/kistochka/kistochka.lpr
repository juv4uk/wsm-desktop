{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виконувана оболонка Кісточки: читає файл, перевіряє граматику й будує AST;
  з -o збирає ELF разом з усіма модулями з uses (шукає їх поруч із програмою
  та в теках -Fu). }

program kistochka;

{$mode fpc}{$H-}{$J-}{$asmmode intel}{$CODEPAGE UTF8}

uses
  kistochka_parser, kistochka_ast, kistochka_codegen;

{ Діагностику задаємо UTF-8 байтами через #$HH у самих літералах.
  Це лишається звичайним рядковим літералом у підмножині ShortString:
  Write/WriteLn друкують його байти напряму, без менеджера wide strings,
  без AnsiString і без PAnsiChar-глобалів та їхніх init-thunks. }

{ Права доступу без BaseUnix: прямий syscall chmod (90 на x86-64).
  Аргументи вже лежать у rdi (шлях) і rsi (режим), тож тіло - це лише
  номер виклику. Так драйвер лишається в підмножині, яку Кісточка збирає
  сама, і не тягне динамічного лінкування. }
function ChmodSyscall(Path: PChar; Mode: LongWord): LongInt;
  assembler; nostackframe;
asm
  mov rax, 90
  syscall
  ret
end;

{ Читання файла без файлового RTL: `File`, `Assign`, `Reset`, `BlockRead`,
  `FileSize`, `Close` і `IOResult` тягнуть за собою модуль System, якого в
  образі немає. Тому драйвер сам кличе open(2), read(0) і close(3) - так само,
  як уже кличе chmod(90). Це і є та частина "маленького RTL", без якої
  самозбір упиралася в `InputFile: File`. }
{ ShortString не гарантує нуля в кінці, а open(2) читає рядок до нуля.
  Тому перед сисколом кладемо шлях у буфер із термінатором. }
var
  PathBuffer: array[0..260] of Char;
  MappedBuffer: PChar;

function PathZ(const Path: ShortString): PChar;
var
  K, N: LongInt;
begin
  N := Length(Path);
  if N > 259 then
    N := 259;
  for K := 1 to N do
    PathBuffer[K - 1] := Path[K];
  PathBuffer[N] := #0;
  PathZ := @PathBuffer[0];
end;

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

function WriteSyscall(Fd: LongInt; Buffer: Pointer; Count: LongInt): LongInt;
  assembler; nostackframe;
asm
  mov rax, 1
  syscall
  ret
end;

function MapSyscall(Count: LongInt): LongInt;
  assembler; nostackframe;
asm
  mov rsi, rdi
  xor rdi, rdi
  mov rdx, 3
  mov r10, 34
  mov r8, -1
  xor r9, r9
  mov rax, 9
  syscall
  mov qword ptr [rip + MappedBuffer], rax
  test rax, rax
  jl @failed
  xor eax, eax
  jmp @done
@failed:
  mov eax, 1
@done:
  ret
end;

function UnmapSyscall(Buffer: Pointer; Count: LongInt): LongInt;
  assembler; nostackframe;
asm
  mov rax, 11
  syscall
  ret
end;

const
  { Прапорці open(2) і права створеного файла (0755). }
  O_RDONLY = 0;
  O_WRONLY = 1;
  O_CREAT = 64;
  O_TRUNC = 512;
  MaxSourceBytes = 1048576;
  CommandLinePath: PChar = '/proc/self/cmdline';
  { Пул арен: рівно 16 арен. Купа драйверові не потрібна - арені досить
    статичного буфера, а New() у підмножині Кісточки немає. Це й прибирає
    останню стіну саморозбору: New(Module.Arena).
    Розмір арени задає KISTOCHKA_AST_MAX_NODES (65536 вузлів x 48 байт =
    3145728), тож 16 арен - це 50331648 байт. Скільки арен реально влазить,
    рахує ArenaCapacity у рантаймі через SizeOf(TAstArena): якщо TAstNode
    виросте, місткість зменшиться, і драйвер відмовить із поясненням, а не
    напише за межу. 16 - бо самозбірка Кісточки це 15 власних модулів плюс
    головна програма; 8 арен (як було після підняття межі вузлів) на
    самозбірку не вистачає. }
  ArenaPoolModules = 16;
  ArenaPoolBytes = ArenaPoolModules * 3145728;

type
  TArenaPool = array[0..ArenaPoolBytes - 1] of Byte;

var
  ArenaPool: TArenaPool;
  ArenaUsed: LongInt;
  { Скільки арен влазить у пул - це і є справжня межа кількості
    модулів; рахуємо з розміру пулу, щоб не тримати другу сталу. }
  ArenaCapacity: LongInt;
  ShowAst: Boolean;
  DiagMode: Boolean;          { --diag: повідомлення у форматі FPC "файл(рядок,стовпець) Error: текст" }
  OutputName: ShortString;
  MainName: ShortString;
  Image: TImage;
  ImageLength, CodeOffset, CodeModule: LongInt;
  CodeError: TCodeError;
  Fd: LongInt;
  Got: LongInt;
  Written: LongInt;
  I, CodeLine, CodeColumn: LongInt;
  Modules: TModuleList;
  ModuleCount: LongInt;
  ModuleNames: array[0..KISTOCHKA_MAX_MODULES - 1] of ShortString;
  ModulePaths: array[0..KISTOCHKA_MAX_MODULES - 1] of ShortString;
  BufferStatsEnabled: Boolean;
  BufferAllocationCount, BufferReleaseCount: LongInt;
  BufferLiveBytes, BufferPeakBytes: QWord;
  Visiting: array[0..KISTOCHKA_MAX_MODULES - 1] of ShortString;
  VisitingCount: LongInt;
  SearchDirs: array[0..15] of ShortString;
  SearchCount: LongInt;
  SearchDirBuffer: ShortString;
  CommandLine: array[0..4095] of Char;
  ArgumentOffsets: array[0..31] of LongInt;
  ArgumentLengths: array[0..31] of LongInt;
  CommandArgCount: LongInt;
  ArgumentOffset, ArgumentLength: LongInt;

procedure WriteNodeKind(Kind: TAstNodeKind);
begin
  case Kind of
    akProgram: Write('akProgram');
    akUnit: Write('akUnit');
    akBlock: Write('akBlock');
    akConstSection: Write('akConstSection');
    akTypeSection: Write('akTypeSection');
    akVarSection: Write('akVarSection');
    akConstDeclaration: Write('akConstDeclaration');
    akTypeDeclaration: Write('akTypeDeclaration');
    akVariableDeclaration: Write('akVariableDeclaration');
    akRoutineDeclaration: Write('akRoutineDeclaration');
    akParameter: Write('akParameter');
    akNamedType: Write('akNamedType');
    akPointerType: Write('akPointerType');
    akProceduralType: Write('akProceduralType');
    akArrayType: Write('akArrayType');
    akRecordType: Write('akRecordType');
    akEnumerationType: Write('akEnumerationType');
    akSetType: Write('akSetType');
    akIdentifier: Write('akIdentifier');
    akIntegerLiteral: Write('akIntegerLiteral');
    akCharacterLiteral: Write('akCharacterLiteral');
    akStringLiteral: Write('akStringLiteral');
    akBooleanLiteral: Write('akBooleanLiteral');
    akNilLiteral: Write('akNilLiteral');
    akSetLiteral: Write('akSetLiteral');
    akExpression: Write('akExpression');
    akUnaryExpression: Write('akUnaryExpression');
    akBinaryExpression: Write('akBinaryExpression');
    akCallExpression: Write('akCallExpression');
    akFieldExpression: Write('akFieldExpression');
    akIndexExpression: Write('akIndexExpression');
    akDereferenceExpression: Write('akDereferenceExpression');
    akAssignment: Write('akAssignment');
    akCompoundStatement: Write('akCompoundStatement');
    akIfStatement: Write('akIfStatement');
    akWhileStatement: Write('akWhileStatement');
    akForStatement: Write('akForStatement');
    akRepeatStatement: Write('akRepeatStatement');
    akCaseStatement: Write('akCaseStatement');
    akCaseArm: Write('akCaseArm');
    akEmptyStatement: Write('akEmptyStatement');
    akAssemblerStatement: Write('akAssemblerStatement');
    akTryFinallyStatement: Write('akTryFinallyStatement');
    akBreakStatement: Write('akBreakStatement');
    akContinueStatement: Write('akContinueStatement');
  end;
end;

procedure WriteAst(const Value: TAstArena);
begin
  Write('AST nodes: ');
  WriteLn(Value.Count);
  for I := 0 to Value.Count - 1 do
  begin
    Write('node ');
    Write(I);
    Write(' ');
    WriteNodeKind(Value.Nodes[I].Kind);
    Write(' span=[');
    Write(Value.Nodes[I].StartOffset);
    Write(',');
    Write(Value.Nodes[I].EndOffset);
    Write(') parent=');
    Write(Value.Nodes[I].Parent);
    Write(' first=');
    Write(Value.Nodes[I].FirstChild);
    Write(' last=');
    Write(Value.Nodes[I].LastChild);
    Write(' next=');
    Write(Value.Nodes[I].NextSibling);
    Write(' value=');
    Write(Value.Nodes[I].Value);
    Write(' op=');
    WriteLn(Value.Nodes[I].OperatorCode);
  end;
end;

function LowerText(const Value: ShortString): ShortString;
var
  K: LongInt;
begin
  LowerText := Value;
  for K := 1 to Length(Value) do
    if (Value[K] >= 'A') and (Value[K] <= 'Z') then
      LowerText[K] := Chr(Ord(Value[K]) + 32);
end;

procedure AppendText(var Target: ShortString; const Addition: ShortString);
var
  I, TargetLength, AdditionLength: LongInt;
begin
  TargetLength := Length(Target);
  AdditionLength := Length(Addition);
  if AdditionLength > 255 - TargetLength then
    Halt(2);
  for I := 1 to AdditionLength do
    Target[TargetLength + I] := Addition[I];
  Target[0] := Chr(TargetLength + AdditionLength);
end;

procedure AppendChar(var Target: ShortString; Value: Char);
var
  TargetLength: LongInt;
begin
  TargetLength := Length(Target);
  if TargetLength >= 255 then
    Halt(2);
  Target[TargetLength + 1] := Value;
  Target[0] := Chr(TargetLength + 1);
end;

procedure ReadCommandLine;
var
  Fd, Total, Got, I: LongInt;
begin
  Fd := OpenSyscall(CommandLinePath, O_RDONLY, 0);
  if Fd < 0 then
    Halt(2);
  Total := 0;
  repeat
    Got := ReadSyscall(Fd, @CommandLine[Total], 4096 - Total);
    if Got < 0 then
    begin
      CloseSyscall(Fd);
      Halt(2);
    end;
    if Got = 0 then
      Break;
    Inc(Total, Got);
    if Total >= 4096 then
    begin
      CloseSyscall(Fd);
      Halt(2);
    end;
  until False;
  CloseSyscall(Fd);
  CommandArgCount := 0;
  I := 0;
  while I < Total do
  begin
    if CommandArgCount >= 32 then
      Halt(2);
    ArgumentOffsets[CommandArgCount] := I;
    while (I < Total) and (CommandLine[I] <> #0) do
      Inc(I);
    ArgumentLengths[CommandArgCount] := I - ArgumentOffsets[CommandArgCount];
    Inc(CommandArgCount);
    Inc(I);
  end;
end;

procedure CopyArgument(Index, Start: LongInt; var Target: ShortString);
var
  I: LongInt;
begin
  Target := '';
  if (Index < 0) or (Index >= CommandArgCount) or
     (Start < 0) or (Start > ArgumentLengths[Index]) then
    Halt(2);
  for I := Start to ArgumentLengths[Index] - 1 do
    AppendChar(Target, CommandLine[ArgumentOffsets[Index] + I]);
end;

function SameShortString(const First, Second: ShortString): Boolean;
var
  I: LongInt;
begin
  SameShortString := False;
  if Length(First) <> Length(Second) then
    Exit;
  for I := 1 to Length(First) do
    if First[I] <> Second[I] then
      Exit;
  SameShortString := True;
end;

function SameName(const First, Second: ShortString): Boolean;
var
  I: LongInt;
  A, B: Char;
begin
  SameName := False;
  if Length(First) <> Length(Second) then
    Exit;
  for I := 1 to Length(First) do
  begin
    A := First[I];
    B := Second[I];
    if (A >= 'A') and (A <= 'Z') then
      A := Chr(Ord(A) + 32);
    if (B >= 'A') and (B <= 'Z') then
      B := Chr(Ord(B) + 32);
    if A <> B then
      Exit;
  end;
  SameName := True;
end;

function DirectoryOf(const Path: ShortString): ShortString;
var
  K: LongInt;
begin
  for K := Length(Path) downto 1 do
    if (Path[K] = '/') or (Path[K] = '\') then
    begin
      DirectoryOf := Copy(Path, 1, K);
      Exit;
    end;
  DirectoryOf := '';
end;

function FileExists(const Path: ShortString): Boolean;
var
  Fd: LongInt;
begin
  Fd := OpenSyscall(PathZ(Path), O_RDONLY, 0);
  FileExists := Fd >= 0;
  if Fd >= 0 then
    CloseSyscall(Fd);
end;

function ParseErrorText(Code: TParseErrorCode): ShortString;
begin
  case Code of
    peLexical: ParseErrorText := #$D0#$BB#$D0#$B5#$D0#$BA#$D1#$81#$D0#$B8#$D1#$87#$D0#$BD#$D0#$B0' '#$D0#$BF#$D0#$BE#$D0#$BC#$D0#$B8#$D0#$BB#$D0#$BA#$D0#$B0' ('#$D1#$81#$D0#$B8#$D0#$BC#$D0#$B2#$D0#$BE#$D0#$BB', '#$D0#$BB#$D1#$96#$D1#$82#$D0#$B5#$D1#$80#$D0#$B0#$D0#$BB' '#$D0#$B0#$D0#$B1#$D0#$BE' '#$D0#$B4#$D0#$B8#$D1#$80#$D0#$B5#$D0#$BA#$D1#$82#$D0#$B8#$D0#$B2#$D0#$B0' '#$D0#$BF#$D0#$BE#$D0#$B7#$D0#$B0' '#$D0#$BF#$D1#$96#$D0#$B4#$D0#$BC#$D0#$BD#$D0#$BE#$D0#$B6#$D0#$B8#$D0#$BD#$D0#$BE#$D1#$8E')';
    peForbiddenConstruct: ParseErrorText := #$D0#$BA#$D0#$BE#$D0#$BD#$D1#$81#$D1#$82#$D1#$80#$D1#$83#$D0#$BA#$D1#$86#$D1#$96#$D1#$8F' '#$D0#$BF#$D0#$BE#$D0#$B7#$D0#$B0' '#$D0#$BF#$D1#$96#$D0#$B4#$D0#$BC#$D0#$BD#$D0#$BE#$D0#$B6#$D0#$B8#$D0#$BD#$D0#$BE#$D1#$8E' '#$D0#$9A#$D1#$96#$D1#$81#$D1#$82#$D0#$BE#$D1#$87#$D0#$BA#$D0#$B8;
    peUnexpectedToken: ParseErrorText := #$D0#$BD#$D0#$B5#$D0#$BE#$D1#$87#$D1#$96#$D0#$BA#$D1#$83#$D0#$B2#$D0#$B0#$D0#$BD#$D0#$B8#$D0#$B9' '#$D0#$B5#$D0#$BB#$D0#$B5#$D0#$BC#$D0#$B5#$D0#$BD#$D1#$82;
    peExpectedIdentifier: ParseErrorText := #$D0#$BE#$D1#$87#$D1#$96#$D0#$BA#$D1#$83#$D0#$B2#$D0#$B0#$D0#$B2#$D1#$81#$D1#$8F' '#$D1#$96#$D0#$B4#$D0#$B5#$D0#$BD#$D1#$82#$D0#$B8#$D1#$84#$D1#$96#$D0#$BA#$D0#$B0#$D1#$82#$D0#$BE#$D1#$80;
    peExpectedType: ParseErrorText := #$D0#$BE#$D1#$87#$D1#$96#$D0#$BA#$D1#$83#$D0#$B2#$D0#$B0#$D0#$B2#$D1#$81#$D1#$8F' '#$D1#$82#$D0#$B8#$D0#$BF;
    peExpectedStatement: ParseErrorText := #$D0#$BE#$D1#$87#$D1#$96#$D0#$BA#$D1#$83#$D0#$B2#$D0#$B0#$D0#$B2#$D1#$81#$D1#$8F' '#$D0#$BE#$D0#$BF#$D0#$B5#$D1#$80#$D0#$B0#$D1#$82#$D0#$BE#$D1#$80;
    peTrailingInput: ParseErrorText := #$D0#$B7#$D0#$B0#$D0#$B9#$D0#$B2#$D0#$B8#$D0#$B9' '#$D1#$82#$D0#$B5#$D0#$BA#$D1#$81#$D1#$82' '#$D0#$BF#$D1#$96#$D1#$81#$D0#$BB#$D1#$8F' '#$D0#$BF#$D1#$80#$D0#$BE#$D0#$B3#$D1#$80#$D0#$B0#$D0#$BC#$D0#$B8;
    peAstFailure: ParseErrorText := #$D0#$B4#$D0#$B5#$D1#$80#$D0#$B5#$D0#$B2#$D0#$BE' '#$D0#$BF#$D1#$80#$D0#$BE#$D0#$B3#$D1#$80#$D0#$B0#$D0#$BC#$D0#$B8' '#$D0#$B7#$D0#$B0#$D0#$B2#$D0#$B5#$D0#$BB#$D0#$B8#$D0#$BA#$D0#$B5' ('#$D0#$BC#$D0#$B5#$D0#$B6#$D0#$B0' '#$D0#$B2#$D1#$83#$D0#$B7#$D0#$BB#$D1#$96#$D0#$B2')';
    peNestingLimit: ParseErrorText := #$D0#$BF#$D0#$B5#$D1#$80#$D0#$B5#$D0#$B2#$D0#$B8#$D1#$89#$D0#$B5#$D0#$BD#$D0#$BE' '#$D0#$BC#$D0#$B5#$D0#$B6#$D1#$83' '#$D0#$B2#$D0#$BA#$D0#$BB#$D0#$B0#$D0#$B4#$D0#$B5#$D0#$BD#$D0#$BE#$D1#$81#$D1#$82#$D1#$96;
  else
    ParseErrorText := #$D0#$BD#$D0#$B5#$D0#$B2#$D1#$96#$D0#$B4#$D0#$BE#$D0#$BC#$D0#$B0' '#$D0#$B2#$D1#$96#$D0#$B4#$D0#$BC#$D0#$BE#$D0#$B2#$D0#$B0;
  end;
end;

function CodeErrorText(Code: TCodeError): ShortString;
begin
  case Code of
    ceNotProgram: CodeErrorText := #$D1#$86#$D0#$B5' '#$D0#$BD#$D0#$B5' '#$D0#$BF#$D1#$80#$D0#$BE#$D0#$B3#$D1#$80#$D0#$B0#$D0#$BC#$D0#$B0': '#$D0#$BA#$D0#$BE#$D0#$B4' '#$D1#$81#$D1#$82#$D0#$B2#$D0#$BE#$D1#$80#$D1#$8E#$D1#$94#$D1#$82#$D1#$8C#$D1#$81#$D1#$8F' '#$D0#$BB#$D0#$B8#$D1#$88#$D0#$B5' '#$D0#$B4#$D0#$BB#$D1#$8F' program';
    ceUnsupported: CodeErrorText := #$D1#$86#$D1#$8F' '#$D0#$BA#$D0#$BE#$D0#$BD#$D1#$81#$D1#$82#$D1#$80#$D1#$83#$D0#$BA#$D1#$86#$D1#$96#$D1#$8F' '#$D0#$BF#$D0#$BE#$D0#$BA#$D0#$B8' '#$D0#$BD#$D0#$B5' '#$D0#$BF#$D1#$96#$D0#$B4#$D1#$82#$D1#$80#$D0#$B8#$D0#$BC#$D1#$83#$D1#$94#$D1#$82#$D1#$8C#$D1#$81#$D1#$8F' '#$D0#$B3#$D0#$B5#$D0#$BD#$D0#$B5#$D1#$80#$D0#$B0#$D1#$82#$D0#$BE#$D1#$80#$D0#$BE#$D0#$BC' '#$D0#$BA#$D0#$BE#$D0#$B4#$D1#$83;
    ceUnknownName: CodeErrorText := #$D0#$BD#$D0#$B5#$D0#$B2#$D1#$96#$D0#$B4#$D0#$BE#$D0#$BC#$D0#$B5' '#$D1#$96#$D0#$BC#$27#$D1#$8F;
    ceDuplicateName: CodeErrorText := #$D1#$96#$D0#$BC#$27#$D1#$8F' '#$D0#$B2#$D0#$B6#$D0#$B5' '#$D0#$BE#$D0#$B3#$D0#$BE#$D0#$BB#$D0#$BE#$D1#$88#$D0#$B5#$D0#$BD#$D0#$BE;
    ceTypeMismatch: CodeErrorText := #$D1#$82#$D0#$B8#$D0#$BF#$D0#$B8' '#$D0#$BD#$D0#$B5' '#$D0#$B7#$D0#$B1#$D1#$96#$D0#$B3#$D0#$B0#$D1#$8E#$D1#$82#$D1#$8C#$D1#$81#$D1#$8F;
    ceNumberRange: CodeErrorText := #$D1#$87#$D0#$B8#$D1#$81#$D0#$BB#$D0#$BE' '#$D0#$BF#$D0#$BE#$D0#$B7#$D0#$B0' '#$D0#$BC#$D0#$B5#$D0#$B6#$D0#$B0#$D0#$BC#$D0#$B8' '#$D1#$82#$D0#$B8#$D0#$BF#$D1#$83;
    ceTooLarge: CodeErrorText := #$D0#$BD#$D0#$B0#$D0#$B4#$D1#$82#$D0#$BE' '#$D0#$B2#$D0#$B5#$D0#$BB#$D0#$B8#$D0#$BA#$D0#$B8#$D0#$B9' '#$D0#$B7#$D1#$80#$D0#$B0#$D0#$B7#$D0#$BE#$D0#$BA' ('#$D0#$BA#$D0#$B0#$D0#$B4#$D1#$80', '#$D0#$BC#$D0#$B0#$D1#$81#$D0#$B8#$D0#$B2' '#$D0#$B0#$D0#$B1#$D0#$BE' '#$D0#$BE#$D0#$B1#$D1#$80#$D0#$B0#$D0#$B7')';
  else
    CodeErrorText := #$D0#$BA#$D0#$BE#$D0#$B4' '#$D0#$BD#$D0#$B5' '#$D1#$81#$D1#$82#$D0#$B2#$D0#$BE#$D1#$80#$D0#$B5#$D0#$BD#$D0#$BE;
  end;
end;

{ Рядок і стовпець (з 1) для зсуву в тексті. }
procedure LineColumnOf(Source: PChar; Length, Offset: LongInt;
  var Line, Column: LongInt);
var
  K: LongInt;
begin
  Line := 1;
  Column := 1;
  if Offset > Length then
    Offset := Length;
  for K := 0 to Offset - 1 do
    if Source[K] = #13 then
    begin
      { Самотній CR - теж переведення рядка, як у лексері. У парі CRLF
        рядок збільшує LF, як і раніше: координати звичайних файлів не
        змінюються. }
      if (K + 1 < Length) and (Source[K + 1] = #10) then
        Inc(Column)
      else
      begin
        Inc(Line);
        Column := 1;
      end;
    end
    else if Source[K] = #10 then
    begin
      Inc(Line);
      Column := 1;
    end
    else
      Inc(Column);
end;

function AllocateBuffer(Size: LongInt): PChar;
begin
  if MapSyscall(Size) <> 0 then
    Halt(2);
  if BufferStatsEnabled then
  begin
    Inc(BufferAllocationCount);
    Inc(BufferLiveBytes, QWord(Size));
    if BufferLiveBytes > BufferPeakBytes then
      BufferPeakBytes := BufferLiveBytes;
  end;
  AllocateBuffer := MappedBuffer;
end;

procedure ReleaseBuffer(Buffer: PChar; Size: LongInt);
begin
  if Buffer = nil then
    Exit;
  if UnmapSyscall(Buffer, Size) <> 0 then
    Halt(2);
  if BufferStatsEnabled then
  begin
    if BufferLiveBytes < QWord(Size) then
      Halt(2);
    Inc(BufferReleaseCount);
    Dec(BufferLiveBytes, QWord(Size));
  end;
end;

{ Module.Source належить запису модуля до повернення GenerateElfModules:
  кодогенератор і діагностика читають його аж до цього моменту. }
procedure ReleaseModuleSources(var ModuleList: TModuleList; Count: LongInt);
var
  I: LongInt;
begin
  for I := 0 to Count - 1 do
    if ModuleList[I].Source <> nil then
    begin
      ReleaseBuffer(ModuleList[I].Source, MaxSourceBytes + 1);
      ModuleList[I].Source := nil;
      ModuleList[I].SourceLength := 0;
    end;
end;

procedure WriteBufferStats;
begin
  if BufferStatsEnabled then
    WriteLn('KISTOCHKA_BUFFER_STATS allocations=', BufferAllocationCount,
      ' releases=', BufferReleaseCount,
      ' live=', BufferAllocationCount - BufferReleaseCount,
      ' live_bytes=', BufferLiveBytes,
      ' peak_bytes=', BufferPeakBytes);
end;

{ Читає файл у купу через сисколи; помилки завершують програму. }
function ReadSource(const Path: ShortString; var Length: LongInt): PChar;
var
  Buffer: PChar;
  Fd, Total, Got: LongInt;
begin
  Fd := OpenSyscall(PathZ(Path), O_RDONLY, 0);
  if Fd < 0 then
  begin
    Write('kistochka: '#$D0#$BD#$D0#$B5' '#$D0#$B2#$D0#$B4#$D0#$B0#$D0#$BB#$D0#$BE#$D1#$81#$D1#$8F' '#$D0#$B2#$D1#$96#$D0#$B4#$D0#$BA#$D1#$80#$D0#$B8#$D1#$82#$D0#$B8' '#$D1#$84#$D0#$B0#$D0#$B9#$D0#$BB', '#$D0#$BA#$D0#$BE#$D0#$B4' = ');
    WriteLn(-Fd);
    Halt(2);
  end;
  { Читаємо на один байт більше за межу: файл рівно 1 MiB мусить пройти,
    а 1 MiB + 1 - відмовити. }
  Buffer := AllocateBuffer(MaxSourceBytes + 2);
  Total := 0;
  repeat
    Got := ReadSyscall(Fd, Buffer + Total, MaxSourceBytes + 1 - Total);
    if Got < 0 then
    begin
      CloseSyscall(Fd);
      ReleaseBuffer(Buffer, MaxSourceBytes + 2);
      Write('kistochka: '#$D0#$BF#$D0#$BE#$D0#$BC#$D0#$B8#$D0#$BB#$D0#$BA#$D0#$B0' '#$D1#$87#$D0#$B8#$D1#$82#$D0#$B0#$D0#$BD#$D0#$BD#$D1#$8F' '#$D1#$84#$D0#$B0#$D0#$B9#$D0#$BB#$D0#$B0', '#$D0#$BA#$D0#$BE#$D0#$B4' = ');
      WriteLn(-Got);
      WriteBufferStats;
      Halt(2);
    end;
    Inc(Total, Got);
  until (Got = 0) or (Total > MaxSourceBytes);
  CloseSyscall(Fd);
  if Total > MaxSourceBytes then
  begin
    ReleaseBuffer(Buffer, MaxSourceBytes + 2);
    WriteLn('kistochka: '#$D1#$84#$D0#$B0#$D0#$B9#$D0#$BB' '#$D0#$B1#$D1#$96#$D0#$BB#$D1#$8C#$D1#$88#$D0#$B8#$D0#$B9' '#$D0#$B7#$D0#$B0' '#$D0#$BC#$D0#$B5#$D0#$B6#$D1#$83' 1 MiB');
    WriteBufferStats;
    Halt(2);
  end;
  Buffer[Total] := #0;
  Length := Total;
  ReadSource := Buffer;
end;

{ Місце під арену з пулу. AstInit усередині розбору сам її ініціалізує,
  тому зануляти наперед не треба. }
function AllocArena: PAstArena;
begin
  if ArenaUsed + SizeOf(TAstArena) > ArenaPoolBytes then
  begin
    WriteLn('kistochka: '#$D0#$B0#$D1#$80#$D0#$B5#$D0#$BD#$D0#$B8' '#$D0#$BD#$D0#$B5' '#$D0#$B2#$D0#$BB#$D1#$96#$D0#$B7#$D0#$BB#$D0#$B8' '#$D0#$B2' '#$D0#$BF#$D1#$83#$D0#$BB', '#$D0#$B7#$D0#$B1#$D1#$96#$D0#$BB#$D1#$8C#$D1#$88' ArenaPoolBytes');
    Halt(2);
  end;
  AllocArena := PAstArena(@ArenaPool[ArenaUsed]);
  Inc(ArenaUsed, SizeOf(TAstArena));
end;

{ --- директива включення: текстове включення до розбору ----------------

  Включення розгортаються в драйвері, до розбору, а не стеком буферів
  у лексері: лексер тримає один буфер, і LexerInit кличуть п'ять разів
  із піддіапазонів того самого тексту. Розгортання тут не чіпає жодного
  з цих викликів.

  Ціна: байти й рядки в повідомленнях розбору рахуються вже за
  розгорнутим текстом, а не за файлом на диску. }

const
  MaxIncludeDepth = 4;

{ Тека файла: усе до останнього '/', разом із ним. }
function DirOf(const Path: ShortString): ShortString;
var
  I: LongInt;
begin
  DirOf := '';
  for I := Length(Path) downto 1 do
    if Path[I] = '/' then
    begin
      DirOf := Copy(Path, 1, I);
      Exit;
    end;
end;

function IsSpaceChar(C: Char): Boolean;
begin
  IsSpaceChar := (C = ' ') or (C = #9) or (C = #10) or (C = #13);
end;

function UpperChar(C: Char): Char;
begin
  if (C >= 'a') and (C <= 'z') then
    UpperChar := Chr(Ord(C) - 32)
  else
    UpperChar := C;
end;

{ Директива включення (I або INCLUDE у фігурних дужках з $) на позиції Pos.
  NameStart і NameLen вказують на ім'я, AfterDir - позиція одразу за
  закривною дужкою. }
function MatchIncludeDirective(const Source: PChar; SourceLength, Pos: LongInt;
  var NameStart, NameLen, AfterDir: LongInt): Boolean;
var
  I, K: LongInt;
  { Раніше тут був ShortString - керований рядок, якого Кісточка не
    знає, і саморозбір падав на оголошенні. Слово директиви коротке
    й відоме, тож досить масиву символів. }
  DirWord: array[0..7] of Char;
  IsInclude: Boolean;
begin
  MatchIncludeDirective := False;
  NameStart := 0;
  NameLen := 0;
  AfterDir := Pos;
  if (Pos + 3 >= SourceLength) or (Source[Pos] <> '{') or
     (Source[Pos + 1] <> '$') then
    Exit;
  I := Pos + 2;
  while (I < SourceLength) and IsSpaceChar(Source[I]) do
    Inc(I);
  K := 0;
  while (I < SourceLength) and (K < 8) do
  begin
    if not (((Source[I] >= 'A') and (Source[I] <= 'Z')) or
            ((Source[I] >= 'a') and (Source[I] <= 'z'))) then
      Break;
    DirWord[K] := UpperChar(Source[I]);
    Inc(K);
    Inc(I);
  end;
  IsInclude := (K = 1) and (DirWord[0] = 'I');
  if (K = 7) and (DirWord[0] = 'I') and (DirWord[1] = 'N') and
     (DirWord[2] = 'C') and (DirWord[3] = 'L') and (DirWord[4] = 'U') and
     (DirWord[5] = 'D') and (DirWord[6] = 'E') then
    IsInclude := True;
  if not IsInclude then
    Exit;
  { Після слова мусить бути пробіл: директиви FPC про контроль
    вводу-виводу (I з мінусом або плюсом) - не включення. }
  if (I >= SourceLength) or not IsSpaceChar(Source[I]) then
    Exit;
  while (I < SourceLength) and IsSpaceChar(Source[I]) do
    Inc(I);
  NameStart := I;
  while (I < SourceLength) and (Source[I] <> '}') do
    Inc(I);
  if I >= SourceLength then
    Exit;
  NameLen := I - NameStart;
  while (NameLen > 0) and IsSpaceChar(Source[NameStart + NameLen - 1]) do
    Dec(NameLen);
  AfterDir := I + 1;
  MatchIncludeDirective := NameLen > 0;
end;

{ Шукає включення поруч із файлом, далі в теках -Fu. }
function FindInclude(const Name, BaseDir: ShortString;
  var Found: ShortString): Boolean;
var
  I: LongInt;
  Candidate: ShortString;
begin
  FindInclude := False;
  Found := '';
  Candidate := BaseDir;
  AppendText(Candidate, Name);
  if FileExists(Candidate) then
  begin
    Found := Candidate;
    FindInclude := True;
    Exit;
  end;
  for I := 0 to SearchCount - 1 do
  begin
    Candidate := SearchDirs[I];
    AppendText(Candidate, Name);
    if FileExists(Candidate) then
    begin
      Found := Candidate;
      FindInclude := True;
      Exit;
    end;
  end;
end;

{ Безпечне дописування до розгорнутого джерела. Корисна межа лишається
  рівно MaxSourceBytes; буфер має ще один байт лише для завершального нуля.
  Count і DestLength перевіряються до віднімання/копіювання, тож додавання
  не може переповнити лічильник або вийти за межу виділення.
  Розгортання включень кличе цю процедуру на КОЖЕН байт джерела, а Count
  там майже завжди 1. Виклик із Move зі змінним Count коштував виклик і
  memmove на байт; inline прибирає виклик, а окрема гілка для одного байта -
  ще й memmove. Поведінка та сама: один байт копіюється в Dest[DestLength]. }
procedure AppendIncludeBytes(Dest: PChar; var DestLength: LongInt;
  Data: PChar; Count: LongInt); inline;
begin
  if (Count < 0) or (DestLength < 0) or
     (DestLength > MaxSourceBytes) then
    begin WriteLn('kistochka: '#$D0#$BF#$D1#$96#$D1#$81#$D0#$BB#$D1#$8F' '#$D0#$B2#$D0#$BA#$D0#$BB#$D1#$8E#$D1#$87#$D0#$B5#$D0#$BD#$D1#$8C' '#$D1#$82#$D0#$B5#$D0#$BA#$D1#$81#$D1#$82' '#$D0#$B1#$D1#$96#$D0#$BB#$D1#$8C#$D1#$88#$D0#$B8#$D0#$B9' '#$D0#$B7#$D0#$B0' '#$D0#$BC#$D0#$B5#$D0#$B6#$D1#$83' 1 MiB'); Halt(2); end;
  if Count > MaxSourceBytes - DestLength then
    begin WriteLn('kistochka: '#$D0#$BF#$D1#$96#$D1#$81#$D0#$BB#$D1#$8F' '#$D0#$B2#$D0#$BA#$D0#$BB#$D1#$8E#$D1#$87#$D0#$B5#$D0#$BD#$D1#$8C' '#$D1#$82#$D0#$B5#$D0#$BA#$D1#$81#$D1#$82' '#$D0#$B1#$D1#$96#$D0#$BB#$D1#$8C#$D1#$88#$D0#$B8#$D0#$B9' '#$D0#$B7#$D0#$B0' '#$D0#$BC#$D0#$B5#$D0#$B6#$D1#$83' 1 MiB'); Halt(2); end;
  if Count = 1 then
    Dest[DestLength] := Data^
  else if Count > 0 then
    Move(Data^, Dest[DestLength], Count);
  Inc(DestLength, Count);
end;

{ Завершальний нуль має власну перевірку: AppendIncludeBytes гарантує,
  що довжина корисного тексту не перевищує MaxSourceBytes. }
procedure FinishIncludeBuffer(Dest: PChar; DestLength: LongInt);
begin
  if (DestLength < 0) or (DestLength > MaxSourceBytes) then
    begin WriteLn('kistochka: '#$D0#$BF#$D1#$96#$D1#$81#$D0#$BB#$D1#$8F' '#$D0#$B2#$D0#$BA#$D0#$BB#$D1#$8E#$D1#$87#$D0#$B5#$D0#$BD#$D1#$8C' '#$D1#$82#$D0#$B5#$D0#$BA#$D1#$81#$D1#$82' '#$D0#$B1#$D1#$96#$D0#$BB#$D1#$8C#$D1#$88#$D0#$B8#$D0#$B9' '#$D0#$B7#$D0#$B0' '#$D0#$BC#$D0#$B5#$D0#$B6#$D1#$83' 1 MiB'); Halt(2); end;
  Dest[DestLength] := #0;
end;

function ExpandIncludes(const Source: PChar; SourceLength: LongInt;
  const BaseDir: ShortString; Depth: LongInt; var OutLength: LongInt): PChar;
var
  OutBuf: PChar;
  OutLen, I, K, NameStart, NameLen, AfterDir: LongInt;
  InnerLen, ExpandedLen: LongInt;
  Name, Found, IncludeDir: ShortString;
  Inner, Expanded: PChar;
  C: Char;
  InString, InLineComment: Boolean;
  BraceDepth, StarDepth: LongInt;
begin
  { Один додатковий байт - лише під NUL; корисна межа не росте. }
  OutBuf := AllocateBuffer(MaxSourceBytes + 1);
  OutLen := 0;
  I := 0;
  InString := False;
  InLineComment := False;
  BraceDepth := 0;
  StarDepth := 0;
  while I < SourceLength do
  begin
    C := Source[I];
    if BraceDepth > 0 then
    begin
      if C = '{' then
        Inc(BraceDepth)
      else if C = '}' then
        Dec(BraceDepth);
      AppendIncludeBytes(OutBuf, OutLen, @C, 1);
      Inc(I);
      Continue;
    end;
    if StarDepth > 0 then
    begin
      if (C = '*') and (I + 1 < SourceLength) and (Source[I + 1] = ')') then
      begin
        AppendIncludeBytes(OutBuf, OutLen, @C, 1);
        C := Source[I + 1];
        AppendIncludeBytes(OutBuf, OutLen, @C, 1);
        Inc(I, 2);
        Dec(StarDepth);
        Continue;
      end;
      if (C = '(') and (I + 1 < SourceLength) and (Source[I + 1] = '*') then
        Inc(StarDepth);
      AppendIncludeBytes(OutBuf, OutLen, @C, 1);
      Inc(I);
      Continue;
    end;
    if InString then
    begin
      AppendIncludeBytes(OutBuf, OutLen, @C, 1);
      Inc(I);
      if C = '''' then
        InString := False;
      Continue;
    end;
    if InLineComment then
    begin
      AppendIncludeBytes(OutBuf, OutLen, @C, 1);
      Inc(I);
      if C = #10 then
        InLineComment := False;
      Continue;
    end;
    if C = '''' then
    begin
      InString := True;
      AppendIncludeBytes(OutBuf, OutLen, @C, 1);
      Inc(I);
      Continue;
    end;
    if (C = '/') and (I + 1 < SourceLength) and (Source[I + 1] = '/') then
    begin
      InLineComment := True;
      AppendIncludeBytes(OutBuf, OutLen, @C, 1);
      Inc(I);
      Continue;
    end;
    if (C = '(') and (I + 1 < SourceLength) and (Source[I + 1] = '*') then
    begin
      StarDepth := 1;
      AppendIncludeBytes(OutBuf, OutLen, @C, 1);
      Inc(I);
      Continue;
    end;
    { Фігурна дужка перевіряється до MatchIncludeDirective: директива все одно
      вимагає фігурну дужку в першому байті, тож виклик на кожному байті
      файла - це робота з тим самим результатом. Поза дужкою обидві старі
      гілки робили одне й те саме - дописували байт як є. }
    if C = '{' then
    begin
      if MatchIncludeDirective(Source, SourceLength, I,
        NameStart, NameLen, AfterDir) then
      begin
        if Depth >= MaxIncludeDepth then
          begin WriteLn('kistochka: '#$D0#$B2#$D0#$BA#$D0#$BB#$D1#$8E#$D1#$87#$D0#$B5#$D0#$BD#$D0#$BD#$D1#$8F' '#$D0#$B2#$D0#$BA#$D0#$BB#$D0#$B0#$D0#$B4#$D0#$B5#$D0#$BD#$D0#$B5' '#$D0#$B3#$D0#$BB#$D0#$B8#$D0#$B1#$D1#$88#$D0#$B5' '#$D0#$B7#$D0#$B0' '#$D0#$BC#$D0#$B5#$D0#$B6#$D1#$83' 4'); Halt(2); end;
        { Name - ShortString: відхиляємо довший шлях до першого запису в нього. }
        if (NameLen <= 0) or (NameLen > 255) then
          begin WriteLn('kistochka: '#$D1#$96#$D0#$BC''''#$D1#$8F' '#$D0#$B2#$D0#$BA#$D0#$BB#$D1#$8E#$D1#$87#$D0#$B5#$D0#$BD#$D0#$BD#$D1#$8F' '#$D0#$B4#$D0#$BE#$D0#$B2#$D1#$88#$D0#$B5' '#$D0#$B7#$D0#$B0' 255 '#$D0#$B1#$D0#$B0#$D0#$B9#$D1#$82#$D1#$96#$D0#$B2); Halt(2); end;
        Name := '';
        K := 0;
        while K < NameLen do
        begin
          Inc(K);
          Name[K] := Source[NameStart + K - 1];
        end;
        Name[0] := Chr(NameLen);
        if not FindInclude(Name, BaseDir, Found) then
        begin
          Write('kistochka: '#$D0#$BD#$D0#$B5' '#$D0#$B7#$D0#$BD#$D0#$B0#$D0#$B9#$D0#$B4#$D0#$B5#$D0#$BD#$D0#$BE' '#$D0#$B2#$D0#$BA#$D0#$BB#$D1#$8E#$D1#$87#$D0#$B5#$D0#$BD#$D0#$BD#$D1#$8F' ');
          WriteLn(Name);
          Halt(2);
        end;
        Inner := ReadSource(Found, InnerLen);
        IncludeDir := DirOf(Found);
        Expanded := ExpandIncludes(Inner, InnerLen, IncludeDir, Depth + 1,
          ExpandedLen);
        ReleaseBuffer(Inner, MaxSourceBytes + 2);
        AppendIncludeBytes(OutBuf, OutLen, Expanded, ExpandedLen);
        ReleaseBuffer(Expanded, MaxSourceBytes + 1);
        I := AfterDir;
      end
      else
      begin
        BraceDepth := 1;
        AppendIncludeBytes(OutBuf, OutLen, @C, 1);
        Inc(I);
      end;
    end
    else
    begin
      AppendIncludeBytes(OutBuf, OutLen, @C, 1);
      Inc(I);
    end;
  end;
  FinishIncludeBuffer(OutBuf, OutLen);
  OutLength := OutLen;
  ExpandIncludes := OutBuf;
end;

procedure ParseModule(const Path: ShortString; var Module: TModule);
var
  Error: TParseError;
  Raw: PChar;
  RawLength: LongInt;
  BaseDir: ShortString;
begin
  Raw := ReadSource(Path, RawLength);
  BaseDir := DirOf(Path);
  Module.Source := ExpandIncludes(Raw, RawLength, BaseDir, 0,
    Module.SourceLength);
  ReleaseBuffer(Raw, MaxSourceBytes + 2);
  Module.Arena := AllocArena;
  if not ParseSourceWithAst(Module.Source, Module.SourceLength, Module.Arena^,
    Module.Root, Error) then
  begin
    if DiagMode then
    begin
      Write(Path, '(', Error.Line, ',', Error.Column, ') Error: ');
      WriteLn(ParseErrorText(Error.Code));
      Halt(1);
    end;
    Write('Kistochka: '#$D0#$B2#$D1#$96#$D0#$B4#$D0#$BC#$D0#$BE#$D0#$B2#$D0#$B0', '#$D0#$BA#$D0#$BE#$D0#$B4' '#$D0#$BF#$D0#$BE#$D0#$BC#$D0#$B8#$D0#$BB#$D0#$BA#$D0#$B8' ');
    Write(Ord(Error.Code));
    Write(', '#$D1#$80#$D1#$8F#$D0#$B4#$D0#$BE#$D0#$BA' ');
    Write(Error.Line);
    Write(', '#$D1#$81#$D1#$82#$D0#$BE#$D0#$B2#$D0#$BF#$D0#$B5#$D1#$86#$D1#$8C' ');
    Write(Error.Column);
    Write(', '#$D0#$B1#$D0#$B0#$D0#$B9#$D1#$82' ');
    Write(Error.Offset);
    if ModuleCount + VisitingCount > 0 then
    begin
      Write(', '#$D1#$84#$D0#$B0#$D0#$B9#$D0#$BB' ');
      Write(Path);
    end;
    WriteLn;
    Halt(1);
  end;
end;

function FindUnitFile(const Name: ShortString): ShortString;
var
  K: LongInt;
  Candidate, LowerName: ShortString;
begin
  FindUnitFile := '';
  LowerName := LowerText(Name);
  for K := 0 to SearchCount - 1 do
  begin
    Candidate := SearchDirs[K];
    AppendText(Candidate, Name);
    AppendChar(Candidate, '.');
    AppendChar(Candidate, 'p');
    AppendChar(Candidate, 'a');
    AppendChar(Candidate, 's');
    if FileExists(Candidate) then
    begin
      FindUnitFile := Candidate;
      Exit;
    end;
    Candidate := SearchDirs[K];
    AppendText(Candidate, LowerName);
    AppendChar(Candidate, '.');
    AppendChar(Candidate, 'p');
    AppendChar(Candidate, 'a');
    AppendChar(Candidate, 's');
    if FileExists(Candidate) then
    begin
      FindUnitFile := Candidate;
      Exit;
    end;
  end;
end;

{ Завантажує модуль і, спершу, усе, що він використовує. }
procedure LoadModule(const Path: ShortString);
var
  Module: TModule;
  Cursor, NameOffset, NameLength, K: LongInt;
  Qualified: Boolean;
  Name, UnitPath, ModuleDir, ModuleName: ShortString;
  PathStart: LongInt;
  C: Char;
  Known: Boolean;
begin
  { Visiting[] має рівно KISTOCHKA_MAX_MODULES комірок: ланцюг uses, довший
    за це, раніше писав би за межу масиву. }
  if VisitingCount >= KISTOCHKA_MAX_MODULES then
    begin WriteLn('kistochka: '#$D0#$B7#$D0#$B0#$D0#$BD#$D0#$B0#$D0#$B4#$D1#$82#$D0#$BE' '#$D0#$B3#$D0#$BB#$D0#$B8#$D0#$B1#$D0#$BE#$D0#$BA#$D0#$B8#$D0#$B9' '#$D0#$BB#$D0#$B0#$D0#$BD#$D1#$86#$D1#$8E#$D0#$B3' uses'); Halt(1); end;
  ParseModule(Path, Module);
  Visiting[VisitingCount] := Path;
  Inc(VisitingCount);
  Cursor := 0;
  while NextUsedUnit(Module.Source, Module.SourceLength, Cursor, NameOffset,
    NameLength, Qualified) do
  begin
    { Складені імена (wsm.memmap, wsm.serial) - це звичайні модулі ядра:
      крапка в імені не робить його іншим. Межа на довжину лишається, бо
      Name - ShortString. }
    if NameLength > 60 then
      begin WriteLn('kistochka: '#$D0#$B7#$D0#$B0#$D0#$B4#$D0#$BE#$D0#$B2#$D0#$B3#$D0#$B5' '#$D1#$96#$D0#$BC''''#$D1#$8F' '#$D0#$BC#$D0#$BE#$D0#$B4#$D1#$83#$D0#$BB#$D1#$8F' '#$D1#$83' uses'); Halt(1); end;
    Name[0] := Chr(NameLength);
    for K := 1 to NameLength do
      Name[K] := Module.Source[NameOffset + K - 1];
    Known := False;
    for K := 0 to ModuleCount - 1 do
      if SameName(ModuleNames[K], Name) then
        Known := True;
    if Known then
      Continue;
    UnitPath := FindUnitFile(Name);
    if Length(UnitPath) = 0 then
    begin
      Write('kistochka: '#$D0#$BC#$D0#$BE#$D0#$B4#$D1#$83#$D0#$BB#$D1#$8C' '#$D0#$BD#$D0#$B5' '#$D0#$B7#$D0#$BD#$D0#$B0#$D0#$B9#$D0#$B4#$D0#$B5#$D0#$BD#$D0#$BE': ');
      WriteLn(Name);
      Halt(1);
    end;
    for K := 0 to VisitingCount - 1 do
      if SameShortString(Visiting[K], UnitPath) then
        begin WriteLn('kistochka: '#$D1#$86#$D0#$B8#$D0#$BA#$D0#$BB' '#$D0#$BC#$D1#$96#$D0#$B6' '#$D0#$BC#$D0#$BE#$D0#$B4#$D1#$83#$D0#$BB#$D1#$8F#$D0#$BC#$D0#$B8); Halt(1); end;
    if ModuleCount >= KISTOCHKA_MAX_MODULES - 1 then
      begin WriteLn('kistochka: '#$D0#$B7#$D0#$B0#$D0#$B1#$D0#$B0#$D0#$B3#$D0#$B0#$D1#$82#$D0#$BE' '#$D0#$BC#$D0#$BE#$D0#$B4#$D1#$83#$D0#$BB#$D1#$96#$D0#$B2); Halt(1); end;
    { Арену вже взято кожним розібраним модулем і кожним, що зараз у стеку
      обходу, тож місце в пулі рахуємо як ModuleCount + VisitingCount. }
    if ModuleCount + VisitingCount >= ArenaCapacity then
      begin WriteLn('kistochka: '#$D0#$B7#$D0#$B0#$D0#$B1#$D0#$B0#$D0#$B3#$D0#$B0#$D1#$82#$D0#$BE' '#$D0#$BC#$D0#$BE#$D0#$B4#$D1#$83#$D0#$BB#$D1#$96#$D0#$B2' '#$D0#$B4#$D0#$BB#$D1#$8F' '#$D0#$BF#$D1#$83#$D0#$BB#$D1#$83' '#$D0#$B0#$D1#$80#$D0#$B5#$D0#$BD); Halt(2); end;
    LoadModule(UnitPath);
  end;
  Dec(VisitingCount);
  ModulePaths[ModuleCount] := Path;
  ModuleDir := DirectoryOf(Path);
  PathStart := Length(ModuleDir) + 1;
  ModuleName := '';
  for K := PathStart to Length(Path) do
  begin
    C := Path[K];
    if (C >= 'A') and (C <= 'Z') then
      C := Chr(Ord(C) + 32);
    AppendChar(ModuleName, C);
  end;
  NameLength := Length(ModuleName);
  if NameLength >= 4 then
    if (ModuleName[NameLength - 3] = '.') and
       (ModuleName[NameLength - 2] = 'p') and
       (ModuleName[NameLength - 1] = 'a') and
       (ModuleName[NameLength] = 's') then
      ModuleName[0] := Chr(NameLength - 4);
  ModuleNames[ModuleCount] := ModuleName;
  Modules[ModuleCount] := Module;
  Inc(ModuleCount);
end;

begin
  ShowAst := False;
  DiagMode := False;
  BufferStatsEnabled := False;
  BufferAllocationCount := 0;
  BufferReleaseCount := 0;
  BufferLiveBytes := 0;
  BufferPeakBytes := 0;
  OutputName := '';
  MainName := '';
  SearchCount := 0;
  ModuleCount := 0;
  VisitingCount := 0;
  ArenaCapacity := ArenaPoolBytes div SizeOf(TAstArena);
  ReadCommandLine;
  I := 1;
  while I < CommandArgCount do
  begin
    ArgumentOffset := ArgumentOffsets[I];
    ArgumentLength := ArgumentLengths[I];

    if (ArgumentLength = 5) and (CommandLine[ArgumentOffset] = '-') and
       (CommandLine[ArgumentOffset + 1] = '-') and
       (CommandLine[ArgumentOffset + 2] = 'a') and
       (CommandLine[ArgumentOffset + 3] = 's') and
       (CommandLine[ArgumentOffset + 4] = 't') then
      ShowAst := True
    else if (ArgumentLength = 14) and
            (CommandLine[ArgumentOffset] = '-') and
            (CommandLine[ArgumentOffset + 1] = '-') and
            (CommandLine[ArgumentOffset + 2] = 'b') and
            (CommandLine[ArgumentOffset + 3] = 'u') and
            (CommandLine[ArgumentOffset + 4] = 'f') and
            (CommandLine[ArgumentOffset + 5] = 'f') and
            (CommandLine[ArgumentOffset + 6] = 'e') and
            (CommandLine[ArgumentOffset + 7] = 'r') and
            (CommandLine[ArgumentOffset + 8] = '-') and
            (CommandLine[ArgumentOffset + 9] = 's') and
            (CommandLine[ArgumentOffset + 10] = 't') and
            (CommandLine[ArgumentOffset + 11] = 'a') and
            (CommandLine[ArgumentOffset + 12] = 't') and
            (CommandLine[ArgumentOffset + 13] = 's') then
      BufferStatsEnabled := True
    else if (ArgumentLength = 6) and (CommandLine[ArgumentOffset] = '-') and
            (CommandLine[ArgumentOffset + 1] = '-') and
            (CommandLine[ArgumentOffset + 2] = 'd') and
            (CommandLine[ArgumentOffset + 3] = 'i') and
            (CommandLine[ArgumentOffset + 4] = 'a') and
            (CommandLine[ArgumentOffset + 5] = 'g') then
      DiagMode := True
    else if (ArgumentLength = 6) and (CommandLine[ArgumentOffset] = '-') and
            (CommandLine[ArgumentOffset + 1] = 'T') and
            (CommandLine[ArgumentOffset + 2] = 'u') and
            (CommandLine[ArgumentOffset + 3] = 'e') and
            (CommandLine[ArgumentOffset + 4] = 'f') and
            (CommandLine[ArgumentOffset + 5] = 'i') then
      SetCodeTarget(ctUefi)
    else if (ArgumentLength = 7) and (CommandLine[ArgumentOffset] = '-') and
            (CommandLine[ArgumentOffset + 1] = 'T') and
            (CommandLine[ArgumentOffset + 2] = 'l') and
            (CommandLine[ArgumentOffset + 3] = 'i') and
            (CommandLine[ArgumentOffset + 4] = 'n') and
            (CommandLine[ArgumentOffset + 5] = 'u') and
            (CommandLine[ArgumentOffset + 6] = 'x') then
      SetCodeTarget(ctLinux)
    else if (ArgumentLength = 2) and (CommandLine[ArgumentOffset] = '-') and
            (CommandLine[ArgumentOffset + 1] = 'o') and
            (I < CommandArgCount - 1) then
    begin
      Inc(I);
      CopyArgument(I, 0, OutputName);
    end
    else if (ArgumentLength >= 3) and
            (CommandLine[ArgumentOffset] = '-') and
            (CommandLine[ArgumentOffset + 1] = 'F') and
            (CommandLine[ArgumentOffset + 2] = 'u') and
            (SearchCount < 15) then
    begin
      SearchDirBuffer := '';
      if ArgumentLength > 3 then
        CopyArgument(I, 3, SearchDirBuffer)
      else if I < CommandArgCount - 1 then
      begin
        Inc(I);
        CopyArgument(I, 0, SearchDirBuffer);
      end;
      if Length(SearchDirBuffer) <> 0 then
        AppendChar(SearchDirBuffer, '/');
      SearchDirs[SearchCount] := SearchDirBuffer;
      Inc(SearchCount);
    end
    else if Length(MainName) = 0 then
      CopyArgument(I, 0, MainName)
    else
    begin
      MainName := '';
      Break;
    end;
    Inc(I);
  end;
  if (Length(MainName) = 0) or (ShowAst and (Length(OutputName) <> 0)) then
  begin
    WriteLn(#$D0#$92#$D0#$B8#$D0#$BA#$D0#$BE#$D1#$80#$D0#$B8#$D1#$81#$D1#$82#$D0#$B0#$D0#$BD#$D0#$BD#$D1#$8F': kistochka [--diag] [--buffer-stats] [--ast | -o '#$D0#$92#$D0#$98#$D0#$A5#$D0#$86#$D0#$94' [-Tlinux|-Tuefi] [-Fu '#$D0#$A2#$D0#$95#$D0#$9A#$D0#$90']...] '#$D0#$A4#$D0#$90#$D0#$99#$D0#$9B'.pas');
    Halt(2);
  end;

  { Тека програми шукається першою. }
  for I := SearchCount downto 1 do
    SearchDirs[I] := SearchDirs[I - 1];
  SearchDirs[0] := DirectoryOf(MainName);
  Inc(SearchCount);

  if Length(OutputName) = 0 then
  begin
    ModuleCount := 0;
    ParseModule(MainName, Modules[0]);
    WriteLn('Kistochka: syntax accepted');
    if ShowAst then
      WriteAst(Modules[0].Arena^);
    ReleaseModuleSources(Modules, 1);
    WriteBufferStats;
    Halt(0);
  end;

  LoadModule(MainName);
  if not GenerateElfModules(Modules, ModuleCount, Image, ImageLength,
    CodeError, CodeOffset, CodeModule) then
  begin
    if DiagMode then
    begin
      if (CodeModule >= 0) and (CodeModule < ModuleCount) then
      begin
        LineColumnOf(Modules[CodeModule].Source, Modules[CodeModule].SourceLength,
          CodeOffset, CodeLine, CodeColumn);
        Write(ModulePaths[CodeModule], '(', CodeLine, ',', CodeColumn, ') Error: ');
      end
      else
        Write(MainName, '(1,1) Error: ');
      WriteLn(CodeErrorText(CodeError));
    end
    else
    begin
      Write('Kistochka: '#$D0#$BA#$D0#$BE#$D0#$B4#$D1#$83' '#$D0#$BD#$D0#$B5' '#$D1#$81#$D1#$82#$D0#$B2#$D0#$BE#$D1#$80#$D0#$B5#$D0#$BD#$D0#$BE', '#$D0#$BF#$D1#$80#$D0#$B8#$D1#$87#$D0#$B8#$D0#$BD#$D0#$B0' ');
      Write(Ord(CodeError));
      Write(', '#$D0#$B1#$D0#$B0#$D0#$B9#$D1#$82' ');
      Write(CodeOffset);
      if (CodeModule >= 0) and (CodeModule < ModuleCount) then
      begin
        Write(', '#$D0#$BC#$D0#$BE#$D0#$B4#$D1#$83#$D0#$BB#$D1#$8C' ');
        Write(ModuleNames[CodeModule]);
      end;
      WriteLn;
    end;
    { Координати вже знято, тому тепер джерела можна звільнити. }
    ReleaseModuleSources(Modules, ModuleCount);
    WriteBufferStats;
    Halt(1);
  end;
  { Жоден подальший крок драйвера не читає джерела модулів. }
  ReleaseModuleSources(Modules, ModuleCount);
  WriteBufferStats;
  { Запис - теж сисколом: Rewrite/BlockWrite/Close так само тягнуть
    файловий RTL. Права 0755 ставить сам open, тож окремий chmod не потрібен. }
  Fd := OpenSyscall(PathZ(OutputName), O_WRONLY or O_CREAT or O_TRUNC, 493);
  if Fd < 0 then
  begin
    Write('kistochka: '#$D0#$BD#$D0#$B5' '#$D0#$B2#$D0#$B4#$D0#$B0#$D0#$BB#$D0#$BE#$D1#$81#$D1#$8F' '#$D1#$81#$D1#$82#$D0#$B2#$D0#$BE#$D1#$80#$D0#$B8#$D1#$82#$D0#$B8' '#$D1#$84#$D0#$B0#$D0#$B9#$D0#$BB', '#$D0#$BA#$D0#$BE#$D0#$B4' = ');
    WriteLn(-Fd);
    Halt(2);
  end;
  Written := 0;
  while Written < ImageLength do
  begin
    Got := WriteSyscall(Fd, @Image[Written], ImageLength - Written);
    if Got <= 0 then
    begin
      CloseSyscall(Fd);
      Write('kistochka: '#$D0#$BD#$D0#$B5' '#$D0#$B2#$D0#$B4#$D0#$B0#$D0#$BB#$D0#$BE#$D1#$81#$D1#$8F' '#$D0#$B7#$D0#$B0#$D0#$BF#$D0#$B8#$D1#$81#$D0#$B0#$D1#$82#$D0#$B8' '#$D1#$84#$D0#$B0#$D0#$B9#$D0#$BB', '#$D0#$BA#$D0#$BE#$D0#$B4' = ');
      WriteLn(-Got);
      Halt(2);
    end;
    Inc(Written, Got);
  end;
  CloseSyscall(Fd);
  Halt(0);
end.
