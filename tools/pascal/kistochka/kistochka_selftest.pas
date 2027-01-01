{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Поведінковий корпус першої Кісточки: прийняті й відхилені програми. }

program kistochka_selftest;

{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}

uses
  kistochka_parser, kistochka_lexer, kistochka_ast;

const
  MaxFixtureBytes = 16384;
  SimpleProgram: PChar = 'program X; begin end.';

  GoodProgram: PChar =
    'program MemoryMap;' + #10 +
    '(* outer comment (* nested comment *) still outer *)' + #10 +
    'uses wsm.memmap;' + #10 +
    'const MaxRegions = 16; Mask = $FF; Marker = ''A'';' + #10 +
    'type PBytePtr = ^Byte;' + #10 +
    'TRegion = record First: QWord; Last: QWord; end;' + #10 +
    'TPackedColor = packed record Red: Byte; Green: Byte; Blue: Byte; end;' + #10 +
    'TState = (stFree, stUsed);' + #10 +
    'TBytes = array[0..7] of Byte;' + #10 +
    'var Count: LongInt; P: PBytePtr;' + #10 +
    'procedure Clear(var Value: LongInt);' + #10 +
    'begin Value := 0; end;' + #10 +
    'function Add(A, B: LongInt): LongInt;' + #10 +
    'begin Add := A + B; end;' + #10 +
    'begin' + #10 +
    '  Count := Add(1, 2); P := nil;' + #10 +
    '  if Count > 0 then Count := Count - 1 else Count := 0;' + #10 +
    '  while Count > 0 do Count := Count - 1;' + #10 +
    '  repeat Count := Count + 1; until Count = 2;' + #10 +
    '  for Count := 0 to 3 do Count := Count + 1;' + #10 +
    '  case Count of 0: Count := 1; 1, 2: Count := 0;' + #10 +
    '  else Count := 3; end;' + #10 +
    'end.';

  ProductionExpressionAstProgram: PChar =
    'program ExprAstIntegration;' + #10 +
    'type TPair = record Value: LongInt; end;' + #10 +
    'var A, B, C, D: LongInt;' + #10 +
    '    Arr: array[0..7] of LongInt;' + #10 +
    '    P: ^TPair;' + #10 +
    'function Id(X: LongInt): LongInt;' + #10 +
    'begin Id := X; end;' + #10 +
    'begin' + #10 +
    '  A := A + B * C - D;' + #10 +
    '  A := A - B - C;' + #10 +
    '  A := Id(Arr[B + 1]) + LongWord($FF);' + #10 +
    '  if A in [1, 3..5, 7] then A := P^.Value;' + #10 +
    'end.';

  UnarySignsProgram: PChar =
    'program unary_signs;' + #10 +
    'var A, B: LongInt;' + #10 +
    'begin' + #10 +
    '  A := -17 div -4 + +1;' + #10 +
    '  B := +A;' + #10 +
    '  if A <> 5 then Halt(1);' + #10 +
    '  if B <> 5 then Halt(2);' + #10 +
    'end.';

  EmptyStatementsProgram: PChar =
    'program empty_statements;' + #10 +
    'var Flag: Boolean; Count: LongInt;' + #10 +
    'begin' + #10 +
    '  Flag := False;' + #10 +
    '  if Flag then else Count := 1;' + #10 +
    '  if Flag then ;' + #10 +
    '  while Flag do ;' + #10 +
    '  if Count <> 1 then Halt(1);' + #10 +
    'end.';

  GoodUnit: PChar =
    'unit wsm.memmap;' + #10 +
    'interface' + #10 +
    'type TSummary = record Count: LongInt; Bytes: QWord; end;' + #10 +
    'function Decode(Regions: ^Byte; Count: QWord; var Summary: TSummary): Boolean;' + #10 +
    'implementation' + #10 +
    'function Decode(Regions: ^Byte; Count: QWord; var Summary: TSummary): Boolean;' + #10 +
    'begin Decode := True; end;' + #10 +
    'end.';

  PackedTypesProgram: PChar =
    'program PackedTypes;' + #10 +
    'type TRegisters = packed array[0..3] of LongWord;' + #10 +
    'TGate = packed record Selector: Word; Offset: QWord; end;' + #10 +
    'begin end.';

  BadPackedType: PChar =
    'program BadPacked;' + #10 +
    'type TNumber = packed LongInt;' + #10 +
    'begin end.';

  GoodIntelAsm: PChar =
    '{$asmmode intel}' + #10 +
    'program IntelAsm;' + #10 +
    'function CmosRead(Reg: Byte): Byte; assembler; nostackframe;' + #10 +
    'asm' + #10 +
    '  mov al, dil' + #10 +
    '  out 70h, al' + #10 +
    '  in al, 71h' + #10 +
    'end;' + #10 +
    'begin end.';

  GoodIntelAsmReverseModifiers: PChar =
    '{$asmmode intel}' + #10 +
    'program IntelAsmReverse;' + #10 +
    'procedure Raw; nostackframe; assembler;' + #10 +
    'asm' + #10 +
    '  ret' + #10 +
    'end;' + #10 +
    'begin end.';

  GoodRoutineModifiers: PChar =
    'program Modifiers;' + #10 +
    'procedure A(X: LongInt); cdecl;' + #10 + 'begin end;' + #10 +
    'function B(var R: LongWord): Boolean; stdcall; inline;' + #10 + 'begin end;' + #10 +
    'function C: LongInt; inline; cdecl;' + #10 + 'begin end;' + #10 +
    'begin end.';

  GoodStringLiterals: PChar =
    '{$asmmode intel}' + #10 +
    'program Strings;' + #10 +
    'const Tag = ''WSM-K6 ok'';' + #10 +
    'procedure Cpu; assembler;' + #10 +
    'asm' + #10 + '  cpuid' + #10 + 'end [''EAX'', ''EBX''];' + #10 +
    'begin Say(''it''''s fine''); Say(''''); Say(''x''); end.';

  BadUnterminatedString: PChar =
    'program Bad; begin Say(''abc); end.';

  GoodKernelShapes: PChar =
    'program Shapes;' + #10 +
    'type' + #10 +
    '  PByte = ^Byte;' + #10 +
    '  TMap = function(Phys: QWord; Len: LongWord): PByte;' + #10 +
    '  TTick = procedure;' + #10 +
    'var' + #10 +
    '  Mark: Pointer; export name ''_top'';' + #10 +
    'procedure NoLock(var CS);' + #10 + 'begin end;' + #10 +
    'procedure Hw(Info: Pointer); cdecl; public name ''hw_report'';' + #10 + 'begin end;' + #10 +
    'function Peek(Q: QWord): Byte;' + #10 +
    'begin Peek := PByte(Q)^; end;' + #10 +
    'begin end.';

  GoodMoreKernelShapes: PChar =
    '{$asmmode intel}' + #10 +
    'program More;' + #10 +
    'type PHw = ^THw; THw = record Pci: LongWord; end;' + #10 +
    'procedure Halt1; [public, alias: ''_halt1''];' + #10 + 'begin end;' + #10 +
    'procedure Fill(var A: array of LongInt; N: LongInt);' + #10 + 'begin end;' + #10 +
    'function Read(C: Pointer): LongWord;' + #10 +
    'begin Read := PHw(C)^.Pci; end;' + #10 +
    'procedure Z; assembler; nostackframe;' + #10 +
    'asm' + #10 + '  xor ecx, ecx' + #10 + '  ret' + #10 + 'end;' + #10 +
    'begin end.';

  BadRoutineModifier: PChar =
    'program BadModifier; procedure A; cdecl begin end; begin end.';

  BadIntelAsmKeywordWithoutMode: PChar =
    'program BadAsm; begin asm cli end; end.';

  BadIntelAsmModifierWithoutMode: PChar =
    'program BadAsm;' + #10 +
    'procedure NoMode;' + #10 +
    'assembler;' + #10 +
    'begin' + #10 + 'end;' + #10 + 'begin end.';

  BadNostackframeWithoutMode: PChar =
    'program BadNoStackframe;' + #10 +
    'procedure NoMode;' + #10 +
    'nostackframe;' + #10 +
    'begin' + #10 + 'end;' + #10 + 'begin end.';

  BadAsmModifierSeparator: PChar =
    '{$asmmode intel}' + #10 +
    'program BadModifierSeparator;' + #10 +
    'procedure Raw; assembler nostackframe;' + #10 +
    'asm' + #10 + '  ret' + #10 + 'end;' + #10 + 'begin end.';

  BadIntelAsmMode: PChar =
    '{$asmmode motorola} program BadAsmMode; begin end.';

  BadPointerMathOff: PChar =
    '{$pointermath off} program BadPointerMath; begin end.';

  BadIntelAsmOpcode: PChar =
    '{$asmmode intel} program BadAsmOpcode;' + #10 +
    'begin asm vaddps ymm0, ymm1, ymm2 end; end.';

  BadIntelAsmMemory: PChar =
    '{$asmmode intel} program BadAsmMemory;' + #10 +
    'begin asm mov qword ptr [rax], rbx end; end.';


  BadClass: PChar =
    'program Bad; type Thing = class end; begin end.';

  BadException: PChar =
    'program Bad; begin try begin end except end; end.';

  BadIntelAsmBracket: PChar =
    '{$asmmode intel} program BadAsmBracket;' + #10 +
    'begin asm mov rax, [rbx end; end.';

  GoodStringType: PChar =
    'program Good; var Text: string; A: AnsiString; U: UTF8String; begin end.';

  GoodKernelUnit: PChar =
    'unit GoodK; interface type TB = type Byte; const C: TB = 1;' + #10 +
    'procedure Ext; external name ''SYM'';' + #10 +
    'implementation' + #10 +
    'var X: LongInt;' + #10 +
    'initialization' + #10 + '  X := 1;' + #10 + 'end.';

  { external 'c' name 'time': ім'я бібліотеки рядком (буває з одного символа -
    тоді лексер дає токен символьного літерала). Розбирається, кодогенератор
    відмовляє: власний образ зовнішніх бібліотек не лінкує. }
  GoodExternalLib: PChar =
    'program Good;' + #10 +
    'function MyTime(T: Pointer): LongInt; cdecl; external ''c'' name ''time'';' + #10 +
    'begin end.';

  BadManagedString: PChar =
    'program Bad; var Text: WideString; begin end.';

  BadDynamicArray: PChar =
    'program Bad; type Bytes = array of Byte; begin end.';

  InitializedVariablesProgram: PChar =
    'program InitializedVariables;' + #10 +
    'var GlobalCount: LongInt = 0; GlobalEnabled: Boolean = False;' + #10 +
    'procedure Reset;' + #10 +
    'var LocalCount: LongInt = 1;' + #10 +
    'begin GlobalCount := LocalCount; end;' + #10 +
    'begin Reset; end.';

  BadVariableInitializer: PChar =
    'program Bad; var Count: LongInt = ; begin end.';

  GoodFpcMode: PChar =
    '{$mode fpc} program FpcMode; begin end.';
  LegacyObjFpcMode: PChar =
    '{$mode objfpc} program ObjFpcMode; begin end.';
  LegacyObjFpcModeAfterHeader: PChar =
    'program ObjFpcModeAfterHeader; {$mode objfpc} begin end.';
  GoodCodepage: PChar =
    '{$codepage UTF8} program Utf8; begin end.';

  BadCodepage: PChar =
    '{$codepage UTF16} program Bad; begin end.';

  BadDirective: PChar =
    '{$ifdef WSM} program Bad; begin end.';

  BadParenthesizedDirective: PChar =
    '(*$mode fpc*) program Bad; begin end.';

  GoodCharCode: PChar =
    'program Codes; begin Say(#10); Say(#$41); Say(#0); Say(''ab''#13#10''c''); end.';

  BadCharCode: PChar =
    'program Bad; begin Say(#300); end.';

  BadStringLiteral: PChar =
    'program Bad; begin Write(''hello''); end.';

  BadExpression: PChar =
    'program Bad;' + #10 +
    'begin' + #10 +
    '  Value := ;' + #10 +
    'end.';

  BadRealDivision: PChar =
    'program Bad; var A, B: LongInt; begin A := B / 2; end.';

  { Дійсні літерали розбираються: у виразі, в нетипізованій і типізованій
    сталій, у масиві сталої, з експонентою. Кодогенератор відмовляє
    ceUnsupported - Double у ньому немає. }
  GoodRealLiterals: PChar =
    'program GoodReals;' + #10 +
    'const C: Double = 1.6;' + #10 +
    '  E = 1E9;' + #10 +
    '  F: Double = 1.6e-3;' + #10 +
    '  Pt: array[0..1] of Double = (0, 1.5);' + #10 +
    'var X: Double;' + #10 +
    'begin X := X * 0.3; end.';

  { Двовимірна стала-масив: вкладені дужки ((...), (...)). Стіна
    ui/src/vy_galaxy.pas:73 (Bayer: array[0..7, 0..7] of Byte). }
  GoodNestedConstArray: PChar =
    'program GoodNestedArray;' + #10 +
    'const Bayer: array[0..1, 0..1] of Byte = ((0, 32), (48, 16));' + #10 +
    'begin end.';

  BadTrailingSetComma: PChar =
    'program BadTrailingSetComma;' + #10 +
    'var A: LongInt;' + #10 +
    'begin if A in [1,] then A := 1; end.';

  BadTrailingSetLiteralComma: PChar =
    'program BadTrailingSetLiteralComma;' + #10 +
    'var A: LongInt;' + #10 +
    'begin A := [1,]; end.';

  GoodEmptySetLiteral: PChar =
    'program GoodEmptySetLiteral;' + #10 +
    'var A: LongInt;' + #10 +
    'begin A := []; end.';

  GoodSingleSetLiteral: PChar =
    'program GoodSingleSetLiteral;' + #10 +
    'var A: LongInt;' + #10 +
    'begin A := [1]; end.';

  GoodMultiSetLiteral: PChar =
    'program GoodMultiSetLiteral;' + #10 +
    'var A: LongInt;' + #10 +
    'begin A := [1, 2]; end.';

  GoodRangeSetLiteral: PChar =
    'program GoodRangeSetLiteral;' + #10 +
    'var A: LongInt;' + #10 +
    'begin A := [1, 2..4]; end.';

  GoodEmptySetMembership: PChar =
    'program GoodEmptySetMembership;' + #10 +
    'var A: LongInt;' + #10 +
    'begin if A in [] then A := 1; end.';

  GoodSingleSetMembership: PChar =
    'program GoodSingleSetMembership;' + #10 +
    'var A: LongInt;' + #10 +
    'begin if A in [1] then A := 1; end.';

  GoodMultiSetMembership: PChar =
    'program GoodMultiSetMembership;' + #10 +
    'var A: LongInt;' + #10 +
    'begin if A in [1, 2] then A := 1; end.';

  GoodRangeSetMembership: PChar =
    'program GoodRangeSetMembership;' + #10 +
    'var A: LongInt;' + #10 +
    'begin if A in [1, 2..4] then A := 1; end.';

  BadStatementKind: PChar =
    'program BadStatement; begin 123; end.';

  MaxIntegerProgram: PChar =
    'program MaxInteger; const Value = 18446744073709551615; begin end.';

  OverflowInteger: PChar =
    'program Bad; const Value = 18446744073709551616; begin end.';

  EmptyHexInteger: PChar =
    'program Bad; const Value = $; begin end.';

  BadCharacter: PChar =
    'program Bad;' + #10 +
    'begin' + #10 +
    '  ?' + #10 +
    'end.';

