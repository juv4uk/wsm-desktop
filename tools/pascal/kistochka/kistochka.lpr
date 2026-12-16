{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Виконувана оболонка Кісточки: читає файл у фіксований буфер,
  перевіряє граматику й будує AST. Генерації коду на цьому етапі немає. }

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
  InputFile: Text;
  SourceLength: LongInt;
  IoCode: LongInt;
  C: Char;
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
