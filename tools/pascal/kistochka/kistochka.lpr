{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виконувана оболонка Кісточки: читає файл у фіксований буфер,
  перевіряє граматику й будує AST. Генерації коду на цьому етапі немає. }

program kistochka;

{$mode objfpc}{$H-}{$J-}

uses
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  kistochka_parser, kistochka_ast, kistochka_codegen;

const
  MaxSourceBytes = 1048576;

type
  TSourceBuffer = array[0..MaxSourceBytes - 1] of Char;

var
  Source: TSourceBuffer;
  InputFile: File;
  SourceLength: LongInt;
  FileBytes: Int64;
  BytesRead: LongInt;
  IoCode: LongInt;
  Error: TParseError;
  Arena: TAstArena;
  RootId: TAstNodeId;
  ShowAst: Boolean;
  OutputName: ShortString;
  Image: TImage;
  ImageLength, CodeOffset: LongInt;
  CodeError: TCodeError;
  OutputFile: File;
  Written: LongInt;
  FileArgumentIndex: LongInt;
  I: LongInt;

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
    akAssemblerStatement: Write('akAssemblerStatement');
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

begin
  ShowAst := False;
  OutputName := '';
  FileArgumentIndex := 1;
  if (ParamCount = 2) and (ParamStr(1) = '--ast') then
  begin
    ShowAst := True;
    FileArgumentIndex := 2;
  end
  else if (ParamCount = 3) and (ParamStr(1) = '-o') then
  begin
    OutputName := ParamStr(2);
    FileArgumentIndex := 3;
  end
  else if ParamCount <> 1 then
  begin
    WriteLn('Використання: kistochka [--ast | -o ВИХІД] ФАЙЛ.pas');
    Halt(2);
  end;

  Assign(InputFile, ParamStr(FileArgumentIndex));
  {$I-}
  Reset(InputFile, 1);
  IoCode := IOResult;
  {$I+}
  if IoCode <> 0 then
  begin
    Write('kistochka: не вдалося відкрити файл, код I/O = ');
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
    Write('kistochka: не вдалося визначити розмір файла, код I/O = ');
    WriteLn(IoCode);
    Halt(2);
  end;

  if (FileBytes < 0) or (FileBytes > MaxSourceBytes) then
  begin
    {$I-}
    Close(InputFile);
    {$I+}
    WriteLn('kistochka: файл більший за межу 1 MiB або має невідомий розмір');
    Halt(2);
  end;

  SourceLength := LongInt(FileBytes);
  BytesRead := 0;
  if SourceLength > 0 then
  begin
    {$I-}
    BlockRead(InputFile, Source[0], SourceLength, BytesRead);
    IoCode := IOResult;
    {$I+}
    if (IoCode <> 0) or (BytesRead <> SourceLength) then
    begin
      {$I-}
      Close(InputFile);
      {$I+}
      Write('kistochka: неповне читання файла, код I/O = ');
      Write(IoCode);
      Write(', прочитано байтів ');
      Write(BytesRead);
      Write(', очікувалося ');
      WriteLn(SourceLength);
      Halt(2);
    end;
  end;

  {$I-}
  Close(InputFile);
  IoCode := IOResult;
  {$I+}
  if IoCode <> 0 then
  begin
    Write('kistochka: помилка закриття файла, код I/O = ');
    WriteLn(IoCode);
    Halt(2);
  end;

  if ParseSourceWithAst(@Source[0], SourceLength, Arena, RootId, Error) then
  begin
    if OutputName <> '' then
    begin
      if not GenerateElf(@Source[0], SourceLength, Arena, RootId, Image,
        ImageLength, CodeError, CodeOffset) then
      begin
        Write('Kistochka: коду не створено, причина ');
        Write(Ord(CodeError));
        Write(', байт ');
        WriteLn(CodeOffset);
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
        Write('kistochka: не вдалося записати файл, код I/O = ');
        WriteLn(IoCode);
        Halt(2);
      end;
      {$IFDEF UNIX}
      FpChmod(OutputName, &755);
      {$ENDIF}
      Halt(0);
    end;

    WriteLn('Kistochka: syntax accepted');
    if ShowAst then
      WriteAst(Arena);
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
