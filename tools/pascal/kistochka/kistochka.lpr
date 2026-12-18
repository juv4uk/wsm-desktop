{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виконувана оболонка К╕сточки: чита╓ файл, перев╕ря╓ граматику й буду╓ AST;
  з -o збира╓ ELF разом з ус╕ма модулями з uses (шука╓ ╖х поруч ╕з програмою
  та в теках -Fu). }

program kistochka;

{$mode objfpc}{$H-}{$J-}{$asmmode intel}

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

const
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
  TSourceBuffer = array[0..MaxSourceBytes - 1] of Char;
  PSourceBuffer = ^TSourceBuffer;
  TArenaPool = array[0..ArenaPoolBytes - 1] of Byte;

var
  ArenaPool: TArenaPool;
  ArenaUsed: LongInt;
  { Ск╕льки арен влазить у пул - це ╕ ╓ справжня межа к╕лькост╕
    модул╕в; раху╓мо з розм╕ру пулу, щоб не тримати другу сталу. }
  ArenaCapacity: LongInt;
  InputFile: File;
  FileBytes: Int64;
  BytesRead: LongInt;
  IoCode: LongInt;
  ShowAst: Boolean;
  DiagMode: Boolean;          { --diag: пов╕домлення у формат╕ FPC "файл(рядок,стовпець) Error: текст" }
  OutputName: ShortString;
  MainName: ShortString;
  Image: TImage;
  ImageLength, CodeOffset, CodeModule: LongInt;
  CodeError: TCodeError;
  OutputFile: File;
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
  Probe: File;
begin
  Assign(Probe, Path);
  {$I-}
  Reset(Probe, 1);
  {$I+}
  FileExists := IOResult = 0;
  if FileExists then
  begin
    {$I-}
    Close(Probe);
    {$I+}
    IoCode := IOResult;
  end;
end;

function ParseErrorText(Code: TParseErrorCode): ShortString;
begin
  case Code of
    peLexical: Result := #$CC#$C5#$CB#$D3#$C9#$DE#$CE#$C1' '#$D0#$CF#$CD#$C9#$CC#$CB#$C1' ('#$D3#$C9#$CD#$D7#$CF#$CC', '#$CC#$A6#$D4#$C5#$D2#$C1#$CC' '#$C1#$C2#$CF' '#$C4#$C9#$D2#$C5#$CB#$D4#$C9#$D7#$C1' '#$D0#$CF#$DA#$C1' '#$D0#$A6#$C4#$CD#$CE#$CF#$D6#$C9#$CE#$CF#$C0')';
    peForbiddenConstruct: Result := #$CB#$CF#$CE#$D3#$D4#$D2#$D5#$CB#$C3#$A6#$D1' '#$D0#$CF#$DA#$C1' '#$D0#$A6#$C4#$CD#$CE#$CF#$D6#$C9#$CE#$CF#$C0' '#$EB#$A6#$D3#$D4#$CF#$DE#$CB#$C9'';
    peUnexpectedToken: Result := #$CE#$C5#$CF#$DE#$A6#$CB#$D5#$D7#$C1#$CE#$C9#$CA' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4'';
    peExpectedIdentifier: Result := #$CF#$DE#$A6#$CB#$D5#$D7#$C1#$D7#$D3#$D1' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2'';
    peExpectedType: Result := #$CF#$DE#$A6#$CB#$D5#$D7#$C1#$D7#$D3#$D1' '#$D4#$C9#$D0'';
    peExpectedStatement: Result := #$CF#$DE#$A6#$CB#$D5#$D7#$C1#$D7#$D3#$D1' '#$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2'';
    peTrailingInput: Result := #$DA#$C1#$CA#$D7#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4' '#$D0#$A6#$D3#$CC#$D1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9'';
    peAstFailure: Result := #$C4#$C5#$D2#$C5#$D7#$CF' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C5' ('#$CD#$C5#$D6#$C1' '#$D7#$D5#$DA#$CC#$A6#$D7')';
    peNestingLimit: Result := #$D0#$C5#$D2#$C5#$D7#$C9#$DD#$C5#$CE#$CF' '#$CD#$C5#$D6#$D5' '#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$CF#$D3#$D4#$A6'';
  else
    Result := #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'';
  end;
end;