type
  TFixtureBuffer = array[0..MaxFixtureBytes - 1] of Char;

var
  Fixture: TFixtureBuffer;
  FixtureLength: LongInt;
  Failures: LongInt;
  AstArena: TAstArena;
  AstRoot: TAstNodeId;

procedure LoadFixture(Text: PChar);
begin
  FixtureLength := 0;
  while (Text[FixtureLength] <> #0) and
    (FixtureLength < MaxFixtureBytes) do
  begin
    Fixture[FixtureLength] := Text[FixtureLength];
    FixtureLength := FixtureLength + 1;
  end;
end;

procedure AppendFixtureText(Text: PChar);
var
  I: LongInt;
begin
  I := 0;
  while Text[I] <> #0 do
  begin
    if FixtureLength >= MaxFixtureBytes then
    begin
      WriteLn('FAIL: nesting fixture exceeds the fixed source buffer');
      Inc(Failures);
      Exit;
    end;
    Fixture[FixtureLength] := Text[I];
    Inc(FixtureLength);
    Inc(I);
  end;
end;

procedure TestLexerTokenStream;
const
  ExpectedKinds: array[0..6] of TTokenKind =
    (tkProgram, tkIdentifier, tkSemicolon, tkBegin, tkEnd, tkDot, tkEof);
  ExpectedOffsets: array[0..6] of LongInt = (0, 8, 9, 11, 17, 20, 21);
  ExpectedColumns: array[0..6] of LongInt = (1, 9, 10, 12, 18, 21, 22);
var
  L: TLexer;
  Token, FirstBadToken: TToken;
  I, FirstBadIndex: LongInt;
begin
  LexerInit(L, SimpleProgram, 21);
  FirstBadIndex := -1;
  for I := 0 to 6 do
  begin
    Token := LexerNext(L);
    if (FirstBadIndex < 0) and
       ((Token.Kind <> ExpectedKinds[I]) or
        (Token.Offset <> ExpectedOffsets[I]) or
        (Token.Line <> 1) or (Token.Column <> ExpectedColumns[I])) then
    begin
      FirstBadIndex := I;
      FirstBadToken := Token;
    end;
  end;

  if FirstBadIndex < 0 then
    WriteLn('PASS: minimal program token stream and source positions')
  else
  begin
    Write('FAIL: lexer token ', FirstBadIndex,
      ' kind=', Ord(FirstBadToken.Kind),
      ' expected=', Ord(ExpectedKinds[FirstBadIndex]),
      ' offset=', FirstBadToken.Offset,
      ' expected-offset=', ExpectedOffsets[FirstBadIndex],
      ' column=', FirstBadToken.Column,
      ' expected-column=', ExpectedColumns[FirstBadIndex]);
    WriteLn;
    Inc(Failures);
  end;
end;

procedure TestAccepted(Name, Text: PChar);
var
  Error: TParseError;
begin
  LoadFixture(Text);
  if ParseSource(@Fixture[0], FixtureLength, Error) then
    WriteLn('PASS: ', Name)
  else
  begin
    Write('FAIL: ', Name, ' unexpectedly rejected at ',
      Error.Line, ':', Error.Column, ' code=', Ord(Error.Code),
      ' token=', Ord(Error.TokenKind), ' offset=', Error.Offset,
      ' lex=', Ord(Error.LexError));
    WriteLn;
    Failures := Failures + 1;
  end;
end;

procedure TestRejected(Name, Text: PChar; Expected: TParseErrorCode);
var
  Error: TParseError;
begin
  LoadFixture(Text);
  if not ParseSource(@Fixture[0], FixtureLength, Error) then
  begin
    if Error.Code = Expected then
      WriteLn('PASS: ', Name)
    else
    begin
      Write('FAIL: ', Name, ' wrong error=', Ord(Error.Code),
        ' expected=', Ord(Expected), ' token=', Ord(Error.TokenKind),
        ' offset=', Error.Offset, ' line=', Error.Line,
        ' column=', Error.Column, ' lex=', Ord(Error.LexError));
      WriteLn;
      Failures := Failures + 1;
    end;
  end
  else
  begin
    WriteLn('FAIL: ', Name, ' unexpectedly accepted');
    Failures := Failures + 1;
  end;
end;

procedure TestRejectedAt(Name, Text: PChar; Expected: TParseErrorCode;
  ExpectedOffset, ExpectedLine, ExpectedColumn: LongInt);
var
  Error: TParseError;
begin
  LoadFixture(Text);
  if ParseSource(@Fixture[0], FixtureLength, Error) then
  begin
    WriteLn('FAIL: ', Name, ' unexpectedly accepted');
    Inc(Failures);
    Exit;
  end;
  if (Error.Code = Expected) and
     (Error.Offset = ExpectedOffset) and
     (Error.Line = ExpectedLine) and
     (Error.Column = ExpectedColumn) then
    WriteLn('PASS: ', Name)
  else
  begin
    Write('FAIL: ', Name,
      ' code=', Ord(Error.Code), ' expected-code=', Ord(Expected),
      ' offset=', Error.Offset, ' expected-offset=', ExpectedOffset,
      ' line=', Error.Line, ' expected-line=', ExpectedLine,
      ' column=', Error.Column, ' expected-column=', ExpectedColumn);
    WriteLn;
    Inc(Failures);
  end;
end;

procedure TestLexRejected(Name, Text: PChar; Expected: TLexError);
var
  Error: TParseError;
begin
  LoadFixture(Text);
  if (not ParseSource(@Fixture[0], FixtureLength, Error)) and
     (Error.Code = peLexical) and (Error.LexError = Expected) then
    WriteLn('PASS: ', Name)
  else
  begin
    WriteLn('FAIL: ', Name, ' wrong parser/lexer error');
    Failures := Failures + 1;
  end;
end;

procedure TestInvalidSource;
var
  Error: TParseError;
begin
  if (not ParseSource(nil, 1, Error)) and
     (Error.Code = peLexical) and
     (Error.LexError = leInvalidSource) and
     (Error.Offset = 0) and (Error.Line = 1) and (Error.Column = 1) then
    WriteLn('PASS: nil source with positive length is rejected')
  else
  begin
    WriteLn('FAIL: nil source with positive length is rejected');
    Failures := Failures + 1;
  end;

  if (not ParseSource(@Fixture[0], -1, Error)) and
     (Error.Code = peLexical) and
     (Error.LexError = leInvalidSource) then
    WriteLn('PASS: negative source length is rejected')
  else
  begin
    WriteLn('FAIL: negative source length is rejected');
    Failures := Failures + 1;
  end;
end;

procedure AstCheck(Name: PChar; Ok: Boolean);
begin
  if Ok then
    WriteLn('PASS: ', Name)
  else
  begin
    WriteLn('FAIL: ', Name);
    Failures := Failures + 1;
  end;
end;

function AstFirstChild(NodeId: TAstNodeId): TAstNodeId;
begin
  AstFirstChild := KISTOCHKA_AST_NO_NODE;
  if (NodeId >= 0) and (NodeId < AstArena.Count) then
    AstFirstChild := AstArena.Nodes[NodeId].FirstChild;
end;

function AstNextSibling(NodeId: TAstNodeId): TAstNodeId;
begin
  AstNextSibling := KISTOCHKA_AST_NO_NODE;
  if (NodeId >= 0) and (NodeId < AstArena.Count) then
    AstNextSibling := AstArena.Nodes[NodeId].NextSibling;
end;

function AstKindIs(NodeId: TAstNodeId; Kind: TAstNodeKind): Boolean;
begin
  AstKindIs := (NodeId >= 0) and (NodeId < AstArena.Count) and
    (AstArena.Nodes[NodeId].Kind = Kind);
end;

function AstOperatorIs(NodeId: TAstNodeId; Kind: TTokenKind): Boolean;
begin
  AstOperatorIs := (NodeId >= 0) and (NodeId < AstArena.Count) and
    (AstArena.Nodes[NodeId].OperatorCode = Ord(Kind));
end;

function AstTextIs(NodeId: TAstNodeId; Expected: PChar): Boolean;
var
  I, ExpectedLength: LongInt;
begin
  AstTextIs := False;
  if (NodeId < 0) or (NodeId >= AstArena.Count) or (Expected = nil) then
    Exit;
  ExpectedLength := 0;
  while Expected[ExpectedLength] <> #0 do
    Inc(ExpectedLength);
  if (AstArena.Nodes[NodeId].StartOffset < 0) or
     (AstArena.Nodes[NodeId].EndOffset > FixtureLength) or
     (AstArena.Nodes[NodeId].EndOffset -
      AstArena.Nodes[NodeId].StartOffset <> ExpectedLength) then
    Exit;
  for I := 0 to ExpectedLength - 1 do
    if Fixture[AstArena.Nodes[NodeId].StartOffset + I] <> Expected[I] then
      Exit;
  AstTextIs := True;
end;

{ Grammar-only parsing leaves token nodes in the wrapper. The complete
  expression subtree is the direct child spanning the wrapper's full source
  range; find it by its source span instead of assuming it is the first child. }
function AstExpressionRoot(WrapperId: TAstNodeId): TAstNodeId;
var
  ChildId, BestEnd: TAstNodeId;
begin
  AstExpressionRoot := KISTOCHKA_AST_NO_NODE;
  if not AstKindIs(WrapperId, akExpression) then
    Exit;
  BestEnd := -1;
  ChildId := AstFirstChild(WrapperId);
  while ChildId <> KISTOCHKA_AST_NO_NODE do
  begin
    if (AstArena.Nodes[ChildId].StartOffset =
        AstArena.Nodes[WrapperId].StartOffset) and
       (AstArena.Nodes[ChildId].EndOffset <=
        AstArena.Nodes[WrapperId].EndOffset) then
    begin
      if AstArena.Nodes[ChildId].EndOffset > BestEnd then
      begin
        BestEnd := AstArena.Nodes[ChildId].EndOffset;
        AstExpressionRoot := ChildId;
      end
      else if AstArena.Nodes[ChildId].EndOffset = BestEnd then
      begin
        AstExpressionRoot := KISTOCHKA_AST_NO_NODE;
        Exit;
      end;
    end;
    ChildId := AstNextSibling(ChildId);
  end;
end;

function AstIntegerIs(NodeId: TAstNodeId; Value: QWord): Boolean;
begin
  AstIntegerIs := AstKindIs(NodeId, akIntegerLiteral) and
    (AstArena.Nodes[NodeId].Value = Value);
end;

function AstChildCount(NodeId: TAstNodeId): LongInt;
var
  ChildId: TAstNodeId;
begin
  AstChildCount := 0;
  if (NodeId < 0) or (NodeId >= AstArena.Count) then
    Exit;
  ChildId := AstFirstChild(NodeId);
  while ChildId <> KISTOCHKA_AST_NO_NODE do
  begin
    Inc(AstChildCount);
    ChildId := AstNextSibling(ChildId);
  end;
end;

procedure CheckValidSetExpression(Name, Text: PChar);
var
  Error: TParseError;
  RootId: TAstNodeId;
  Ok: Boolean;
begin
  LoadFixture(Text);
  Ok := ParseSource(@Fixture[0], FixtureLength, Error);
  if Ok then
    Write('PASS: ')
  else
  begin
    Write('FAIL: ');
    Inc(Failures);
  end;
  Write(Name);
  WriteLn(' accepted without AST');

  LoadFixture(Text);
  Ok := ParseSourceWithAst(@Fixture[0], FixtureLength,
    AstArena, RootId, Error);
  if Ok and (RootId <> KISTOCHKA_AST_NO_NODE) and AstValidate(AstArena) then
    Write('PASS: ')
  else
  begin
    Write('FAIL: ');
    Inc(Failures);
  end;
  Write(Name);
  WriteLn(' builds a valid AST');
end;

procedure TestSetMembershipTrailingComma;
var
  PlainError, AstError: TParseError;
  PlainOk, AstOk: Boolean;
begin
  LoadFixture(BadTrailingSetComma);
  PlainOk := ParseSource(@Fixture[0], FixtureLength, PlainError);
  AstCheck('set membership rejects trailing comma without AST',
    (not PlainOk) and (PlainError.Code = peUnexpectedToken));

  LoadFixture(BadTrailingSetComma);
  AstOk := ParseSourceWithAst(@Fixture[0], FixtureLength,
    AstArena, AstRoot, AstError);
  AstCheck('set membership rejects trailing comma with AST',
    (not AstOk) and (AstError.Code = peUnexpectedToken));
  AstCheck('set membership paths report identical diagnostics',
    (PlainError.Code = AstError.Code) and
    (PlainError.LexError = AstError.LexError) and
    (PlainError.TokenKind = AstError.TokenKind) and
    (PlainError.Offset = AstError.Offset) and
    (PlainError.Line = AstError.Line) and
    (PlainError.Column = AstError.Column));
  AstCheck('failed set membership parse exposes no partial AST',
    (AstRoot = KISTOCHKA_AST_NO_NODE) and
    (AstArena.Count = 0) and AstValidate(AstArena));

  CheckValidSetExpression('empty set membership', GoodEmptySetMembership);
  CheckValidSetExpression('single-element set membership', GoodSingleSetMembership);
  CheckValidSetExpression('multi-element set membership', GoodMultiSetMembership);
  CheckValidSetExpression('range set membership', GoodRangeSetMembership);
end;

procedure TestSetLiteralTrailingComma;
var
  PlainError, AstError: TParseError;
  PlainOk, AstOk: Boolean;
begin
  LoadFixture(BadTrailingSetLiteralComma);
  PlainOk := ParseSource(@Fixture[0], FixtureLength, PlainError);
  AstCheck('set literal rejects trailing comma without AST',
    (not PlainOk) and (PlainError.Code = peUnexpectedToken) and
    (PlainError.TokenKind = tkRBracket) and
    (PlainError.Offset = 66) and
    (PlainError.Line = 3) and (PlainError.Column = 15));

  LoadFixture(BadTrailingSetLiteralComma);
  AstOk := ParseSourceWithAst(@Fixture[0], FixtureLength,
    AstArena, AstRoot, AstError);
  AstCheck('set literal rejects trailing comma with AST',
    (not AstOk) and (AstError.Code = peUnexpectedToken) and
    (AstError.TokenKind = tkRBracket) and
    (AstError.Offset = 66) and (AstError.Line = 3) and
    (AstError.Column = 15));
  AstCheck('set literal paths report identical diagnostics',
    (PlainError.Code = AstError.Code) and
    (PlainError.LexError = AstError.LexError) and
    (PlainError.TokenKind = AstError.TokenKind) and
    (PlainError.Offset = AstError.Offset) and
    (PlainError.Line = AstError.Line) and
    (PlainError.Column = AstError.Column));
  AstCheck('failed set literal parse exposes no partial AST',
    (AstRoot = KISTOCHKA_AST_NO_NODE) and
    (AstArena.Count = 0) and AstValidate(AstArena));

  CheckValidSetExpression('empty set literal', GoodEmptySetLiteral);
  CheckValidSetExpression('single-element set literal', GoodSingleSetLiteral);
  CheckValidSetExpression('multi-element set literal', GoodMultiSetLiteral);
  CheckValidSetExpression('range set literal', GoodRangeSetLiteral);
end;

procedure TestNestingLimit;
var
  I: LongInt;
  Error: TParseError;
begin
  { Parentheses re-enter expression parsing; reject before stack exhaustion. }
  LoadFixture('program DeepExpression; begin Value := ');
  for I := 1 to 160 do
    AppendFixtureText('(');
  AppendFixtureText('1');
  for I := 1 to 160 do
    AppendFixtureText(')');
  AppendFixtureText('; end.');
  LoadFixture('program DeepExpression; begin Value := ');
  for I := 1 to 160 do
    AppendFixtureText('(');
  AppendFixtureText('1');
  for I := 1 to 160 do
    AppendFixtureText(')');
  AppendFixtureText('; end.');
  if (not ParseSourceWithAst(@Fixture[0], FixtureLength,
       AstArena, AstRoot, Error)) and
     (Error.Code = peNestingLimit) and
     (AstRoot = KISTOCHKA_AST_NO_NODE) and (AstArena.Count = 0) then
    WriteLn('PASS: AST expression nesting limit clears partial tree')
  else
  begin
    Write('FAIL: AST expression nesting limit, code=', Ord(Error.Code));
    WriteLn;
    Inc(Failures);
  end;

  if (not ParseSource(@Fixture[0], FixtureLength, Error)) and
     (Error.Code = peNestingLimit) then
    WriteLn('PASS: expression nesting limit')
  else
  begin
    Write('FAIL: expression nesting limit, code=', Ord(Error.Code));
    WriteLn;
    Inc(Failures);
  end;

  { Nested routine declarations share one parser depth budget. }
  LoadFixture('program DeepRoutine; ');
  for I := 1 to 160 do
    AppendFixtureText('procedure Nested; ');
  for I := 1 to 160 do
    AppendFixtureText('begin end; ');
  AppendFixtureText('begin end.');
  if (not ParseSource(@Fixture[0], FixtureLength, Error)) and
     (Error.Code = peNestingLimit) then
    WriteLn('PASS: nested routine declaration limit')
  else
  begin
    Write('FAIL: nested routine declaration limit, code=', Ord(Error.Code));
    WriteLn;
    Inc(Failures);
  end;

  { Nested compound statements share the same bound. }
  LoadFixture('program DeepBlocks; begin ');
  for I := 1 to 160 do
    AppendFixtureText('begin ');
  for I := 1 to 160 do
    AppendFixtureText('end; ');
  AppendFixtureText('end.');
  if (not ParseSource(@Fixture[0], FixtureLength, Error)) and
     (Error.Code = peNestingLimit) then
    WriteLn('PASS: nested compound statement limit')
  else
  begin
    Write('FAIL: nested compound statement limit, code=', Ord(Error.Code));
    WriteLn;
    Inc(Failures);
  end;

  { Pointer chains exercise recursive type parsing. }
  LoadFixture('program DeepType; type TDeep = ');
  for I := 1 to 160 do
    AppendFixtureText('^');
  AppendFixtureText('LongInt; begin end.');
  if (not ParseSource(@Fixture[0], FixtureLength, Error)) and
     (Error.Code = peNestingLimit) then
    WriteLn('PASS: recursive type nesting limit')
  else
  begin
    Write('FAIL: recursive type nesting limit, code=', Ord(Error.Code));
    WriteLn;
    Inc(Failures);
  end;
end;

procedure CheckExpressionDiagnosticParity(Name, Text: PChar);
var
  PlainError, AstError: TParseError;
  PlainOk, AstOk: Boolean;
begin
  LoadFixture(Text);
  PlainOk := ParseSource(@Fixture[0], FixtureLength, PlainError);
  LoadFixture(Text);
  AstOk := ParseSourceWithAst(@Fixture[0], FixtureLength,
    AstArena, AstRoot, AstError);
  AstCheck(Name,
    (not PlainOk) and (not AstOk) and
    (PlainError.Code = AstError.Code) and
    (PlainError.LexError = AstError.LexError) and
    (PlainError.TokenKind = AstError.TokenKind) and
    (PlainError.Offset = AstError.Offset) and
    (PlainError.Line = AstError.Line) and
    (PlainError.Column = AstError.Column) and
    (AstRoot = KISTOCHKA_AST_NO_NODE) and (AstArena.Count = 0));
end;

procedure TestExpressionDiagnosticParity;
begin
  CheckExpressionDiagnosticParity('missing expression preserves syntax-only diagnostic',
    BadExpression);
end;

procedure TestProductionExpressionAst;
var
  Error: TParseError;
  I, AssignmentCount, IfId: LongInt;
  Assignments: array[0..3] of TAstNodeId;
  AssignmentId, LeftId, WrapperId, RootId: TAstNodeId;
  PlusId, StarId, InnerMinusId, CallId, CalleeId, IndexId: TAstNodeId;
  IndexBaseId, IndexExprId, CastId, CastTypeId, CastArgId: TAstNodeId;
  FieldId, DerefId, FieldBaseId, ConditionId, InId, SetId: TAstNodeId;
  SetOneId, SetRangeId, SetSevenId, RangeLowId, RangeHighId: TAstNodeId;
begin
  LoadFixture(ProductionExpressionAstProgram);
  AstCheck('production expression fixture builds an AST',
    ParseSourceWithAst(@Fixture[0], FixtureLength, AstArena, AstRoot, Error));
  AstCheck('production expression AST validates ownership and spans',
    AstValidate(AstArena));

  AssignmentCount := 0;
  IfId := KISTOCHKA_AST_NO_NODE;
  for I := 0 to AstArena.Count - 1 do
  begin
    if AstArena.Nodes[I].Kind = akAssignment then
    begin
      LeftId := AstFirstChild(I);
      if AstTextIs(LeftId, 'A') and (AssignmentCount < 4) then
      begin
        Assignments[AssignmentCount] := I;
        Inc(AssignmentCount);
      end;
    end
    else if AstArena.Nodes[I].Kind = akIfStatement then
      IfId := I;
  end;
  AstCheck('production AST retains four assignments to A',
    AssignmentCount = 4);

  if AssignmentCount = 4 then
  begin
    { A + B * C - D: перевіряємо не наявність операторів, а точне вкладення. }
    AssignmentId := Assignments[0];
    LeftId := AstFirstChild(AssignmentId);
    WrapperId := AstNextSibling(LeftId);
    AstCheck('production AST: expression wrapper has one tree, no duplicate scan',
      AstChildCount(WrapperId) = 1);
    RootId := AstExpressionRoot(WrapperId);
    PlusId := AstFirstChild(RootId);
    StarId := AstNextSibling(AstFirstChild(PlusId));
    AstCheck('production AST: subtraction is the outer precedence root',
      AstKindIs(WrapperId, akExpression) and
      AstOperatorIs(RootId, tkMinus));
    AstCheck('production AST: addition is left child of subtraction',
      AstKindIs(PlusId, akBinaryExpression) and
      AstOperatorIs(PlusId, tkPlus));
    AstCheck('production AST: multiplication binds inside addition',
      AstKindIs(StarId, akBinaryExpression) and
      AstOperatorIs(StarId, tkStar));
    AstCheck('production AST: multiplication operands stay B then C',
      AstTextIs(AstFirstChild(StarId), 'B') and
      AstTextIs(AstNextSibling(AstFirstChild(StarId)), 'C'));
    AstCheck('production AST: final subtraction operand is D',
      AstTextIs(AstNextSibling(PlusId), 'D'));
    AstCheck('production AST: addition left operand is A',
      AstTextIs(AstFirstChild(PlusId), 'A'));

    { A - B - C: ліва асоціативність, не (A - (B - C)). }
    AssignmentId := Assignments[1];
    WrapperId := AstNextSibling(AstFirstChild(AssignmentId));
    RootId := AstExpressionRoot(WrapperId);
    InnerMinusId := AstFirstChild(RootId);
    AstCheck('production AST: chained subtraction groups from the left',
      AstOperatorIs(RootId, tkMinus) and
      AstKindIs(InnerMinusId, akBinaryExpression) and
      AstOperatorIs(InnerMinusId, tkMinus));
    AstCheck('production AST: left subtraction owns A and B',
      AstTextIs(AstFirstChild(InnerMinusId), 'A') and
      AstTextIs(AstNextSibling(AstFirstChild(InnerMinusId)), 'B'));
    AstCheck('production AST: rightmost subtraction operand is C',
      AstTextIs(AstNextSibling(InnerMinusId), 'C'));

    { Id(Arr[B + 1]) + LongWord($FF): виклики, індекс і cast у правильних місцях. }
    AssignmentId := Assignments[2];
    WrapperId := AstNextSibling(AstFirstChild(AssignmentId));
    RootId := AstExpressionRoot(WrapperId);
    CallId := AstFirstChild(RootId);
    CastId := AstNextSibling(CallId);
    CalleeId := AstFirstChild(CallId);
    IndexId := AstNextSibling(CalleeId);
    IndexBaseId := AstFirstChild(IndexId);
    IndexExprId := AstNextSibling(IndexBaseId);
    AstCheck('production AST: call and cast are the two addition operands',
      AstOperatorIs(RootId, tkPlus) and
      AstKindIs(CallId, akCallExpression) and
      AstKindIs(CastId, akCallExpression));
    AstCheck('production AST: call owns callee Id and index argument',
      AstTextIs(CalleeId, 'Id') and AstKindIs(IndexId, akIndexExpression));
    AstCheck('production AST: index owns Arr and B + 1',
      AstTextIs(IndexBaseId, 'Arr') and
      AstOperatorIs(IndexExprId, tkPlus) and
      AstTextIs(AstFirstChild(IndexExprId), 'B') and
      AstIntegerIs(AstNextSibling(AstFirstChild(IndexExprId)), 1));
    CastTypeId := AstFirstChild(CastId);
    CastArgId := AstNextSibling(CastTypeId);
    AstCheck('production AST: LongWord cast keeps its type and $FF value',
      AstKindIs(CastTypeId, akNamedType) and
      AstOperatorIs(CastTypeId, tkLongWord) and
      AstIntegerIs(CastArgId, $FF));

    { A := P^.Value: поле є батьком розіменування, а не втраченим суфіксом. }
    AssignmentId := Assignments[3];
    WrapperId := AstNextSibling(AstFirstChild(AssignmentId));
    RootId := AstExpressionRoot(WrapperId);
    DerefId := AstFirstChild(RootId);
    FieldBaseId := AstFirstChild(DerefId);
    FieldId := AstNextSibling(DerefId);
    AstCheck('production AST: P^.Value is a field over dereference',
      AstKindIs(RootId, akFieldExpression) and
      AstKindIs(DerefId, akDereferenceExpression) and
      AstTextIs(FieldBaseId, 'P') and AstTextIs(FieldId, 'Value'));
  end;

  { if A in [1, 3..5, 7]: перевіряємо, що множина живе саме в умові if. }
  ConditionId := AstFirstChild(IfId);
  AstCheck('production AST: membership wrapper has one tree only',
    AstChildCount(ConditionId) = 1);
  InId := AstExpressionRoot(ConditionId);
  SetId := AstNextSibling(AstFirstChild(InId));
  SetOneId := AstFirstChild(SetId);
  SetRangeId := AstNextSibling(SetOneId);
  SetSevenId := AstNextSibling(SetRangeId);
  RangeLowId := AstFirstChild(SetRangeId);
  RangeHighId := AstNextSibling(RangeLowId);
  AstCheck('production AST: if condition is membership',
    AstKindIs(ConditionId, akExpression) and
    AstOperatorIs(InId, tkIn));
  AstCheck('production AST: membership set retains its exact container',
    AstKindIs(SetId, akExpression) and AstOperatorIs(SetId, tkLBracket));
  AstCheck('production AST: set elements remain ordered 1, 3..5, 7',
    AstIntegerIs(SetOneId, 1) and
    AstOperatorIs(SetRangeId, tkRange) and
    AstIntegerIs(SetSevenId, 7));
  AstCheck('production AST: set range retains both bounds 3 and 5',
    AstIntegerIs(RangeLowId, 3) and AstIntegerIs(RangeHighId, 5));
  AstCheck('production expression integration tree remains valid',
    AstValidate(AstArena));
end;

procedure TestProgramAst;
var
  Error: TParseError;
  I, ChildId, ExpressionChildId: LongInt;
  HasConstSection, HasTypeSection, HasVarSection: Boolean;
  HasConstDeclaration, HasTypeDeclaration, HasVariableDeclaration: Boolean;
  HasPackedRecord: Boolean;
  HasParameter, HasIdentifierLeaf, HasNamedType: Boolean;
  HasConstShape, HasTypeShape, HasVariableShape, HasParameterShape: Boolean;
  HasRoutine, HasCompound, HasAssignment, HasExpression: Boolean;
  HasBinaryExpression, HasIntegerLiteral, HasExpressionTree: Boolean;
  HasIf, HasWhile, HasFor, HasRepeat, HasCase: Boolean;
  FirstChildId, NextChildId: TAstNodeId;
begin
  LoadFixture(GoodProgram);
  AstCheck('program parser builds an AST',
    ParseSourceWithAst(@Fixture[0], FixtureLength, AstArena, AstRoot, Error));

  AstCheck('AST root is a program with valid source span',
    (AstRoot >= 0) and (AstRoot < AstArena.Count) and
    (AstArena.Nodes[AstRoot].Kind = akProgram) and
    (AstArena.Nodes[AstRoot].StartOffset = 0) and
    (AstArena.Nodes[AstRoot].EndOffset = FixtureLength));

  AstCheck('program AST passes ownership and span validation',
    AstValidate(AstArena));

  HasConstSection := False;
  HasTypeSection := False;
  HasVarSection := False;
  HasConstDeclaration := False;
  HasTypeDeclaration := False;
  HasVariableDeclaration := False;
  HasPackedRecord := False;
  HasParameter := False;
  HasIdentifierLeaf := False;
  HasNamedType := False;
  HasConstShape := False;
  HasTypeShape := False;
  HasVariableShape := False;
  HasParameterShape := False;
  HasRoutine := False;
  HasCompound := False;
  HasAssignment := False;
  HasExpression := False;
  HasBinaryExpression := False;
  HasIntegerLiteral := False;
  HasExpressionTree := False;
  HasIf := False;
  HasWhile := False;
  HasFor := False;
  HasRepeat := False;
  HasCase := False;

  for I := 0 to AstArena.Count - 1 do
  begin
    case AstArena.Nodes[I].Kind of
      akConstSection: HasConstSection := True;
      akTypeSection: HasTypeSection := True;
      akVarSection: HasVarSection := True;
      akConstDeclaration:
        begin
          HasConstDeclaration := True;
          FirstChildId := AstArena.Nodes[I].FirstChild;
          if (FirstChildId >= 0) and (FirstChildId < AstArena.Count) and
             (AstArena.Nodes[FirstChildId].Kind = akIdentifier) then
          begin
            NextChildId := AstArena.Nodes[FirstChildId].NextSibling;
            if (NextChildId >= 0) and (NextChildId < AstArena.Count) and
               (AstArena.Nodes[NextChildId].Kind = akExpression) then
              HasConstShape := True;
          end;
        end;
      akTypeDeclaration:
        begin
          HasTypeDeclaration := True;
          FirstChildId := AstArena.Nodes[I].FirstChild;
          if (FirstChildId >= 0) and (FirstChildId < AstArena.Count) and
             (AstArena.Nodes[FirstChildId].Kind = akIdentifier) then
          begin
            NextChildId := AstArena.Nodes[FirstChildId].NextSibling;
            if (NextChildId >= 0) and (NextChildId < AstArena.Count) and
               ((AstArena.Nodes[NextChildId].Kind = akNamedType) or
                (AstArena.Nodes[NextChildId].Kind = akPointerType) or
                (AstArena.Nodes[NextChildId].Kind = akArrayType) or
                (AstArena.Nodes[NextChildId].Kind = akRecordType) or
                (AstArena.Nodes[NextChildId].Kind = akEnumerationType)) then
              HasTypeShape := True;
          end;
        end;
      akVariableDeclaration:
        begin
          HasVariableDeclaration := True;
          FirstChildId := AstArena.Nodes[I].FirstChild;
          while (FirstChildId >= 0) and (FirstChildId < AstArena.Count) and
                (AstArena.Nodes[FirstChildId].Kind = akIdentifier) do
            FirstChildId := AstArena.Nodes[FirstChildId].NextSibling;
          if (FirstChildId >= 0) and (FirstChildId < AstArena.Count) and
             ((AstArena.Nodes[FirstChildId].Kind = akNamedType) or
              (AstArena.Nodes[FirstChildId].Kind = akPointerType) or
              (AstArena.Nodes[FirstChildId].Kind = akArrayType) or
              (AstArena.Nodes[FirstChildId].Kind = akRecordType)) then
            HasVariableShape := True;
        end;
      akParameter:
        begin
          HasParameter := True;
          FirstChildId := AstArena.Nodes[I].FirstChild;
          while (FirstChildId >= 0) and (FirstChildId < AstArena.Count) and
                (AstArena.Nodes[FirstChildId].Kind = akIdentifier) do
            FirstChildId := AstArena.Nodes[FirstChildId].NextSibling;
          if (FirstChildId >= 0) and (FirstChildId < AstArena.Count) and
             (AstArena.Nodes[FirstChildId].Kind = akNamedType) then
            HasParameterShape := True;
        end;
      akRecordType:
        if AstArena.Nodes[I].OperatorCode = Ord(tkPacked) then
          HasPackedRecord := True;
      akIdentifier: HasIdentifierLeaf := True;
      akNamedType: HasNamedType := True;
      akRoutineDeclaration: HasRoutine := True;
      akCompoundStatement: HasCompound := True;
      akAssignment: HasAssignment := True;
      akExpression: HasExpression := True;
      akBinaryExpression: HasBinaryExpression := True;
      akIntegerLiteral: HasIntegerLiteral := True;
      akIfStatement: HasIf := True;
      akWhileStatement: HasWhile := True;
      akForStatement: HasFor := True;
      akRepeatStatement: HasRepeat := True;
      akCaseStatement: HasCase := True;
      else ;
    end;
  end;

  AstCheck('AST includes const, type and var sections',
    HasConstSection and HasTypeSection and HasVarSection);
  AstCheck('AST retains all declaration node kinds and identifiers',
    HasConstDeclaration and HasTypeDeclaration and HasVariableDeclaration and
    HasParameter and HasIdentifierLeaf and HasNamedType);
  AstCheck('declarations own their name, value and type subtrees',
    HasConstShape and HasTypeShape and HasVariableShape and HasParameterShape);
  AstCheck('packed record marker is preserved in AST', HasPackedRecord);
  AstCheck('AST includes routine declarations and compound blocks',
    HasRoutine and HasCompound);
  AstCheck('AST includes assignments and expression spans',
    HasAssignment and HasExpression);
  AstCheck('AST expression nodes contain binary operators and literals',
    HasBinaryExpression and HasIntegerLiteral);

  for I := 0 to AstArena.Count - 1 do
  begin
    if AstArena.Nodes[I].Kind = akExpression then
    begin
      ExpressionChildId := AstArena.Nodes[I].FirstChild;
      if (ExpressionChildId <> KISTOCHKA_AST_NO_NODE) and
         ((AstArena.Nodes[ExpressionChildId].Kind = akBinaryExpression) or
          (AstArena.Nodes[ExpressionChildId].Kind = akIntegerLiteral) or
          (AstArena.Nodes[ExpressionChildId].Kind = akCallExpression)) then
        HasExpressionTree := True;
    end;
  end;
  AstCheck('expression wrapper owns its detailed AST subtree',
    HasExpressionTree);
  AstCheck('AST includes if/while/for/repeat/case statements',
    HasIf and HasWhile and HasFor and HasRepeat and HasCase);

  HasCompound := False;
  ChildId := AstArena.Nodes[AstRoot].FirstChild;
  while ChildId <> KISTOCHKA_AST_NO_NODE do
  begin
    if AstArena.Nodes[ChildId].Kind = akCompoundStatement then
      HasCompound := True;
    ChildId := AstArena.Nodes[ChildId].NextSibling;
  end;
  AstCheck('program root owns its main compound block', HasCompound);

  LoadFixture(GoodUnit);
  AstCheck('unit parser builds a unit AST',
    ParseSourceWithAst(@Fixture[0], FixtureLength, AstArena, AstRoot, Error));
  AstCheck('unit AST root kind is correct',
    (AstRoot >= 0) and (AstRoot < AstArena.Count) and
    (AstArena.Nodes[AstRoot].Kind = akUnit) and AstValidate(AstArena));

  LoadFixture(BadExpression);
  AstRoot := KISTOCHKA_AST_NO_NODE;
  AstCheck('invalid program does not produce a successful AST',
    not ParseSourceWithAst(@Fixture[0], FixtureLength, AstArena, AstRoot, Error)
    and (AstRoot = KISTOCHKA_AST_NO_NODE));
  AstCheck('failed parse discards the partial AST arena',
    (AstArena.Count = 0) and AstValidate(AstArena));
end;

procedure TestPackedTypeAst;
var
  Error: TParseError;
  I, StartAt: LongInt;
  HasPackedArray, HasPackedRecord: Boolean;
  HasPackedArraySpan, HasPackedRecordSpan: Boolean;
begin
  LoadFixture(PackedTypesProgram);
  AstCheck('packed type program builds an AST',
    ParseSourceWithAst(@Fixture[0], FixtureLength, AstArena, AstRoot, Error));
  HasPackedArray := False;
  HasPackedRecord := False;
  HasPackedArraySpan := False;
  HasPackedRecordSpan := False;
  for I := 0 to AstArena.Count - 1 do
    if AstArena.Nodes[I].OperatorCode = Ord(tkPacked) then
    begin
      StartAt := AstArena.Nodes[I].StartOffset;
      case AstArena.Nodes[I].Kind of
        akArrayType:
          begin
            HasPackedArray := True;
            HasPackedArraySpan := (StartAt >= 0) and
              (StartAt + 5 < FixtureLength) and
              (Fixture[StartAt] = 'p') and (Fixture[StartAt + 1] = 'a') and
              (Fixture[StartAt + 2] = 'c') and (Fixture[StartAt + 3] = 'k') and
              (Fixture[StartAt + 4] = 'e') and (Fixture[StartAt + 5] = 'd');
          end;
        akRecordType:
          begin
            HasPackedRecord := True;
            HasPackedRecordSpan := (StartAt >= 0) and
              (StartAt + 5 < FixtureLength) and
              (Fixture[StartAt] = 'p') and (Fixture[StartAt + 1] = 'a') and
              (Fixture[StartAt + 2] = 'c') and (Fixture[StartAt + 3] = 'k') and
              (Fixture[StartAt + 4] = 'e') and (Fixture[StartAt + 5] = 'd');
          end;
        else ;
      end;
    end;
  AstCheck('AST preserves the packed array modifier', HasPackedArray);
  AstCheck('AST preserves the packed record modifier', HasPackedRecord);
  AstCheck('packed type spans begin at their modifier token',
    HasPackedArraySpan and HasPackedRecordSpan);
  AstCheck('packed type AST passes structural validation', AstValidate(AstArena));
end;

procedure TestAssemblerAst;
var
  Error: TParseError;
  I, StartAt, EndAt: LongInt;
  Found: Boolean;
begin
  LoadFixture(GoodIntelAsm);
  AstCheck('Intel asm fixture builds an AST',
    ParseSourceWithAst(@Fixture[0], FixtureLength, AstArena, AstRoot, Error));
  Found := False;
  StartAt := -1;
  EndAt := -1;
  for I := 0 to AstArena.Count - 1 do
    if AstArena.Nodes[I].Kind = akAssemblerStatement then
    begin
      Found := True;
      StartAt := AstArena.Nodes[I].StartOffset;
      EndAt := AstArena.Nodes[I].EndOffset;
    end;
  AstCheck('AST retains an assembler statement node', Found);
  AstCheck('assembler node span starts at asm',
    Found and (StartAt >= 0) and (StartAt + 2 < FixtureLength) and
    (Fixture[StartAt] = 'a') and (Fixture[StartAt + 1] = 's') and
    (Fixture[StartAt + 2] = 'm'));
  AstCheck('assembler node span includes the end token',
    Found and (EndAt > StartAt + 3));
  AstCheck('assembler AST passes structural validation', AstValidate(AstArena));
end;

procedure TestVariableInitializerAst;
var
  Error: TParseError;
  I, ChildId, InitializerCount: TAstNodeId;
begin
  LoadFixture(InitializedVariablesProgram);
  AstCheck('global and local variable initializers build an AST',
    ParseSourceWithAst(@Fixture[0], FixtureLength, AstArena, AstRoot, Error));

  InitializerCount := 0;
  for I := 0 to AstArena.Count - 1 do
    if AstArena.Nodes[I].Kind = akVariableDeclaration then
    begin
      ChildId := AstArena.Nodes[I].FirstChild;
      while (ChildId >= 0) and (ChildId < AstArena.Count) and
            (AstArena.Nodes[ChildId].Kind = akIdentifier) do
        ChildId := AstArena.Nodes[ChildId].NextSibling;
      if (ChildId >= 0) and (ChildId < AstArena.Count) then
      begin
        { The type node is followed by the initializer expression. }
        ChildId := AstArena.Nodes[ChildId].NextSibling;
        if (ChildId >= 0) and (ChildId < AstArena.Count) and
           (AstArena.Nodes[ChildId].Kind = akExpression) then
          Inc(InitializerCount);
      end;
    end;

  AstCheck('all three global and local initializer expressions are retained',
    InitializerCount = 3);
  AstCheck('initialized variable AST passes structural validation',
    AstValidate(AstArena));
end;

procedure TestUnaryAndEmptyStatementAst;
var
  Error: TParseError;
  I, UnaryCount, EmptyCount: LongInt;
begin
  LoadFixture(UnarySignsProgram);
  AstCheck('unary-sign source builds an AST',
    ParseSourceWithAst(@Fixture[0], FixtureLength, AstArena, AstRoot, Error));
  UnaryCount := 0;
  for I := 0 to AstArena.Count - 1 do
    if AstArena.Nodes[I].Kind = akUnaryExpression then
      Inc(UnaryCount);
  AstCheck('AST retains unary plus and minus nodes after binary operators',
    UnaryCount >= 4);

  LoadFixture(EmptyStatementsProgram);
  AstCheck('empty-statement source builds an AST',
    ParseSourceWithAst(@Fixture[0], FixtureLength, AstArena, AstRoot, Error));
  EmptyCount := 0;
  for I := 0 to AstArena.Count - 1 do
    if AstArena.Nodes[I].Kind = akEmptyStatement then
      Inc(EmptyCount);
  AstCheck('AST retains empty then, if-body and loop-body statements',
    EmptyCount >= 3);
end;

procedure TestSourceModeMetadata;
var
  Error: TParseError;
  Ok: Boolean;
begin
  LoadFixture(SimpleProgram);
  Ok := ParseSourceWithAst(@Fixture[0], FixtureLength, AstArena, AstRoot, Error);
  AstCheck('AST mode defaults to FPC without a mode directive',
    Ok and AstArena.FpcMode);

  LoadFixture(GoodFpcMode);
  Ok := ParseSourceWithAst(@Fixture[0], FixtureLength, AstArena, AstRoot, Error);
  AstCheck('AST records an explicit FPC mode directive',
    Ok and AstArena.FpcMode);

  LoadFixture(LegacyObjFpcMode);
  Ok := ParseSourceWithAst(@Fixture[0], FixtureLength, AstArena, AstRoot, Error);
  AstCheck('AST records an explicit ObjFPC compatibility directive',
    Ok and (not AstArena.FpcMode));

  LoadFixture(GoodFpcMode);
  Ok := ParseSourceWithAst(@Fixture[0], FixtureLength, AstArena, AstRoot, Error);
  LoadFixture(LegacyObjFpcMode);
  Ok := ParseSourceWithAst(@Fixture[0], FixtureLength, AstArena, AstRoot, Error);
  AstCheck('reused AST arena switches from FPC to ObjFPC',
    Ok and (not AstArena.FpcMode));

  LoadFixture(LegacyObjFpcModeAfterHeader);
  Ok := ParseSourceWithAst(@Fixture[0], FixtureLength, AstArena, AstRoot, Error);
  AstCheck('AST records ObjFPC mode after the program header',
    Ok and (not AstArena.FpcMode));

  LoadFixture(GoodFpcMode);
  Ok := ParseSourceWithAst(@Fixture[0], FixtureLength, AstArena, AstRoot, Error);
  AstCheck('reused AST arena switches from ObjFPC back to FPC',
    Ok and AstArena.FpcMode);
end;

procedure TestLocation;
var
  Error: TParseError;
begin
  LoadFixture(BadCharacter);
  if (not ParseSource(@Fixture[0], FixtureLength, Error)) and
     (Error.Code = peLexical) and
     (Error.Offset = 21) and (Error.Line = 3) and (Error.Column = 3) then
    WriteLn('PASS: byte/line/column location')
  else
  begin
    WriteLn('FAIL: byte/line/column location');
    Failures := Failures + 1;
  end;
end;

begin
  Failures := 0;
  TestLexerTokenStream;
  TestAccepted('minimal program header and empty block', SimpleProgram);
  TestAccepted('program grammar, types, routines and statements', GoodProgram);
  TestAccepted('global and local initialized variables', InitializedVariablesProgram);
  TestAccepted('unit interface and implementation', GoodUnit);
  TestAccepted('unary signs after binary operators', UnarySignsProgram);
  TestAccepted('empty if and while statements', EmptyStatementsProgram);
  TestAccepted('packed record and packed static array types', PackedTypesProgram);
  TestAccepted('maximum unsigned 64-bit integer', MaxIntegerProgram);
  TestAccepted('FPC language mode directive is admitted', GoodFpcMode);
  TestAccepted('legacy ObjFPC marker is tolerated during compiler migration', LegacyObjFpcMode);
  TestAccepted('UTF-8 source codepage directive is admitted', GoodCodepage);
  TestAccepted('restricted Intel asm with register/immediate operands', GoodIntelAsm);
  TestAccepted('cdecl, stdcall and inline routine modifiers', GoodRoutineModifiers);
  TestAccepted('string literals and asm clobber lists', GoodStringLiterals);
  TestAccepted('procedural types, untyped var, public name, cast dereference', GoodKernelShapes);
  TestAccepted('alias brackets, open arrays, selectors after cast, xor', GoodMoreKernelShapes);

  TestLexRejected('unsigned 64-bit integer overflow is rejected',
    OverflowInteger, leIntegerOverflow);
  TestLexRejected('empty hexadecimal integer is rejected',
    EmptyHexInteger, leUnexpectedCharacter);

  TestRejected('class is forbidden', BadClass, peForbiddenConstruct);
  TestRejected('exceptions are forbidden', BadException, peForbiddenConstruct);
  TestRejected('widestring is forbidden', BadManagedString, peForbiddenConstruct);
  TestAccepted('string, AnsiString and UTF8String types parse', GoodStringType);
  TestAccepted('open array parameter type is parsed (codegen refuses it)', BadDynamicArray);
  TestRejected('empty variable initializer is rejected',
    BadVariableInitializer, peUnexpectedToken);
  TestRejected('packed modifier requires an array or record type',
    BadPackedType, peExpectedType);
  TestRejected('asm keyword requires explicit Intel mode',
    BadIntelAsmKeywordWithoutMode, peForbiddenConstruct);
  TestRejectedAt('assembler modifier requires explicit Intel mode',
    BadIntelAsmModifierWithoutMode, peForbiddenConstruct, 34, 3, 1);
  TestRejectedAt('nostackframe requires explicit Intel mode',
    BadNostackframeWithoutMode, peForbiddenConstruct, 43, 3, 1);
  TestRejectedAt('assembler modifier requires its own semicolon',
    BadAsmModifierSeparator, peUnexpectedToken, 72, 3, 26);
  TestAccepted('Intel asm accepts reversed modifier order',
    GoodIntelAsmReverseModifiers);
  TestRejected('unsupported Intel opcode is rejected', BadIntelAsmOpcode,
    peUnexpectedToken);
  TestAccepted('memory operands are parsed (codegen refuses them)', BadIntelAsmMemory);
  TestRejected('unterminated memory operand is rejected', BadIntelAsmBracket,
    peUnexpectedToken);
  TestAccepted('kernel-style unit with initialization and typed const', GoodKernelUnit);
  TestAccepted('external ''c'' name ''time'' parses, codegen refuses it', GoodExternalLib);
  TestRejected('unsupported source codepage is rejected', BadCodepage, peLexical);
  TestRejected('unsupported assembler mode is rejected', BadIntelAsmMode, peLexical);
  TestRejected('pointer arithmetic switch-off is rejected', BadPointerMathOff, peLexical);
  TestRejected('routine modifier without semicolon is rejected', BadRoutineModifier, peUnexpectedToken);
  TestRejected('unterminated string is rejected', BadUnterminatedString, peLexical);
  TestRejected('brace compiler directive is rejected', BadDirective, peLexical);
  TestRejected('parenthesized compiler directive is rejected',
    BadParenthesizedDirective, peLexical);
  TestAccepted('multi-byte string literal is a string token', BadStringLiteral);
  TestAccepted('#N character code is a character literal', GoodCharCode);
  TestRejected('#N above 255 is rejected', BadCharCode, peLexical);
  TestRejected('malformed expression is rejected', BadExpression, peUnexpectedToken);
  { `/` розбирається як оператор терма; цілочисельний кодогенератор
    відмовляє його окремо (compat/codegen/refuse_real_division.pas.txt). }
  TestAccepted('real division parses, codegen refuses it', BadRealDivision);
  TestAccepted('real literals parse, codegen refuses them', GoodRealLiterals);
  TestAccepted('nested const array parses', GoodNestedConstArray);
  TestRejected('unsupported token in statement position is rejected',
    BadStatementKind, peExpectedStatement);
  TestSourceModeMetadata;
  TestLocation;
  TestInvalidSource;
  TestProgramAst;
  TestProductionExpressionAst;
  TestExpressionDiagnosticParity;
  TestPackedTypeAst;
  TestVariableInitializerAst;
  TestAssemblerAst;
  TestUnaryAndEmptyStatementAst;
  TestSetMembershipTrailingComma;
  TestSetLiteralTrailingComma;
  TestNestingLimit;

  if Failures <> 0 then
  begin
    Write('Kistochka self-test: ');
    Write(Failures);
    WriteLn(' failure(s)');
    Halt(1);
  end;

  WriteLn('Kistochka self-test: all checks passed');
end.
