{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виконувана оболонка К╕сточки: чита╓ файл, перев╕ря╓ граматику й буду╓ AST;
  з -o збира╓ ELF разом з ус╕ма модулями з uses (шука╓ ╖х поруч ╕з програмою
  та в теках -Fu). }

program kistochka;

{$mode objfpc}{$H-}{$J-}{$asmmode intel}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

uses
  kistochka_parser, kistochka_ast, kistochka_codegen;

{ Права доступу без BaseUnix: прямий syscall chmod (90 на x86-64).
  Аргументи вже лежать у rdi (шлях) ╕ rsi (режим), тож т╕ло - це лише
  номер виклику. Так драйвер лиша╓ться в п╕дмножин╕, яку К╕сточка збира╓
  сама, ╕ не тягне динам╕чного л╕нкування. }
function ChmodSyscall(Path: PChar; Mode: LongWord): LongInt;
  assembler; nostackframe;
asm
  mov rax, 90
  syscall
  ret
end;

{ Читання файла без файлового RTL: `File`, `Assign`, `Reset`, `BlockRead`,
  `FileSize`, `Close` ╕ `IOResult` тягнуть за собою модуль System, якого в
  образ╕ нема╓. Тому драйвер сам кличе open(2), read(0) ╕ close(3) - так само,
  як уже кличе chmod(90). Це ╕ ╓ та частина "маленького RTL", без яко╖
  самозб╕р упиралася в `InputFile: File`. }
{ ShortString не гаранту╓ нуля в к╕нц╕, а open(2) чита╓ рядок до нуля.
  Тому перед сисколом кладемо шлях у буфер ╕з терм╕натором. }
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
  { Прапорц╕ open(2) ╕ права створеного файла (0755). }
  O_RDONLY = 0;
  O_WRONLY = 1;
  O_CREAT = 64;
  O_TRUNC = 512;
  MaxSourceBytes = 1048576;
  { Пул арен: р╕вно 16 арен. Купа драйверов╕ не потр╕бна - арен╕ досить
    статичного буфера, а New() у п╕дмножин╕ К╕сточки нема╓. Це й прибира╓
    останню ст╕ну саморозбору: New(Module.Arena).
    Розм╕р арени зада╓ KISTOCHKA_AST_MAX_NODES (65536 вузл╕в x 48 байт =
    3145728), тож 16 арен - це 50331648 байт. Ск╕льки арен реально влазить,
    раху╓ ArenaCapacity у рантайм╕ через SizeOf(TAstArena): якщо TAstNode
    виросте, м╕стк╕сть зменшиться, ╕ драйвер в╕дмовить ╕з поясненням, а не
    напише за межу. 16 - бо самозб╕рка К╕сточки це 15 власних модул╕в плюс
    головна програма; 8 арен (як було п╕сля п╕дняття меж╕ вузл╕в) на
    самозб╕рку не вистача╓. }
  ArenaPoolModules = 16;
  ArenaPoolBytes = ArenaPoolModules * 3145728;

type
  TArenaPool = array[0..ArenaPoolBytes - 1] of Byte;

var
  ArenaPool: TArenaPool;
  ArenaUsed: LongInt;
  { Ск╕льки арен влазить у пул - це ╕ ╓ справжня межа к╕лькост╕
    модул╕в; раху╓мо з розм╕ру пулу, щоб не тримати другу сталу. }
  ArenaCapacity: LongInt;
  ShowAst: Boolean;
  DiagMode: Boolean;          { --diag: пов╕домлення у формат╕ FPC "файл(рядок,стовпець) Error: текст" }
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
  Visiting: array[0..KISTOCHKA_MAX_MODULES - 1] of ShortString;
  VisitingCount: LongInt;
  SearchDirs: array[0..15] of ShortString;
  SearchCount: LongInt;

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

function DirectoryOf(const Path: ShortString): ShortString;
var
  K: LongInt;
