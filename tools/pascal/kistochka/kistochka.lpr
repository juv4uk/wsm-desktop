{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перша виконувана оболонка Кісточки: читає точні байти у фіксований
  буфер, перевіряє граматику й будує AST основної програми.
  Генерації коду поки немає. }

program kistochka;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_parser, kistochka_ast;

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

begin
  if ParamCount <> 1 then
  begin
    WriteLn('Використання: kistochka ФАЙЛ.pas');
    Halt(2);
  end;

  Assign(InputFile, ParamStr(1));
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

  if ParseSourceWithAst(@Source[0], SourceLength, Arena, Error) then
  begin
    WriteLn('Kistochka: syntax accepted');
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
