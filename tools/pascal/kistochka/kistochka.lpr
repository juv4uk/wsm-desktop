{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перша виконувана оболонка Кісточки: читає файл у фіксований буфер
  і перевіряє лише граматику. Генерації коду на цьому етапі немає. }

program kistochka;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_parser;

const
  MaxSourceBytes = 1048576;

type
  { One extra byte lets the reader prove that the file exceeds the limit. }
  TSourceBuffer = array[0..MaxSourceBytes] of Char;

var
  Source: TSourceBuffer;
  InputFile: File;
  SourceLength: LongInt;
  BytesRead: LongInt;
  IoCode: LongInt;
  Error: TParseError;

begin
  if ParamCount <> 1 then
  begin
    WriteLn('Використання: kistochka ФАЙЛ.pas');
    Halt(2);
  end;

  Assign(InputFile, ParamStr(1));
  { Untyped file + record size 1 preserves the exact input bytes.
    Text files may translate line endings and invalidate byte source spans. }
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

  SourceLength := 0;
  repeat
    BytesRead := 0;
    {$I-}
    BlockRead(InputFile, Source[SourceLength],
      MaxSourceBytes + 1 - SourceLength, BytesRead);
    IoCode := IOResult;
    {$I+}
    if IoCode <> 0 then
    begin
      Close(InputFile);
      Write('kistochka: помилка читання, код I/O = ');
      WriteLn(IoCode);
      Halt(2);
    end;

    if BytesRead > MaxSourceBytes - SourceLength then
    begin
      Close(InputFile);
      WriteLn('kistochka: файл більший за межу 1 MiB');
      Halt(2);
    end;

    SourceLength := SourceLength + BytesRead;
  until BytesRead = 0;
  Close(InputFile);

  if ParseSource(@Source[0], SourceLength, Error) then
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