begin
  for K := Length(Path) downto 1 do
    if (Path[K] = '/') or (Path[K] = '\') then
      Exit(Copy(Path, 1, K));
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
    peLexical: Result := 'лексична помилка (символ, л╕терал або директива поза п╕дмножиною)';
    peForbiddenConstruct: Result := 'конструкц╕я поза п╕дмножиною К╕сточки';
    peUnexpectedToken: Result := 'неоч╕куваний елемент';
    peExpectedIdentifier: Result := 'оч╕кувався ╕дентиф╕катор';
    peExpectedType: Result := 'оч╕кувався тип';
    peExpectedStatement: Result := 'оч╕кувався оператор';
    peTrailingInput: Result := 'зайвий текст п╕сля програми';
    peAstFailure: Result := 'дерево програми завелике (межа вузл╕в)';
    peNestingLimit: Result := 'перевищено межу вкладеност╕';
  else
    Result := 'нев╕дома в╕дмова';
  end;
end;

function CodeErrorText(Code: TCodeError): ShortString;
begin
  case Code of
    ceNotProgram: Result := 'це не програма: код створю╓ться лише для program';
    ceUnsupported: Result := 'ця конструкц╕я поки не п╕дтриму╓ться генератором коду';
    ceUnknownName: Result := 'нев╕доме ╕м''я';
    ceDuplicateName: Result := '╕м''я вже оголошено';
    ceTypeMismatch: Result := 'типи не зб╕гаються';
    ceNumberRange: Result := 'число поза межами типу';
    ceTooLarge: Result := 'надто великий зразок (кадр, масив або образ)';
  else
    Result := 'код не створено';
  end;
end;

{ Рядок ╕ стовпець (з 1) для зсуву в текст╕. }
procedure LineColumnOf(Source: PChar; Length, Offset: LongInt;
  out Line, Column: LongInt);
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
      { Самотн╕й CR - теж переведення рядка, як у лексер╕. У пар╕ CRLF
        рядок зб╕льшу╓ LF, як ╕ ран╕ше: координати звичайних файл╕в не
        зм╕нюються. }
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

procedure Stop(const Message: ShortString; Code: LongInt);
begin
  WriteLn(Message);
  Halt(Code);
end;

{ Чита╓ файл у купу через сисколи; помилки завершують програму. }
function AllocateBuffer(Size: LongInt): PChar;
begin
  if MapSyscall(Size) <> 0 then
    Halt(2);
  AllocateBuffer := MappedBuffer;
end;

procedure ReleaseBuffer(Buffer: PChar; Size: LongInt);
begin
  if UnmapSyscall(Buffer, Size) <> 0 then
    Halt(2);
end;

function ReadSource(const Path: ShortString; out Length: LongInt): PChar;
var
  Buffer: PChar;
  Fd, Total, Got: LongInt;
begin
  Fd := OpenSyscall(PathZ(Path), O_RDONLY, 0);
  if Fd < 0 then
  begin
    Write('kistochka: не вдалося в╕дкрити файл, код = ');
    WriteLn(-Fd);
    Halt(2);
  end;
  { Чита╓мо на один байт б╕льше за межу: файл р╕вно 1 MiB мусить пройти,
    а 1 MiB + 1 - в╕дмовити. }
  Buffer := AllocateBuffer(MaxSourceBytes + 2);
  Total := 0;
  repeat
    Got := ReadSyscall(Fd, Buffer + Total, MaxSourceBytes + 1 - Total);
    if Got < 0 then
    begin
      CloseSyscall(Fd);
      Write('kistochka: помилка читання файла, код = ');
      WriteLn(-Got);
      Halt(2);
    end;
    Inc(Total, Got);
  until (Got = 0) or (Total > MaxSourceBytes);
  CloseSyscall(Fd);
  if Total > MaxSourceBytes then
    Stop('kistochka: файл б╕льший за межу 1 MiB', 2);
  Buffer[Total] := #0;
  Length := Total;
  ReadSource := Buffer;
end;

{ М╕сце п╕д арену з пулу. AstInit усередин╕ розбору сам ╖╖ ╕н╕ц╕ал╕зу╓,
  тому зануляти наперед не треба. }
function AllocArena: PAstArena;
begin
  if ArenaUsed + SizeOf(TAstArena) > ArenaPoolBytes then
  begin
    WriteLn('kistochka: арени не вл╕зли в пул, зб╕льш ArenaPoolBytes');
    Halt(2);
  end;
  Result := PAstArena(@ArenaPool[ArenaUsed]);
  Inc(ArenaUsed, SizeOf(TAstArena));
end;

{ --- директива включення: текстове включення до розбору ----------------

  Включення розгортаються в драйвер╕, до розбору, а не стеком буфер╕в
  у лексер╕: лексер трима╓ один буфер, ╕ LexerInit кличуть п'ять раз╕в
  ╕з п╕дд╕апазон╕в того самого тексту. Розгортання тут не ч╕па╓ жодного
  з цих виклик╕в.

  Ц╕на: байти й рядки в пов╕домленнях розбору рахуються вже за
  розгорнутим текстом, а не за файлом на диску. }

const
  MaxIncludeDepth = 4;

{ Тека файла: усе до останнього '/', разом ╕з ним. }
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

{ Директива включення (I або INCLUDE у ф╕гурних дужках з $) на позиц╕╖ Pos.
  NameStart ╕ NameLen вказують на ╕м'я, AfterDir - позиц╕я одразу за
  закривною дужкою. }
function MatchIncludeDirective(const Source: PChar; SourceLength, Pos: LongInt;
  out NameStart, NameLen, AfterDir: LongInt): Boolean;
var
  I, K: LongInt;
  { Ран╕ше тут був ShortString - керований рядок, якого К╕сточка не
    зна╓, ╕ саморозб╕р падав на оголошенн╕. Слово директиви коротке
    й в╕доме, тож досить масиву символ╕в. }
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
  { П╕сля слова мусить бути проб╕л: директиви FPC про контроль
    вводу-виводу (I з м╕нусом або плюсом) - не включення. }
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

function FileIsReadable(const Path: ShortString): Boolean;
var
  Probe: File;
  Code: Word;
begin
  FileIsReadable := False;
  Assign(Probe, Path);
  {$I-}
  Reset(Probe, 1);
  Code := IOResult;
  {$I+}
  if Code <> 0 then
    Exit;
  {$I-}
  Close(Probe);
  Code := IOResult;
  {$I+}
  FileIsReadable := True;
end;

{ Шука╓ включення поруч ╕з файлом, дал╕ в теках -Fu. }
function FindInclude(const Name, BaseDir: ShortString;
  out Found: ShortString): Boolean;
var
  I: LongInt;
  Candidate: ShortString;
begin
  FindInclude := False;
  Found := '';
  Candidate := BaseDir + Name;
  if FileIsReadable(Candidate) then
  begin
    Found := Candidate;
    FindInclude := True;
    Exit;
  end;
  for I := 0 to SearchCount - 1 do
  begin
    Candidate := SearchDirs[I] + Name;
    if FileIsReadable(Candidate) then
    begin
      Found := Candidate;
      FindInclude := True;
      Exit;
    end;
  end;
end;

{ Безпечне дописування до розгорнутого джерела. Корисна межа лиша╓ться
  р╕вно MaxSourceBytes; буфер ма╓ ще один байт лише для завершального нуля.
  Count ╕ DestLength перев╕ряються до в╕дн╕мання/коп╕ювання, тож додавання
  не може переповнити л╕чильник або вийти за межу вид╕лення.
  Розгортання включень кличе цю процедуру на КОЖЕН байт джерела, а Count
  там майже завжди 1. Виклик ╕з Move з╕ зм╕нним Count коштував виклик ╕
  memmove на байт; inline прибира╓ виклик, а окрема г╕лка для одного байта -
  ще й memmove. Повед╕нка та сама: один байт коп╕ю╓ться в Dest[DestLength]. }
procedure AppendIncludeBytes(Dest: PChar; var DestLength: LongInt;
  Data: PChar; Count: LongInt); inline;
begin
  if (Count < 0) or (DestLength < 0) or
     (DestLength > MaxSourceBytes) then
    Stop('kistochka: п╕сля включень текст б╕льший за межу 1 MiB', 2);
  if Count > MaxSourceBytes - DestLength then
    Stop('kistochka: п╕сля включень текст б╕льший за межу 1 MiB', 2);
  if Count = 1 then
    Dest[DestLength] := Data^
  else if Count > 0 then
    Move(Data^, Dest[DestLength], Count);
  Inc(DestLength, Count);
end;

{ Завершальний нуль ма╓ власну перев╕рку: AppendIncludeBytes гаранту╓,
  що довжина корисного тексту не перевищу╓ MaxSourceBytes. }
procedure FinishIncludeBuffer(Dest: PChar; DestLength: LongInt);
begin
  if (DestLength < 0) or (DestLength > MaxSourceBytes) then
    Stop('kistochka: п╕сля включень текст б╕льший за межу 1 MiB', 2);
  Dest[DestLength] := #0;
end;

function ExpandIncludes(const Source: PChar; SourceLength: LongInt;
  const BaseDir: ShortString; Depth: LongInt; out OutLength: LongInt): PChar;
var
  OutBuf: PChar;
  OutLen, I, K, NameStart, NameLen, AfterDir: LongInt;
  InnerLen, ExpandedLen: LongInt;
  Name, Found: ShortString;
  Inner, Expanded: PChar;
  C: Char;
  InString, InLineComment: Boolean;
  BraceDepth, StarDepth: LongInt;
begin
  { Один додатковий байт - лише п╕д NUL; корисна межа не росте. }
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
    if MatchIncludeDirective(Source, SourceLength, I,
      NameStart, NameLen, AfterDir) then
    begin
      if Depth >= MaxIncludeDepth then
        Stop('kistochka: включення вкладене глибше за межу 4', 2);
      { Name - ShortString: в╕дхиля╓мо довший шлях до першого запису в нього. }
      if (NameLen <= 0) or (NameLen > 255) then
        Stop('kistochka: ╕м''я включення довше за 255 байт╕в', 2);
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
        Write('kistochka: не знайдено включення ');
        WriteLn(Name);
        Halt(2);
      end;
      Inner := ReadSource(Found, InnerLen);
      Expanded := ExpandIncludes(Inner, InnerLen, DirOf(Found), Depth + 1,
        ExpandedLen);
      ReleaseBuffer(Inner, MaxSourceBytes + 2);
      AppendIncludeBytes(OutBuf, OutLen, Expanded, ExpandedLen);
      ReleaseBuffer(Expanded, MaxSourceBytes + 1);
      I := AfterDir;
    end
    else if C = '{' then
    begin
      BraceDepth := 1;
      AppendIncludeBytes(OutBuf, OutLen, @C, 1);
      Inc(I);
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

procedure ParseModule(const Path: ShortString; out Module: TModule);
var
  Error: TParseError;
  Raw: PChar;
  RawLength: LongInt;
begin
  Raw := ReadSource(Path, RawLength);
  Module.Source := ExpandIncludes(Raw, RawLength, DirOf(Path), 0,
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
    Write('Kistochka: в╕дмова, код помилки ');
    Write(Ord(Error.Code));
    Write(', рядок ');
    Write(Error.Line);
    Write(', стовпець ');
    Write(Error.Column);
    Write(', байт ');
    Write(Error.Offset);
    if ModuleCount + VisitingCount > 0 then
    begin
      Write(', файл ');
      Write(Path);
    end;
    WriteLn;
    Halt(1);
  end;
end;

function FindUnitFile(const Name: ShortString): ShortString;
var
  K: LongInt;
  Candidate: ShortString;
begin
  for K := 0 to SearchCount - 1 do
  begin
    Candidate := SearchDirs[K] + Name + '.pas';
    if FileExists(Candidate) then
      Exit(Candidate);
    Candidate := SearchDirs[K] + LowerText(Name) + '.pas';
    if FileExists(Candidate) then
      Exit(Candidate);
  end;
  FindUnitFile := '';
end;

{ Завантажу╓ модуль ╕, спершу, усе, що в╕н використову╓. }
procedure LoadModule(const Path: ShortString);
var
  Module: TModule;
  Cursor, NameOffset, NameLength, K: LongInt;
  Qualified: Boolean;
  Name, UnitPath: ShortString;
  Known: Boolean;
begin
  { Visiting[] ма╓ р╕вно KISTOCHKA_MAX_MODULES ком╕рок: ланцюг uses, довший
    за це, ран╕ше писав би за межу масиву. }
  if VisitingCount >= KISTOCHKA_MAX_MODULES then
    Stop('kistochka: занадто глибокий ланцюг uses', 1);
  ParseModule(Path, Module);
  Visiting[VisitingCount] := Path;
  Inc(VisitingCount);
  Cursor := 0;
  while NextUsedUnit(Module.Source, Module.SourceLength, Cursor, NameOffset,
    NameLength, Qualified) do
  begin
    { Складен╕ ╕мена (wsm.memmap, wsm.serial) - це звичайн╕ модул╕ ядра:
      крапка в ╕мен╕ не робить його ╕ншим. Межа на довжину лиша╓ться, бо
      Name - ShortString. }
    if NameLength > 60 then
      Stop('kistochka: задовге ╕м''я модуля у uses', 1);
    SetLength(Name, NameLength);
    Move(Module.Source[NameOffset], Name[1], NameLength);
    Known := False;
    for K := 0 to ModuleCount - 1 do
      if LowerText(ModuleNames[K]) = LowerText(Name) then
        Known := True;
    if Known then
      Continue;
    UnitPath := FindUnitFile(Name);
    if UnitPath = '' then
    begin
      Write('kistochka: модуль не знайдено: ');
      WriteLn(Name);
      Halt(1);
    end;
    for K := 0 to VisitingCount - 1 do
      if Visiting[K] = UnitPath then
        Stop('kistochka: цикл м╕ж модулями', 1);
    if ModuleCount >= KISTOCHKA_MAX_MODULES - 1 then
      Stop('kistochka: забагато модул╕в', 1);
    { Арену вже взято кожним роз╕браним модулем ╕ кожним, що зараз у стеку
      обходу, тож м╕сце в пул╕ раху╓мо як ModuleCount + VisitingCount. }
    if ModuleCount + VisitingCount >= ArenaCapacity then
      Stop('kistochka: забагато модул╕в для пулу арен', 2);
    LoadModule(UnitPath);
  end;
  Dec(VisitingCount);
  ModulePaths[ModuleCount] := Path;
  ModuleNames[ModuleCount] := LowerText(Copy(Path, Length(DirectoryOf(Path)) + 1,
    Length(Path)));
  { Вилуча╓мо лише к╕нцеве розширення; крапки в основ╕ ╕мен╕ збер╕га╓мо. }
  if Length(ModuleNames[ModuleCount]) >= 4 then
    if Copy(ModuleNames[ModuleCount], Length(ModuleNames[ModuleCount]) - 3, 4) = '.pas' then
      Delete(ModuleNames[ModuleCount], Length(ModuleNames[ModuleCount]) - 3, 4);
  Modules[ModuleCount] := Module;
  Inc(ModuleCount);
end;

begin
  ShowAst := False;
  DiagMode := False;
  OutputName := '';
  MainName := '';
  SearchCount := 0;
  ModuleCount := 0;
  VisitingCount := 0;
  ArenaCapacity := ArenaPoolBytes div SizeOf(TAstArena);
  I := 1;
  while I <= ParamCount do
  begin
    if ParamStr(I) = '--ast' then
      ShowAst := True
    else if ParamStr(I) = '--diag' then
      DiagMode := True
    else if ParamStr(I) = '-Tuefi' then
      SetCodeTarget(ctUefi)
    else if ParamStr(I) = '-Tlinux' then
      SetCodeTarget(ctLinux)
    else if (ParamStr(I) = '-o') and (I < ParamCount) then
    begin
      Inc(I);
      OutputName := ParamStr(I);
    end
    else if (Copy(ParamStr(I), 1, 3) = '-Fu') and (SearchCount < 15) then
    begin
      if Length(ParamStr(I)) > 3 then
        SearchDirs[SearchCount] := Copy(ParamStr(I), 4, 250)
      else if I < ParamCount then
      begin
        Inc(I);
        SearchDirs[SearchCount] := ParamStr(I);
      end;
      if (SearchDirs[SearchCount] <> '') and
         (SearchDirs[SearchCount][Length(SearchDirs[SearchCount])] <> '/') then
        SearchDirs[SearchCount] := SearchDirs[SearchCount] + '/';
      Inc(SearchCount);
    end
    else if MainName = '' then
      MainName := ParamStr(I)
    else
    begin
      MainName := '';
      Break;
    end;
    Inc(I);
  end;
  if (MainName = '') or (ShowAst and (OutputName <> '')) then
  begin
    WriteLn('Використання: kistochka [--diag] [--ast | -o ВИХ╤Д [-Tlinux|-Tuefi] [-Fu ТЕКА]...] ФАЙЛ.pas');
    Halt(2);
  end;

  { Тека програми шука╓ться першою. }
  for I := SearchCount downto 1 do
    SearchDirs[I] := SearchDirs[I - 1];
  SearchDirs[0] := DirectoryOf(MainName);
  Inc(SearchCount);

  if OutputName = '' then
  begin
    ModuleCount := 0;
    ParseModule(MainName, Modules[0]);
    WriteLn('Kistochka: syntax accepted');
    if ShowAst then
      WriteAst(Modules[0].Arena^);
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
      Halt(1);
    end;
    Write('Kistochka: коду не створено, причина ');
    Write(Ord(CodeError));
    Write(', байт ');
    Write(CodeOffset);
    if (CodeModule >= 0) and (CodeModule < ModuleCount) then
    begin
      Write(', модуль ');
      Write(ModuleNames[CodeModule]);
    end;
    WriteLn;
    Halt(1);
  end;
  { Запис - теж сисколом: Rewrite/BlockWrite/Close так само тягнуть
    файловий RTL. Права 0755 ставить сам open, тож окремий chmod не потр╕бен. }
  Fd := OpenSyscall(PathZ(OutputName), O_WRONLY or O_CREAT or O_TRUNC, 493);
  if Fd < 0 then
  begin
    Write('kistochka: не вдалося створити файл, код = ');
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
      Write('kistochka: не вдалося записати файл, код = ');
      WriteLn(-Got);
      Halt(2);
    end;
    Inc(Written, Got);
  end;
  CloseSyscall(Fd);
  Halt(0);
end.