function CodeErrorText(Code: TCodeError): ShortString;
begin
  case Code of
    ceNotProgram: Result := #$C3#$C5' '#$CE#$C5' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1': '#$CB#$CF#$C4' '#$D3#$D4#$D7#$CF#$D2#$C0#$A4#$D4#$D8#$D3#$D1' '#$CC#$C9#$DB#$C5' '#$C4#$CC#$D1' program';
    ceUnsupported: Result := #$C3#$D1' '#$CB#$CF#$CE#$D3#$D4#$D2#$D5#$CB#$C3#$A6#$D1' '#$D0#$CF#$CB#$C9' '#$CE#$C5' '#$D0#$A6#$C4#$D4#$D2#$C9#$CD#$D5#$A4#$D4#$D8#$D3#$D1' '#$C7#$C5#$CE#$C5#$D2#$C1#$D4#$CF#$D2#$CF#$CD' '#$CB#$CF#$C4#$D5'';
    ceUnknownName: Result := #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C5' '#$A6#$CD''''#$D1'';
    ceDuplicateName: Result := #$A6#$CD''''#$D1' '#$D7#$D6#$C5' '#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CF'';
    ceTypeMismatch: Result := #$D4#$C9#$D0#$C9' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$C0#$D4#$D8#$D3#$D1'';
    ceNumberRange: Result := #$DE#$C9#$D3#$CC#$CF' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$D4#$C9#$D0#$D5'';
    ceTooLarge: Result := #$CE#$C1#$C4#$D4#$CF' '#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$DA#$D2#$C1#$DA#$CF#$CB' ('#$CB#$C1#$C4#$D2', '#$CD#$C1#$D3#$C9#$D7' '#$C1#$C2#$CF' '#$CF#$C2#$D2#$C1#$DA')';
  else
    Result := #$CB#$CF#$C4' '#$CE#$C5' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'';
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

{ Чита╓ файл у купу; помилки завершують програму. }
function ReadSource(const Path: ShortString; out Length: LongInt): PChar;
var
  Buffer: PChar;
