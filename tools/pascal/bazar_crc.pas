{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  CRC32 і CRC64 (XZ) для розпаковки .xz: таблиці й поступові суми.
  Виділено з bazar_xz.pas за правилом 4 #3390 (один модуль - одна
  відповідальність): розпаковка контейнера лишилась у bazar_xz.pas.
  Тіла перенесено дослівно, поведінка та сама.
}
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
unit bazar_crc;

interface

{ Готує таблиці CRC32/CRC64; XzCrc32/XzCrc64 кличуть самі, але й
  викликач може прогріти їх заздалегідь. }
procedure InitTables;
{ Init це попереднє значення суми (для першого виклику 0). }
function XzCrc32(const Data; Size: SizeInt; Init: LongWord): LongWord;
function XzCrc64(const Data; Size: SizeInt; Init: QWord): QWord;

implementation

var
  Crc32Table: array[0..255] of LongWord;
  Crc64Table: array[0..255] of QWord;
  TablesReady: Boolean = False;

procedure InitTables;
var
  I, K: LongInt;
  C: LongWord;
  D: QWord;
begin
  if TablesReady then
    Exit;
  for I := 0 to 255 do
  begin
    C := LongWord(I);
    D := QWord(I);
    for K := 1 to 8 do
    begin
      if (C and 1) <> 0 then
        C := (C shr 1) xor LongWord($EDB88320)
      else
        C := C shr 1;
      if (D and 1) <> 0 then
        D := (D shr 1) xor QWord($C96C5795D7870F42)
      else
        D := D shr 1;
    end;
    Crc32Table[I] := C;
    Crc64Table[I] := D;
  end;
  TablesReady := True;
end;

{ Init це попереднє значення суми (для першого виклику 0). }
function XzCrc32(const Data; Size: SizeInt; Init: LongWord): LongWord;
var
  P: PByte;
  I: SizeInt;
  C: LongWord;
begin
  InitTables;
  C := not Init;
  P := @Data;
  for I := 0 to Size - 1 do
    C := Crc32Table[(C xor P[I]) and $FF] xor (C shr 8);
  XzCrc32 := not C;
end;

function XzCrc64(const Data; Size: SizeInt; Init: QWord): QWord;
var
  P: PByte;
  I: SizeInt;
  C: QWord;
begin
  InitTables;
  C := not Init;
  P := @Data;
  for I := 0 to Size - 1 do
    C := Crc64Table[(C xor P[I]) and $FF] xor (C shr 8);
  XzCrc64 := not C;
end;

end.
