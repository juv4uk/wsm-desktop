{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виконувана оболонка Кісточки: читає файл у фіксований буфер,
  перевіряє граматику й будує AST. Генерації коду на цьому етапі немає. }

program kistochka;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_parser, kistochka_ast, kistochka_symbols,
  kistochka_resolver;

const
  MaxSourceBytes = 1048576;

type
  TSourceBuffer = array[0..MaxSourceBytes - 1] of Char;

var
  Source: TSourceBuffer;
  InputFile: Text;
  SourceLength: LongInt;
  IoCode: LongInt;
  C: Char;
  Error: TParseError;
  Arena: TAstArena;
  RootId: TAstNodeId;
  ShowAst: Boolean;
  ShowSymbols: Boolean;
  FileArgumentIndex: LongInt;
  I, J, K: LongInt;
  SymbolTable: TSymbolTable;
  RootScope: TSymbolScopeId;
  ResolveError: TResolveError;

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
    akArrayType: Write('akArrayType');
    akRecordType: Write('akRecordType');
    akEnumerationType: Write('akEnumerationType');
    akIdentifier: Write('akIdentifier');
    akIntegerLiteral: Write('akIntegerLiteral');
    akCharacterLiteral: Write('akCharacterLiteral');
    akBooleanLiteral: Write('akBooleanLiteral');
    akNilLiteral: Write('akNilLiteral');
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

procedure WriteSymbolKind(Kind: TSymbolKind);
begin
  case Kind of
    skConstant: Write('skConstant');
    skType: Write('skType');
    skVariable: Write('skVariable');
    skProcedure: Write('skProcedure');
    skFunction: Write('skFunction');
    skParameter: Write('skParameter');
    skField: Write('skField');
    skEnumerationValue: Write('skEnumerationValue');
  end;
end;

procedure WriteSymbolTable(const Value: TSymbolTable);
begin
  Write('Scopes: ');
  WriteLn(Value.ScopeCount);
  for I := 0 to Value.ScopeCount - 1 do
  begin
    Write('scope ');
    Write(I);
    Write(' parent=');
    Write(Value.Scopes[I].Parent);
    Write(' depth=');
    WriteLn(Value.Scopes[I].Depth);
  end;

  Write('Symbols: ');
  WriteLn(Value.SymbolCount);
  for I := 0 to Value.SymbolCount - 1 do
  begin
    Write('symbol ');
    Write(I);
    Write(' name=');
    for J := 0 to Value.Symbols[I].NameLength - 1 do
      Write(Value.Symbols[I].Name[J]);
    Write(' kind=');
    WriteSymbolKind(Value.Symbols[I].Kind);
    Write(' scope=');
    Write(Value.Symbols[I].ScopeId);
    Write(' byte=');
    Write(Value.Symbols[I].DeclarationOffset);
    if Value.Symbols[I].HasDefinition then
      WriteLn(' DEFINED')
    else
      WriteLn;
  end;
end;

begin
  ShowAst := False;
  ShowSymbols := False;
  FileArgumentIndex := 1;
  if (ParamCount = 2) and (ParamStr(1) = '--ast') then
  begin
    ShowAst := True;
    FileArgumentIndex := 2;
  end
  else if (ParamCount = 2) and (ParamStr(1) = '--symbols') then
  begin
    ShowSymbols := True;
    FileArgumentIndex := 2;
  end
  else if ParamCount <> 1 then
  begin
    WriteLn('Використання: kistochka [--ast|--symbols] ФАЙЛ.pas');
    Halt(2);
  end;

  Assign(InputFile, ParamStr(FileArgumentIndex));
  {$I-}
  Reset(InputFile);
  IoCode := IOResult;
  {$I+}
  if IoCode <> 0 then
  begin
    Write('kistochka: не вдалося відкрити файл, код I/O = ');
    WriteLn(IoCode);
    Halt(2);
  end;

  SourceLength := 0;
  while not EOF(InputFile) do
  begin
    if SourceLength >= MaxSourceBytes then
    begin
      Close(InputFile);
      WriteLn('kistochka: файл більший за межу 1 MiB');
      Halt(2);
    end;

    {$I-}
    Read(InputFile, C);
    IoCode := IOResult;
    {$I+}
    if IoCode <> 0 then
    begin
      Close(InputFile);
      Write('kistochka: помилка читання, код I/O = ');
      WriteLn(IoCode);
      Halt(2);
    end;

    Source[SourceLength] := C;
    SourceLength := SourceLength + 1;
  end;
  Close(InputFile);

  if ParseSourceWithAst(@Source[0], SourceLength, Arena, RootId, Error) then
  begin
    WriteLn('Kistochka: syntax accepted');
    if ShowAst then
      WriteAst(Arena);
    if ShowSymbols then
    begin
      if not BuildSymbolTableFromAst(Arena, @Source[0], SourceLength,
        SymbolTable, RootScope, ResolveError) then
      begin
        Write('Kistochka: відмова таблиці символів, код ');
        Write(Ord(ResolveError.SymbolError));
        if (ResolveError.NodeId >= 0) and
           (ResolveError.NodeId < Arena.Count) then
        begin
          Write(', байт ');
          Write(Arena.Nodes[ResolveError.NodeId].StartOffset);
        end;
        WriteLn;
        Halt(3);
      end;
      WriteLn('Kistochka: declarations collected');
      WriteSymbolTable(SymbolTable);
    end;
    Halt(0);
  end;

  Write('Kistochka: відмова, код помилки ');
  Write(Ord(Error.Code));
  Write(', рядок ');
  Write(Error.Line);
  Write(', стовпець ');
  Write(Error.Column);
  Write(', байт ');
  WriteLn(Error.Offset);
  Halt(1);
end.