begin
  Assign(InputFile, Path);
  {$I-}
  Reset(InputFile, 1);
  IoCode := IOResult;
  {$I+}
  if IoCode <> 0 then
  begin
    Write('kistochka: '#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9' '#$C6#$C1#$CA#$CC', '#$CB#$CF#$C4' I/O = ');
    WriteLn(IoCode);
    Halt(2);
  end;
  {$I-}
  FileBytes := FileSize(InputFile);
  IoCode := IOResult;
  {$I+}
  if IoCode <> 0 then
  begin
    {$I-}
    Close(InputFile);
    {$I+}
    Write('kistochka: '#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D7#$C9#$DA#$CE#$C1#$DE#$C9#$D4#$C9' '#$D2#$CF#$DA#$CD#$A6#$D2' '#$C6#$C1#$CA#$CC#$C1', '#$CB#$CF#$C4' I/O = ');
    WriteLn(IoCode);
    Halt(2);
  end;
  if (FileBytes < 0) or (FileBytes > MaxSourceBytes) then
  begin
    {$I-}
    Close(InputFile);
    {$I+}
    Stop('kistochka: '#$C6#$C1#$CA#$CC' '#$C2#$A6#$CC#$D8#$DB#$C9#$CA' '#$DA#$C1' '#$CD#$C5#$D6#$D5' 1 MiB '#$C1#$C2#$CF' '#$CD#$C1#$A4' '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2'', 2);
  end;
  Length := LongInt(FileBytes);
  GetMem(Buffer, Length + 1);
  BytesRead := 0;
  if Length > 0 then
  begin
    {$I-}
    BlockRead(InputFile, Buffer^, Length, BytesRead);
    IoCode := IOResult;
    {$I+}
    if (IoCode <> 0) or (BytesRead <> Length) then
    begin
      {$I-}
      Close(InputFile);
      {$I+}
      Write('kistochka: '#$CE#$C5#$D0#$CF#$D7#$CE#$C5' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$C6#$C1#$CA#$CC#$C1', '#$CB#$CF#$C4' I/O = ');
      Write(IoCode);
      Write(', '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$CF' '#$C2#$C1#$CA#$D4#$A6#$D7' ');
      Write(BytesRead);
      Write(', '#$CF#$DE#$A6#$CB#$D5#$D7#$C1#$CC#$CF#$D3#$D1' ');
      WriteLn(Length);
      Halt(2);
    end;
  end;
  Buffer[Length] := #0;
  {$I-}
  Close(InputFile);
  IoCode := IOResult;
  {$I+}
  if IoCode <> 0 then
  begin
    Write('kistochka: '#$D0#$CF#$CD#$C9#$CC#$CB#$C1' '#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1' '#$C6#$C1#$CA#$CC#$C1', '#$CB#$CF#$C4' I/O = ');
    WriteLn(IoCode);
    Halt(2);
  end;
  ReadSource := Buffer;
end;

{ М╕сце п╕д арену з пулу. AstInit усередин╕ розбору сам ╖╖ ╕н╕ц╕ал╕зу╓,
  тому зануляти наперед не треба. }
function AllocArena: PAstArena;
begin
  if ArenaUsed + SizeOf(TAstArena) > ArenaPoolBytes then
  begin
    WriteLn('kistochka: '#$C1#$D2#$C5#$CE#$C9' '#$CE#$C5' '#$D7#$CC#$A6#$DA#$CC#$C9' '#$D7' '#$D0#$D5#$CC', '#$DA#$C2#$A6#$CC#$D8#$DB' ArenaPoolBytes');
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
  не може переповнити л╕чильник або вийти за межу вид╕лення. }
procedure AppendIncludeBytes(Dest: PChar; var DestLength: LongInt;
  Data: PChar; Count: LongInt);
begin
  if (Count < 0) or (DestLength < 0) or
     (DestLength > MaxSourceBytes) then
    Stop('kistochka: '#$D0#$A6#$D3#$CC#$D1' '#$D7#$CB#$CC#$C0#$DE#$C5#$CE#$D8' '#$D4#$C5#$CB#$D3#$D4' '#$C2#$A6#$CC#$D8#$DB#$C9#$CA' '#$DA#$C1' '#$CD#$C5#$D6#$D5' 1 MiB', 2);
  if Count > MaxSourceBytes - DestLength then
    Stop('kistochka: '#$D0#$A6#$D3#$CC#$D1' '#$D7#$CB#$CC#$C0#$DE#$C5#$CE#$D8' '#$D4#$C5#$CB#$D3#$D4' '#$C2#$A6#$CC#$D8#$DB#$C9#$CA' '#$DA#$C1' '#$CD#$C5#$D6#$D5' 1 MiB', 2);
  if Count > 0 then
    Move(Data^, Dest[DestLength], Count);
  Inc(DestLength, Count);
end;

{ Завершальний нуль ма╓ власну перев╕рку: AppendIncludeBytes гаранту╓,
  що довжина корисного тексту не перевищу╓ MaxSourceBytes. }
procedure FinishIncludeBuffer(Dest: PChar; DestLength: LongInt);
begin
  if (DestLength < 0) or (DestLength > MaxSourceBytes) then
    Stop('kistochka: '#$D0#$A6#$D3#$CC#$D1' '#$D7#$CB#$CC#$C0#$DE#$C5#$CE#$D8' '#$D4#$C5#$CB#$D3#$D4' '#$C2#$A6#$CC#$D8#$DB#$C9#$CA' '#$DA#$C1' '#$CD#$C5#$D6#$D5' 1 MiB', 2);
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
  OutBuf := GetMem(MaxSourceBytes + 1);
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
        Stop('kistochka: '#$D7#$CB#$CC#$C0#$DE#$C5#$CE#$CE#$D1' '#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$C5' '#$C7#$CC#$C9#$C2#$DB#$C5' '#$DA#$C1' '#$CD#$C5#$D6#$D5' 4', 2);
      { Name - ShortString: в╕дхиля╓мо довший шлях до першого запису в нього. }
      if (NameLen <= 0) or (NameLen > 255) then
        Stop('kistochka: '#$A6#$CD''''#$D1' '#$D7#$CB#$CC#$C0#$DE#$C5#$CE#$CE#$D1' '#$C4#$CF#$D7#$DB#$C5' '#$DA#$C1' 255 '#$C2#$C1#$CA#$D4#$A6#$D7'', 2);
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
        Write('kistochka: '#$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' '#$D7#$CB#$CC#$C0#$DE#$C5#$CE#$CE#$D1' ');
        WriteLn(Name);
        Halt(2);
      end;
      Inner := ReadSource(Found, InnerLen);
      Expanded := ExpandIncludes(Inner, InnerLen, DirOf(Found), Depth + 1,
        ExpandedLen);
      FreeMem(Inner);
      AppendIncludeBytes(OutBuf, OutLen, Expanded, ExpandedLen);
      FreeMem(Expanded);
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
  FreeMem(Raw);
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
    Write('Kistochka: '#$D7#$A6#$C4#$CD#$CF#$D7#$C1', '#$CB#$CF#$C4' '#$D0#$CF#$CD#$C9#$CC#$CB#$C9' ');
    Write(Ord(Error.Code));
    Write(', '#$D2#$D1#$C4#$CF#$CB' ');
    Write(Error.Line);
    Write(', '#$D3#$D4#$CF#$D7#$D0#$C5#$C3#$D8' ');
    Write(Error.Column);
    Write(', '#$C2#$C1#$CA#$D4' ');
    Write(Error.Offset);
    if ModuleCount + VisitingCount > 0 then
    begin
      Write(', '#$C6#$C1#$CA#$CC' ');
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
    Stop('kistochka: '#$DA#$C1#$CE#$C1#$C4#$D4#$CF' '#$C7#$CC#$C9#$C2#$CF#$CB#$C9#$CA' '#$CC#$C1#$CE#$C3#$C0#$C7' uses', 1);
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
      Stop('kistochka: '#$DA#$C1#$C4#$CF#$D7#$C7#$C5' '#$A6#$CD''''#$D1' '#$CD#$CF#$C4#$D5#$CC#$D1' '#$D5' uses', 1);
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
      Write('kistochka: '#$CD#$CF#$C4#$D5#$CC#$D8' '#$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF': ');
      WriteLn(Name);
      Halt(1);
    end;
    for K := 0 to VisitingCount - 1 do
      if Visiting[K] = UnitPath then
        Stop('kistochka: '#$C3#$C9#$CB#$CC' '#$CD#$A6#$D6' '#$CD#$CF#$C4#$D5#$CC#$D1#$CD#$C9'', 1);
    if ModuleCount >= KISTOCHKA_MAX_MODULES - 1 then
      Stop('kistochka: '#$DA#$C1#$C2#$C1#$C7#$C1#$D4#$CF' '#$CD#$CF#$C4#$D5#$CC#$A6#$D7'', 1);
    { Арену вже взято кожним роз╕браним модулем ╕ кожним, що зараз у стеку
      обходу, тож м╕сце в пул╕ раху╓мо як ModuleCount + VisitingCount. }
    if ModuleCount + VisitingCount >= ArenaCapacity then
      Stop('kistochka: '#$DA#$C1#$C2#$C1#$C7#$C1#$D4#$CF' '#$CD#$CF#$C4#$D5#$CC#$A6#$D7' '#$C4#$CC#$D1' '#$D0#$D5#$CC#$D5' '#$C1#$D2#$C5#$CE'', 2);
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
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': kistochka [--diag] [--ast | -o '#$F7#$E9#$E8#$B6#$E4' [-Tlinux|-Tuefi] [-Fu '#$F4#$E5#$EB#$E1']...] '#$E6#$E1#$EA#$EC'.pas');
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
    Write('Kistochka: '#$CB#$CF#$C4#$D5' '#$CE#$C5' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF', '#$D0#$D2#$C9#$DE#$C9#$CE#$C1' ');
    Write(Ord(CodeError));
    Write(', '#$C2#$C1#$CA#$D4' ');
    Write(CodeOffset);
    if (CodeModule >= 0) and (CodeModule < ModuleCount) then
    begin
      Write(', '#$CD#$CF#$C4#$D5#$CC#$D8' ');
      Write(ModuleNames[CodeModule]);
    end;
    WriteLn;
    Halt(1);
  end;
  Assign(OutputFile, OutputName);
  {$I-}
  Rewrite(OutputFile, 1);
  IoCode := IOResult;
  if IoCode = 0 then
  begin
    BlockWrite(OutputFile, Image[0], ImageLength, Written);
    IoCode := IOResult;
    Close(OutputFile);
    if IoCode = 0 then
      IoCode := IOResult;
  end;
  {$I+}
  if (IoCode <> 0) or (Written <> ImageLength) then
  begin
    Write('kistochka: '#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$DA#$C1#$D0#$C9#$D3#$C1#$D4#$C9' '#$C6#$C1#$CA#$CC', '#$CB#$CF#$C4' I/O = ');
    WriteLn(IoCode);
    Halt(2);
  end;
  {$IFDEF UNIX}
  ChmodSyscall(PChar(@OutputName[1]), &755);
  {$ENDIF}
  Halt(0);
end.
