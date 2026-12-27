{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Спільні помічники самотестів: мінімальний валідний .xz із LZMA2-чанками без стиснення.
  Mode підміняє одне поле контейнера так, що всі CRC лишаються правильними: це перевіряє саму
  звірку полів, а не лише CRC. Потрібні bazar_xz (XzCrc32, XzCrc64) і SysUtils. }

function Le(V: QWord; N: LongInt): string;
var
  I: LongInt;
  Buf: string;
begin
  { Кісточка не присвоює елемент імені функції: спершу місцева змінна. }
  SetLength(Buf, N);
  for I := 1 to N do
  begin
    Buf[I] := Char(V and $FF);
    V := V shr 8;
  end;
  Le := Buf;
end;

function Varint(V: QWord): string;
begin
  Varint := '';
  while V >= $80 do
  begin
    Varint := Varint + Char((V and $7F) or $80);
    V := V shr 7;
  end;
  Varint := Varint + Char(V);
end;

const
  XzModeOk = 0;
  XzModeIndexUnpadded = 1;   { запис індексу: хибний unpadded size }
  XzModeIndexUncomp = 2;     { запис індексу: хибний нестиснений розмір }
  XzModeBackward = 3;        { підвал: хибний backward size }
  XzModeFooterFlags = 4;     { підвал: прапорці не збігаються із заголовком }
  XzModeHdrUncomp = 5;       { заголовок блоку заявляє хибний нестиснений розмір }
  XzModeHdrComp = 6;         { заголовок блоку заявляє хибний стиснений розмір }
  XzModeHdrSizesOk = 7;      { заголовок блоку заявляє правильні розміри }

function MakeXzMode(const Data: string; Mode: LongInt): string;
var
  Flags, FooterFlags, Core, BH, Chunks, Index, Footer: string;
  Pos, N, Total: LongInt;
  First: Boolean;
  Unp, DeclComp, DeclUnc, IdxU: QWord;
  Pad: LongInt;
  C: LongWord;
begin
  Flags := #0#4;
  C := XzCrc32(Flags[1], 2, 0);
  MakeXzMode := #$FD'7zXZ'#0 + Flags + Le(C, 4);
  Chunks := '';
  Pos := 1;
  First := True;
  while Pos <= Length(Data) do
  begin
    N := Length(Data) - Pos + 1;
    if N > 65536 then
      N := 65536;
    if First then
      Chunks := Chunks + #1
    else
      Chunks := Chunks + #2;
    First := False;
    Chunks := Chunks + Char((N - 1) shr 8) + Char((N - 1) and $FF) + Copy(Data, Pos, N);
    Inc(Pos, N);
  end;
  Chunks := Chunks + #0;
  DeclComp := Length(Chunks);
  DeclUnc := Length(Data);
  if Mode = XzModeHdrUncomp then
    Inc(DeclUnc);
  if Mode = XzModeHdrComp then
    Inc(DeclComp);
  if Mode in [XzModeHdrUncomp, XzModeHdrComp, XzModeHdrSizesOk] then
    Core := #$C0 + Varint(DeclComp) + Varint(DeclUnc) + #$21#1#$10
  else
    Core := #0#$21#1#$10;
  Total := 1 + Length(Core) + 4;
  Pad := (4 - (Total and 3)) and 3;
  Inc(Total, Pad);
  BH := Char(Total div 4 - 1) + Core + StringOfChar(#0, Pad);
  C := XzCrc32(BH[1], Length(BH), 0);
  BH := BH + Le(C, 4);
  Pad := (4 - ((Length(BH) + Length(Chunks)) and 3)) and 3;
  Unp := Length(BH) + Length(Chunks) + 8;
  MakeXzMode := MakeXzMode + BH + Chunks + StringOfChar(#0, Pad);
  if Data <> '' then
    MakeXzMode := MakeXzMode + Le(XzCrc64(Data[1], Length(Data), 0), 8)
  else
    MakeXzMode := MakeXzMode + Le(0, 8);
  IdxU := Unp;
  if Mode = XzModeIndexUnpadded then
    Inc(IdxU);
  N := Length(Data);
  if Mode = XzModeIndexUncomp then
    Inc(N);
  Index := #0#1 + Varint(IdxU) + Varint(N);
  while (Length(Index) and 3) <> 0 do
    Index := Index + #0;
  C := XzCrc32(Index[1], Length(Index), 0);
  Index := Index + Le(C, 4);
  N := Length(Index) div 4 - 1;
  if Mode = XzModeBackward then
    Inc(N);
  FooterFlags := Flags;
  if Mode = XzModeFooterFlags then
    FooterFlags := #0#1;
  Footer := Le(N, 4) + FooterFlags;
  C := XzCrc32(Footer[1], 6, 0);
  MakeXzMode := MakeXzMode + Index + Le(C, 4) + Footer + 'YZ';
end;

function MakeXz(const Data: string): string;
begin
  MakeXz := MakeXzMode(Data, XzModeOk);
end;

{ Потік із довільними прапорцями потоку, фільтрами блоку (Core після байта прапорців блоку) і
  сирими LZMA2-чанками. Усі CRC контейнера правильні, тож відмова мусить прийти від самої звірки
  відповідного поля. Дані блоку не мають бути розпакованими до кінця: тести чекають помилку раніше. }
function MakeXzRaw(const StreamFlags, Core, Chunks: string): string;
var
  BH, Index, Footer: string;
  Total, Pad, CheckLen: LongInt;
  C: LongWord;
  Kind: Byte;
begin
  C := XzCrc32(StreamFlags[1], 2, 0);
  MakeXzRaw := #$FD'7zXZ'#0 + StreamFlags + Le(C, 4);
  Total := 1 + Length(Core) + 4;
  Pad := (4 - (Total and 3)) and 3;
  Inc(Total, Pad);
  BH := Char(Total div 4 - 1) + Core + StringOfChar(#0, Pad);
  C := XzCrc32(BH[1], Length(BH), 0);
  BH := BH + Le(C, 4);
  Pad := (4 - ((Length(BH) + Length(Chunks)) and 3)) and 3;
  Kind := Ord(StreamFlags[2]) and $0F;
  case Kind of
    1: CheckLen := 4;
    4: CheckLen := 8;
    10: CheckLen := 32;
  else
    CheckLen := 0;
  end;
  MakeXzRaw := MakeXzRaw + BH + Chunks + StringOfChar(#0, Pad) + StringOfChar(#0, CheckLen);
  Index := #0#1 + Varint(Length(BH) + Length(Chunks) + CheckLen) + Varint(0);
  while (Length(Index) and 3) <> 0 do
    Index := Index + #0;
  C := XzCrc32(Index[1], Length(Index), 0);
  Index := Index + Le(C, 4);
  Footer := Le(Length(Index) div 4 - 1, 4) + StreamFlags;
  C := XzCrc32(Footer[1], 6, 0);
  MakeXzRaw := MakeXzRaw + Index + Le(C, 4) + Footer + 'YZ';
end;
