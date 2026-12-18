{$codepage koi8-u}
{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Сп╕льн╕ пом╕чники самотест╕в: м╕н╕мальний вал╕дний .xz ╕з LZMA2-чанками без стиснення.
  Mode п╕дм╕ня╓ одне поле контейнера так, що вс╕ CRC лишаються правильними: це перев╕ря╓ саму
  зв╕рку пол╕в, а не лише CRC. Потр╕бн╕ bazar_xz (XzCrc32, XzCrc64) ╕ SysUtils. }

function Le(V: QWord; N: LongInt): string;
var
  I: LongInt;
begin
  SetLength(Result, N);
  for I := 1 to N do
  begin
    Result[I] := Char(V and $FF);
    V := V shr 8;
  end;
end;

function Varint(V: QWord): string;
begin
  Result := '';
  while V >= $80 do
  begin
    Result := Result + Char((V and $7F) or $80);
    V := V shr 7;
  end;
  Result := Result + Char(V);
end;

const
  XzModeOk = 0;
  XzModeIndexUnpadded = 1;   { запис ╕ндексу: хибний unpadded size }
  XzModeIndexUncomp = 2;     { запис ╕ндексу: хибний нестиснений розм╕р }
  XzModeBackward = 3;        { п╕двал: хибний backward size }
  XzModeFooterFlags = 4;     { п╕двал: прапорц╕ не зб╕гаються ╕з заголовком }
  XzModeHdrUncomp = 5;       { заголовок блоку заявля╓ хибний нестиснений розм╕р }
  XzModeHdrComp = 6;         { заголовок блоку заявля╓ хибний стиснений розм╕р }
  XzModeHdrSizesOk = 7;      { заголовок блоку заявля╓ правильн╕ розм╕ри }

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
  Result := #$FD'7zXZ'#0 + Flags + Le(C, 4);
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
  Result := Result + BH + Chunks + StringOfChar(#0, Pad);
  if Data <> '' then
    Result := Result + Le(XzCrc64(Data[1], Length(Data), 0), 8)
  else
    Result := Result + Le(0, 8);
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
  Result := Result + Index + Le(C, 4) + Footer + 'YZ';
end;

function MakeXz(const Data: string): string;
begin
  Result := MakeXzMode(Data, XzModeOk);
end;

{ Пот╕к ╕з дов╕льними прапорцями потоку, ф╕льтрами блоку (Core п╕сля байта прапорц╕в блоку) ╕
  сирими LZMA2-чанками. Ус╕ CRC контейнера правильн╕, тож в╕дмова мусить прийти в╕д само╖ зв╕рки
  в╕дпов╕дного поля. Дан╕ блоку не мають бути розпакованими до к╕нця: тести чекають помилку ран╕ше. }
function MakeXzRaw(const StreamFlags, Core, Chunks: string): string;
var
  BH, Index, Footer: string;
  Total, Pad, CheckLen: LongInt;
  C: LongWord;
  Kind: Byte;
begin
  C := XzCrc32(StreamFlags[1], 2, 0);
  Result := #$FD'7zXZ'#0 + StreamFlags + Le(C, 4);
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
  Result := Result + BH + Chunks + StringOfChar(#0, Pad) + StringOfChar(#0, CheckLen);
  Index := #0#1 + Varint(Length(BH) + Length(Chunks) + CheckLen) + Varint(0);
  while (Length(Index) and 3) <> 0 do
    Index := Index + #0;
  C := XzCrc32(Index[1], Length(Index), 0);
  Index := Index + Le(C, 4);
  Footer := Le(Length(Index) div 4 - 1, 4) + StreamFlags;
  C := XzCrc32(Footer[1], 6, 0);
  Result := Result + Index + Le(C, 4) + Footer + 'YZ';
end;
