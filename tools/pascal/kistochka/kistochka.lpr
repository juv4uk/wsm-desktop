{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ CLI Кісточки: читає файл у фіксований буфер, будує й перевіряє AST.
  Семантичний аналіз, IR та генерація коду — наступні етапи. }

program kistochka;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_parser, kistochka_ast;

const
  MaxSourceBytes = 1048576;

type
  { One extra byte detects input larger than the accepted limit. }
  TSourceBuffer = array[0..MaxSourceBytes] of Char;

var
  Source: TSourceBuffer;
  InputFile: File;
  SourceLength: LongInt;
  IoCode: LongInt;
  ReadCount: LongInt;
  Error: TParseError;
  Arena: TAstArena;
  RootId: TAstNodeId;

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
  BlockRead(InputFile, Source[0], MaxSourceBytes + 1, ReadCount);
  IoCode := IOResult;
  {$I+}
  {$I-}
  Close(InputFile);
  if IoCode = 0 then IoCode := IOResult;
  {$I+}
  if IoCode <> 0 then
  begin
    Write('kistochka: помилка читання, код I/O = ');
    WriteLn(IoCode);
    Halt(2);
  end;

  if ReadCount > MaxSourceBytes then
  begin
    WriteLn('kistochka: файл більший за межу 1 MiB');
    Halt(2);
  end;
  SourceLength := ReadCount;

  if ParseSourceWithAst(@Source[0], SourceLength, Arena, RootId, Error) then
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
