{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Розпаковка контейнера .xz (LZMA2) на чистому Free Pascal, без зовнішніх бібліотек.

  Для кешу bazar (nar/<id>.nar.xz) і носія установки. Це читач, а не архіватор: ціле вхідне
  не довіряється, кожне поле контейнера перевіряється, помилка це відмова з причиною.

  Підтримано: заголовок потоку, блоки з єдиним фільтром LZMA2, перевірки none/CRC32/CRC64,
  кілька блоків (xz -T), індекс і підвал із звіркою розмірів, відсутність зайвих байтів після потоку.
  НЕ підтримано й відхиляється з назвою причини: інші фільтри (BCJ, delta), перевірка SHA-256,
  кілька потоків поспіль, словник понад XzDictMax.

  Захист від бомби: сумарний вивід не більший за MaxOutput (його задає викликач, у кеші це NarSize
  з narinfo), словник виділяється не більше за MaxOutput.

  Ця розпаковка нічого не довіряє: автентичність дають NarHash і підпис narinfo вище за стеком.
}
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
unit bazar_xz;

interface

uses
  Classes;

const
  XzDictMax = 256 * 1024 * 1024;

{ Input читається від поточної позиції до кінця потоку. Written: скільки байтів записано в Output
  (при помилці лишається те, що встиг записати: викликач відкидає результат). }
function XzDecode(Input, Output: TStream; MaxOutput: QWord; var Written: QWord;
  var ErrorText: string): Boolean;

{ Контрольні суми контейнера, винесені для самотесту. }
function XzCrc32(const Data; Size: SizeInt; Init: LongWord): LongWord;
function XzCrc64(const Data; Size: SizeInt; Init: QWord): QWord;

implementation

uses
  SysUtils;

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

const
  OutBufSize = 65536;
  InBufSize = 65536;
  ProbInit = 1024;
  NumStates = 12;
  PosStatesMax = 16;
  LenLowBits = 3;
  LenMidBits = 3;
  LenHighBits = 8;
  EndPosModelIndex = 14;
  NumFullDistances = 128;
  NumAlignBits = 4;
  MatchMinLen = 2;
  RcTop = LongWord(1) shl 24;

type
  TLenProbs = record
    Choice, Choice2: Word;
    Low, Mid: array[0..PosStatesMax - 1, 0..7] of Word;
    High: array[0..255] of Word;
  end;

  TXzDecoder = object
  private
    FFailed: Boolean;
    FFailMsg: string;
    FIn, FOut: TStream;
    FInBuf: array[0..InBufSize - 1] of Byte;
    FInPos, FInLen: LongInt;
    FInTotal: QWord;
    FCrcOn: Boolean;
    FCrc: LongWord;
    FOutBuf: array[0..OutBufSize - 1] of Byte;
    FOutLen: LongInt;
    FMaxOutput: QWord;
    FWritten: QWord;
    FCheckType: Byte;
    FBlockCrc32: LongWord;
    FBlockCrc64: QWord;
    FBlockOut: QWord;
    { словник }
    FDict: array of Byte;
    FDictSize: QWord;      { заявлений розмір словника }
    FDictAlloc: SizeInt;   { розмір виділеного кільця }
    FDictPos: SizeInt;
    FProcessed: QWord;     { байтів від останнього скидання словника }
    FNeedDictReset, FNeedProps: Boolean;
    { LZMA }
    FLc, FLp, FPb: LongInt;
    FState: LongInt;
    FRep0, FRep1, FRep2, FRep3: LongWord;
    FIsMatch: array[0..NumStates - 1, 0..PosStatesMax - 1] of Word;
    FIsRep, FIsRepG0, FIsRepG1, FIsRepG2: array[0..NumStates - 1] of Word;
    FIsRep0Long: array[0..NumStates - 1, 0..PosStatesMax - 1] of Word;
    FPosSlot: array[0..3, 0..63] of Word;
    FSpecPos: array[0..NumFullDistances - EndPosModelIndex] of Word;
    FAlign: array[0..(1 shl NumAlignBits) - 1] of Word;
    FLenMatch, FLenRep: TLenProbs;
    FLit: array of Word;
    { діапазонний декодер поточного LZMA-чанка }
    FChunk: array[0..65535] of Byte;
    FChunkLen, FChunkPos: LongInt;
    FRange, FCode: LongWord;
    procedure Fail(const Msg: string);
    function ReadByte: Byte;
    procedure ReadBytes(var Buf; N: LongInt);
    function ReadVarint: QWord;
    procedure Emit(B: Byte);
    procedure FlushOut;
    procedure ResetDict;
    procedure ResetState;
    function DictByte(Distance: LongWord): Byte;
    function RcByte: Byte;
    procedure RcInit;
    procedure RcNormalize;
    function RcBit(var Prob: Word): LongInt;
    function RcDirect(NumBits: LongInt): LongWord;
    function RcTree(var Probs: Word; NumBits: LongInt): LongWord;
    function RcRevTree(var Probs: Word; NumBits: LongInt): LongWord;
    function DecodeLen(var L: TLenProbs; PosState: LongInt): LongWord;
    procedure InitLen(var L: TLenProbs);
    procedure LzmaChunk(UncSize: LongWord);
    procedure Lzma2Stream;
    procedure DecodeBlock(BlockStart: QWord; HeaderByte: Byte;
      var Unpadded, Uncomp: QWord);
  public
    procedure Init(AIn, AOut: TStream; AMax: QWord);
    procedure Done;
    procedure Run;
    property Written: QWord read FWritten;
    property Failed: Boolean read FFailed;
    property FailMsg: string read FFailMsg;
  end;

procedure TXzDecoder.Init(AIn, AOut: TStream; AMax: QWord);
begin
  FFailed := False;
  FFailMsg := '';
  FIn := AIn;
  FOut := AOut;
  FMaxOutput := AMax;
  InitTables;
end;

procedure TXzDecoder.Done;
begin
  FDict := nil;
  FLit := nil;
end;

procedure TXzDecoder.Fail(const Msg: string);
begin
  if not FFailed then
  begin
    FFailed := True;
    FFailMsg := Msg;
  end;
end;

function TXzDecoder.ReadByte: Byte;
begin
  if FInPos >= FInLen then
  begin
    FInLen := FIn.Read(FInBuf, InBufSize);
    FInPos := 0;
    if FInLen <= 0 then
    begin
      FInLen := 0;
      begin
        Fail('несподіваний кінець xz-потоку');
        Exit;
      end;
    end;
  end;
  if FFailed then
  begin
    ReadByte := 0;
    Exit;
  end;
  ReadByte := FInBuf[FInPos];
  Inc(FInPos);
  Inc(FInTotal);
  if FCrcOn then
    FCrc := XzCrc32(ReadByte, 1, FCrc);
end;

procedure TXzDecoder.ReadBytes(var Buf; N: LongInt);
var
  I: LongInt;
  P: PByte;
begin
  if FFailed then
    Exit;
  P := @Buf;
  for I := 0 to N - 1 do
    P[I] := ReadByte;
end;

function TXzDecoder.ReadVarint: QWord;
var
  I: LongInt;
  B: Byte;
begin
  ReadVarint := 0;
  if FFailed then
    Exit;
  for I := 0 to 8 do
  begin
    B := ReadByte;
    ReadVarint := ReadVarint or (QWord(B and $7F) shl (7 * I));
    if (B and $80) = 0 then
    begin
      if (B = 0) and (I > 0) then
        begin
          Fail('неканонічне число в xz');
          Exit;
        end;
      Exit;
    end;
  end;
  begin
    Fail('завелике число в xz');
    Exit;
  end;
end;

procedure TXzDecoder.FlushOut;
begin
  if FFailed then
    Exit;
  if FOutLen = 0 then
    Exit;
  case FCheckType of
    1: FBlockCrc32 := XzCrc32(FOutBuf, FOutLen, FBlockCrc32);
    4: FBlockCrc64 := XzCrc64(FOutBuf, FOutLen, FBlockCrc64);
  end;
  FOut.WriteBuffer(FOutBuf, FOutLen);
  FOutLen := 0;
end;

procedure TXzDecoder.Emit(B: Byte);
begin
  if FFailed then
    Exit;
  if FWritten >= FMaxOutput then
    begin
      Fail('вивід перевищує дозволений розмір (' + IntToStr(FMaxOutput) + ' байт)');
      Exit;
    end;
  FDict[FDictPos] := B;
  Inc(FDictPos);
  if FDictPos >= FDictAlloc then
    FDictPos := 0;
  Inc(FProcessed);
  Inc(FWritten);
  Inc(FBlockOut);
  if FOutLen >= OutBufSize then
    FlushOut;
  FOutBuf[FOutLen] := B;
  Inc(FOutLen);
end;

procedure TXzDecoder.ResetDict;
begin
  FDictPos := 0;
  FProcessed := 0;
end;

{ Distance 0-базова: 0 це попередній байт. }
function TXzDecoder.DictByte(Distance: LongWord): Byte;
var
  P: Int64;
begin
  if FFailed then
  begin
    DictByte := 0;
    Exit;
  end;
  P := Int64(FDictPos) - 1 - Int64(Distance);
  while P < 0 do
    Inc(P, FDictAlloc);
  DictByte := FDict[P];
end;

function TXzDecoder.RcByte: Byte;
begin
  if FFailed then
  begin
    RcByte := 0;
    Exit;
  end;
  if FChunkPos >= FChunkLen then
    begin
      Fail('LZMA-чанк читає за межі своїх даних');
      Exit;
    end;
  RcByte := FChunk[FChunkPos];
  Inc(FChunkPos);
end;

procedure TXzDecoder.RcInit;
var
  I: LongInt;
begin
  if FFailed then
    Exit;
  if FChunkLen < 5 then
    begin
      Fail('LZMA-чанк коротший за 5 байтів');
      Exit;
    end;
  if RcByte <> 0 then
    begin
      Fail('перший байт діапазонного кодера не нуль');
      Exit;
    end;
  FCode := 0;
  for I := 1 to 4 do
    FCode := (FCode shl 8) or RcByte;
  FRange := LongWord($FFFFFFFF);
  if FCode = FRange then
    begin
      Fail('хибний початок діапазонного кодера');
      Exit;
    end;
end;

procedure TXzDecoder.RcNormalize;
begin
  if FFailed then
    Exit;
  if FRange < RcTop then
  begin
    FRange := FRange shl 8;
    FCode := (FCode shl 8) or RcByte;
  end;
end;

function TXzDecoder.RcBit(var Prob: Word): LongInt;
var
  Bound: LongWord;
begin
  if FFailed then
  begin
    RcBit := 0;
    Exit;
  end;
  RcNormalize;
  Bound := (FRange shr 11) * Prob;
  if FCode < Bound then
  begin
    FRange := Bound;
    Prob := Prob + ((2048 - Prob) shr 5);
    RcBit := 0;
  end
  else
  begin
    FRange := FRange - Bound;
    FCode := FCode - Bound;
    Prob := Prob - (Prob shr 5);
    RcBit := 1;
  end;
end;

function TXzDecoder.RcDirect(NumBits: LongInt): LongWord;
var
  I: LongInt;
begin
  RcDirect := 0;
  if FFailed then
    Exit;
  for I := 1 to NumBits do
  begin
    RcNormalize;
    FRange := FRange shr 1;
    if FCode >= FRange then
    begin
      FCode := FCode - FRange;
      RcDirect := (RcDirect shl 1) or 1;
    end
    else
      RcDirect := RcDirect shl 1;
  end;
end;

{ Дерево бітів від старшого: Probs це перший елемент масиву з 1 shl NumBits слів. }
function TXzDecoder.RcTree(var Probs: Word; NumBits: LongInt): LongWord;
var
  P: PWord;
  M, I: LongWord;
begin
  if FFailed then
  begin
    RcTree := 0;
    Exit;
  end;
  P := @Probs;
  M := 1;
  for I := 1 to NumBits do
    M := (M shl 1) or LongWord(RcBit(P[M]));
  RcTree := M - (LongWord(1) shl NumBits);
end;

function TXzDecoder.RcRevTree(var Probs: Word; NumBits: LongInt): LongWord;
var
  P: PWord;
  M, Sym: LongWord;
  I, B: LongInt;
begin
  if FFailed then
  begin
    RcRevTree := 0;
    Exit;
  end;
  P := @Probs;
  M := 1;
  Sym := 0;
  for I := 0 to NumBits - 1 do
  begin
    B := RcBit(P[M]);
    M := (M shl 1) or LongWord(B);
    Sym := Sym or (LongWord(B) shl I);
  end;
  RcRevTree := Sym;
end;

procedure TXzDecoder.InitLen(var L: TLenProbs);
var
  I, J: LongInt;
begin
  L.Choice := ProbInit;
  L.Choice2 := ProbInit;
  for I := 0 to PosStatesMax - 1 do
    for J := 0 to 7 do
    begin
      L.Low[I, J] := ProbInit;
      L.Mid[I, J] := ProbInit;
    end;
  for I := 0 to 255 do
    L.High[I] := ProbInit;
end;

function TXzDecoder.DecodeLen(var L: TLenProbs; PosState: LongInt): LongWord;
begin
  if FFailed then
  begin
    DecodeLen := 0;
    Exit;
  end;
  if RcBit(L.Choice) = 0 then
  begin
    DecodeLen := RcTree(L.Low[PosState, 0], LenLowBits);
    Exit;
  end;
  if RcBit(L.Choice2) = 0 then
  begin
    DecodeLen := 8 + RcTree(L.Mid[PosState, 0], LenMidBits);
    Exit;
  end;
  DecodeLen := 16 + RcTree(L.High[0], LenHighBits);
end;

procedure TXzDecoder.ResetState;
var
  I, J: LongInt;
begin
  FState := 0;
  FRep0 := 0; FRep1 := 0; FRep2 := 0; FRep3 := 0;
  for I := 0 to NumStates - 1 do
  begin
    for J := 0 to PosStatesMax - 1 do
    begin
      FIsMatch[I, J] := ProbInit;
      FIsRep0Long[I, J] := ProbInit;
    end;
    FIsRep[I] := ProbInit;
    FIsRepG0[I] := ProbInit;
    FIsRepG1[I] := ProbInit;
    FIsRepG2[I] := ProbInit;
  end;
  for I := 0 to 3 do
    for J := 0 to 63 do
      FPosSlot[I, J] := ProbInit;
  for I := 0 to High(FSpecPos) do
    FSpecPos[I] := ProbInit;
  for I := 0 to High(FAlign) do
    FAlign[I] := ProbInit;
  InitLen(FLenMatch);
  InitLen(FLenRep);
  for I := 0 to High(FLit) do
    FLit[I] := ProbInit;
end;

procedure TXzDecoder.LzmaChunk(UncSize: LongWord);
var
  Remaining: LongWord;
  PosState, LitState, Sym, MatchByte, Offs, MatchBit, Bit, I: LongInt;
  PrevByte: Byte;
  LitBase: SizeInt;
  Len, Dist, Slot, NumDirect: LongWord;
  LenState: LongInt;
  PosMask, LpMask: LongWord;
  Limit: QWord;
begin
  Remaining := UncSize;
  PosMask := (LongWord(1) shl FPb) - 1;
  LpMask := (LongWord(1) shl FLp) - 1;
  while Remaining > 0 do
  begin
    if FFailed then
      Exit;
    PosState := LongInt(FProcessed and PosMask);
    if RcBit(FIsMatch[FState, PosState]) = 0 then
    begin
      if FProcessed = 0 then
        PrevByte := 0
      else
        PrevByte := DictByte(0);
      LitState := LongInt(((FProcessed and LpMask) shl FLc) + (PrevByte shr (8 - FLc)));
      LitBase := SizeInt($300) * LitState;
      Sym := 1;
      if FState < 7 then
      begin
        while Sym < $100 do
          Sym := (Sym shl 1) or RcBit(FLit[LitBase + Sym]);
      end
      else
      begin
        MatchByte := DictByte(FRep0);
        Offs := $100;
        while Sym < $100 do
        begin
          MatchByte := MatchByte shl 1;
          MatchBit := MatchByte and Offs;
          Bit := RcBit(FLit[LitBase + Offs + MatchBit + Sym]);
          Sym := (Sym shl 1) or Bit;
          if Bit <> 0 then
            Offs := Offs and MatchBit
          else
            Offs := Offs and (not MatchBit);
        end;
      end;
      if FState < 4 then
        FState := 0
      else if FState < 10 then
        Dec(FState, 3)
      else
        Dec(FState, 6);
      Emit(Byte(Sym));
      Dec(Remaining);
      Continue;
    end;

    if RcBit(FIsRep[FState]) = 0 then
    begin
      FRep3 := FRep2; FRep2 := FRep1; FRep1 := FRep0;
      Len := DecodeLen(FLenMatch, PosState);
      if FState < 7 then
        FState := 7
      else
        FState := 10;
      if Len < 4 then
        LenState := LongInt(Len)
      else
        LenState := 3;
      Slot := RcTree(FPosSlot[LenState, 0], 6);
      if Slot < 4 then
        Dist := Slot
      else
      begin
        NumDirect := (Slot shr 1) - 1;
        Dist := (2 or (Slot and 1)) shl NumDirect;
        if Slot < EndPosModelIndex then
          Dist := Dist + RcRevTree(FSpecPos[Dist - Slot - 1], LongInt(NumDirect))
        else
        begin
          Dist := Dist + (RcDirect(LongInt(NumDirect) - NumAlignBits) shl NumAlignBits);
          Dist := Dist + RcRevTree(FAlign[0], NumAlignBits);
        end;
      end;
      if Dist = LongWord($FFFFFFFF) then
        begin
          Fail('маркер кінця LZMA недопустимий у LZMA2');
          Exit;
        end;
      FRep0 := Dist;
    end
    else
    begin
      if FProcessed = 0 then
        begin
          Fail('повтор перед першим байтом словника');
          Exit;
        end;
      if RcBit(FIsRepG0[FState]) = 0 then
      begin
        if RcBit(FIsRep0Long[FState, PosState]) = 0 then
        begin
          if FState < 7 then
            FState := 9
          else
            FState := 11;
          if QWord(FRep0) + 1 > FProcessed then
            begin
              Fail('відстань повтору за межами словника');
              Exit;
            end;
          Emit(DictByte(FRep0));
          Dec(Remaining);
          Continue;
        end;
      end
      else
      begin
        if RcBit(FIsRepG1[FState]) = 0 then
          Dist := FRep1
        else
        begin
          if RcBit(FIsRepG2[FState]) = 0 then
            Dist := FRep2
          else
          begin
            Dist := FRep3;
            FRep3 := FRep2;
          end;
          FRep2 := FRep1;
        end;
        FRep1 := FRep0;
        FRep0 := Dist;
      end;
      Len := DecodeLen(FLenRep, PosState);
      if FState < 7 then
        FState := 8
      else
        FState := 11;
    end;

    Inc(Len, MatchMinLen);
    Limit := FProcessed;
    if FDictSize < Limit then
      Limit := FDictSize;
    if QWord(FRep0) + 1 > Limit then
      begin
        Fail('відстань збігу за межами словника');
        Exit;
      end;
    if Len > Remaining then
      begin
        Fail('збіг виходить за межі LZMA-чанка');
        Exit;
      end;
    for I := 1 to LongInt(Len) do
      Emit(DictByte(FRep0));
    Dec(Remaining, Len);
  end;
  RcNormalize;
  if FCode <> 0 then
    begin
      Fail('LZMA-чанк закінчився з ненульовим кодом (пошкоджені дані)');
      Exit;
    end;
  if FChunkPos <> FChunkLen then
    begin
      Fail('LZMA-чанк не використав усі свої байти');
      Exit;
    end;
end;

procedure TXzDecoder.Lzma2Stream;
var
  Control, B1, B2, B3, B4, Props: Byte;
  UncSize, CompSize: LongWord;
  I: LongInt;
begin
  FNeedDictReset := True;
  FNeedProps := True;
  repeat
    if FFailed then
      Exit;
    Control := ReadByte;
    if Control = 0 then
      Exit;
    if Control >= $E0 then
    begin
      ResetDict;
      FNeedDictReset := False;
    end
    else if Control = 1 then
    begin
      ResetDict;
      FNeedDictReset := False;
      FNeedProps := True;
    end
    else if FNeedDictReset then
      begin
        Fail('перший чанк LZMA2 не скидає словник');
        Exit;
      end;

    if Control >= $80 then
    begin
      B1 := ReadByte; B2 := ReadByte; B3 := ReadByte; B4 := ReadByte;
      UncSize := ((LongWord(Control and $1F) shl 16) or (LongWord(B1) shl 8) or B2) + 1;
      CompSize := ((LongWord(B3) shl 8) or B4) + 1;
      if Control >= $C0 then
      begin
        Props := ReadByte;
        if Props > (4 * 5 + 4) * 9 + 8 then
          begin
            Fail('хибні властивості LZMA');
            Exit;
          end;
        FLc := Props mod 9;
        Props := Props div 9;
        FLp := Props mod 5;
        FPb := Props div 5;
        if FLc + FLp > 4 then
          begin
            Fail('lc+lp понад 4 не підтримується в LZMA2');
            Exit;
          end;
        SetLength(FLit, SizeInt($300) shl (FLc + FLp));
        FNeedProps := False;
        ResetState;
      end
      else if FNeedProps then
        begin
          Fail('LZMA-чанк без властивостей');
          Exit;
        end
      else if Control >= $A0 then
        ResetState;
      if CompSize > 65536 then
        begin
          Fail('чанк завеликий');
          Exit;
        end;
      FChunkLen := LongInt(CompSize);
      FChunkPos := 0;
      ReadBytes(FChunk, FChunkLen);
      RcInit;
      if FFailed then
        Exit;
      LzmaChunk(UncSize);
      if FFailed then
        Exit;
    end
    else
    begin
      if Control > 2 then
        begin
          Fail('хибний керувальний байт LZMA2');
          Exit;
        end;
      B1 := ReadByte; B2 := ReadByte;
      if FFailed then
        Exit;
      UncSize := ((LongWord(B1) shl 8) or B2) + 1;
      for I := 1 to LongInt(UncSize) do
        Emit(ReadByte);
      if FFailed then
        Exit;
    end;
  until False;
end;

procedure TXzDecoder.DecodeBlock(BlockStart: QWord; HeaderByte: Byte;
  var Unpadded, Uncomp: QWord);
var
  HeaderSize, I: LongInt;
  H: array[0..1023] of Byte;
  Flags, FilterCount: Byte;
  Pos: LongInt;
  DeclComp, DeclUnc, FilterId, PropSize, Crc: QWord;
  DictByteProp: Byte;
  HaveComp, HaveUnc: Boolean;
  StartData, CheckSize: QWord;
  Calc32: LongWord;
  Calc64: QWord;
  Stored: array[0..31] of Byte;
  Got: QWord;
  J: LongInt;

  function HByte: Byte;
  begin
    if FFailed then
    begin
      HByte := 0;
      Exit;
    end;
    if Pos >= HeaderSize - 4 then
      begin
        Fail('заголовок блоку xz обірваний');
        Exit;
      end;
    HByte := H[Pos];
    Inc(Pos);
  end;

  function HVarint: QWord;
  var
    K: LongInt;
    B: Byte;
  begin
    HVarint := 0;
    if FFailed then
      Exit;
    for K := 0 to 8 do
    begin
      B := HByte;
      HVarint := HVarint or (QWord(B and $7F) shl (7 * K));
      if (B and $80) = 0 then
        Exit;
    end;
    begin
      Fail('завелике число в заголовку блоку');
      Exit;
    end;
  end;

begin
  HeaderSize := (LongInt(HeaderByte) + 1) * 4;
  H[0] := HeaderByte;
  for I := 1 to HeaderSize - 1 do
    H[I] := ReadByte;
  if FFailed then
    Exit;
  Crc := QWord(H[HeaderSize - 4]) or (QWord(H[HeaderSize - 3]) shl 8) or
    (QWord(H[HeaderSize - 2]) shl 16) or (QWord(H[HeaderSize - 1]) shl 24);
  if XzCrc32(H, HeaderSize - 4, 0) <> LongWord(Crc) then
    begin
      Fail('CRC32 заголовка блоку не збігається');
      Exit;
    end;
  Pos := 1;
  Flags := HByte;
  if (Flags and $3C) <> 0 then
    begin
      Fail('зарезервовані біти заголовка блоку ненульові');
      Exit;
    end;
  FilterCount := (Flags and 3) + 1;
  HaveComp := (Flags and $40) <> 0;
  HaveUnc := (Flags and $80) <> 0;
  DeclComp := 0;
  DeclUnc := 0;
  if HaveComp then
    DeclComp := HVarint;
  if HaveUnc then
    DeclUnc := HVarint;
  if FilterCount <> 1 then
    begin
      Fail('підтримано лише один фільтр (LZMA2), у блоці ' + IntToStr(FilterCount));
      Exit;
    end;
  FilterId := HVarint;
  if FilterId <> $21 then
    begin
      Fail('фільтр xz ' + IntToStr(FilterId) + ' не підтримано (лише LZMA2)');
      Exit;
    end;
  PropSize := HVarint;
  if PropSize <> 1 then
    begin
      Fail('хибні властивості LZMA2');
      Exit;
    end;
  DictByteProp := HByte;
  if DictByteProp > 40 then
    begin
      Fail('хибний розмір словника LZMA2');
      Exit;
    end;
  if DictByteProp = 40 then
    FDictSize := QWord($FFFFFFFF)
  else
    FDictSize := QWord(2 or (DictByteProp and 1)) shl ((DictByteProp shr 1) + 11);
  if FDictSize > XzDictMax then
    begin
      Fail('словник ' + IntToStr(FDictSize) + ' байт завеликий (межа ' + IntToStr(XzDictMax) + ')');
      Exit;
    end;
  while Pos < HeaderSize - 4 do
    if HByte <> 0 then
      begin
        Fail('ненульове вирівнювання в заголовку блоку');
        Exit;
      end;

  { Кільце словника: не більше, ніж може бути виведено. }
  if FDictSize < FMaxOutput then
    FDictAlloc := SizeInt(FDictSize)
  else if FMaxOutput > 0 then
    FDictAlloc := SizeInt(FMaxOutput)
  else
    FDictAlloc := 1;
  if FDictAlloc < 1 then
    FDictAlloc := 1;
  SetLength(FDict, FDictAlloc);

  FBlockCrc32 := 0;
  FBlockCrc64 := 0;
  FBlockOut := 0;
  StartData := FInTotal;
  Lzma2Stream;
  if FFailed then
    Exit;
  FlushOut;
  Uncomp := FBlockOut;

  if FFailed then
    Exit;
  I := 0;
  while ((FInTotal - BlockStart) and 3) <> 0 do
  begin
    if ReadByte <> 0 then
      begin
        Fail('ненульове вирівнювання після блоку');
        Exit;
      end;
    Inc(I);
  end;
  CheckSize := 0;
  case FCheckType of
    0: CheckSize := 0;
    1: CheckSize := 4;
    4: CheckSize := 8;
  end;
  Unpadded := (FInTotal - BlockStart) + CheckSize - QWord(I);
  if HaveComp and (DeclComp <> (FInTotal - QWord(I) - StartData)) then
    begin
      Fail('заявлений стиснений розмір блоку не збігається');
      Exit;
    end;
  if HaveUnc and (DeclUnc <> Uncomp) then
    begin
      Fail('заявлений нестиснений розмір блоку не збігається');
      Exit;
    end;
  if CheckSize > 0 then
  begin
    for J := 0 to LongInt(CheckSize) - 1 do
      Stored[J] := ReadByte;
    if FFailed then
      Exit;
    Got := 0;
    for J := LongInt(CheckSize) - 1 downto 0 do
      Got := (Got shl 8) or Stored[J];
    Calc32 := FBlockCrc32;
    Calc64 := FBlockCrc64;
    if FCheckType = 1 then
    begin
      if QWord(Calc32) <> Got then
        begin
          Fail('CRC32 блоку не збігається: дані пошкоджені');
          Exit;
        end;
    end
    else if Calc64 <> Got then
      begin
        Fail('CRC64 блоку не збігається: дані пошкоджені');
        Exit;
      end;
  end;
end;

procedure TXzDecoder.Run;
var
  Hdr: array[0..11] of Byte;
  Flags: array[0..1] of Byte;
  B: Byte;
  I: LongInt;
  Unpadded, Uncomp, IndexStart, NumRec, RecU, RecUn, Backward: QWord;
  Recs: array of record U, N: QWord; end;
  Count: LongInt;
  Footer: array[0..11] of Byte;
  Crc: LongWord;
  IndexSize: QWord;
begin
  FInPos := 0; FInLen := 0; FInTotal := 0;
  FOutLen := 0; FWritten := 0;
  ReadBytes(Hdr, 12);
  if FFailed then
    Exit;
  if (Hdr[0] <> $FD) or (Hdr[1] <> $37) or (Hdr[2] <> $7A) or (Hdr[3] <> $58) or
     (Hdr[4] <> $5A) or (Hdr[5] <> 0) then
    begin
      Fail('це не xz: хибний підпис');
      Exit;
    end;
  Flags[0] := Hdr[6];
  Flags[1] := Hdr[7];
  if (Flags[0] <> 0) or ((Flags[1] and $F0) <> 0) then
    begin
      Fail('зарезервовані біти заголовка потоку ненульові');
      Exit;
    end;
  Crc := LongWord(Hdr[8]) or (LongWord(Hdr[9]) shl 8) or (LongWord(Hdr[10]) shl 16) or
    (LongWord(Hdr[11]) shl 24);
  if XzCrc32(Hdr[6], 2, 0) <> Crc then
    begin
      Fail('CRC32 заголовка потоку не збігається');
      Exit;
    end;
  FCheckType := Flags[1] and $0F;
  if not (FCheckType in [0, 1, 4]) then
    begin
      Fail('перевірка xz типу ' + IntToStr(FCheckType) + ' не підтримана (лише none, CRC32, CRC64)');
      Exit;
    end;

  Count := 0;
  SetLength(Recs, 0);
  repeat
    if FFailed then
      Exit;
    B := ReadByte;
    if FFailed then
      Exit;
    if B = 0 then
      Break;
    DecodeBlock(FInTotal - 1, B, Unpadded, Uncomp);
    if FFailed then
      Exit;
    SetLength(Recs, Count + 1);
    Recs[Count].U := Unpadded;
    Recs[Count].N := Uncomp;
    Inc(Count);
  until False;

  { Індекс. Байт-індикатор уже прочитано. }
  IndexStart := FInTotal - 1;
  FCrcOn := True;
  FCrc := XzCrc32(B, 1, 0);
  NumRec := ReadVarint;
  if FFailed then
    Exit;
  if NumRec <> QWord(Count) then
    begin
      Fail('індекс xz описує ' + IntToStr(NumRec) + ' блоків, прочитано ' + IntToStr(Count));
      Exit;
    end;
  for I := 0 to Count - 1 do
  begin
    RecU := ReadVarint;
    RecUn := ReadVarint;
    if FFailed then
      Exit;
    if (RecU <> Recs[I].U) or (RecUn <> Recs[I].N) then
      begin
        Fail('запис індексу не збігається з блоком ' + IntToStr(I + 1));
        Exit;
      end;
  end;
  while ((FInTotal - IndexStart) and 3) <> 0 do
    if ReadByte <> 0 then
      begin
        Fail('ненульове вирівнювання індексу');
        Exit;
      end;
  Crc := FCrc;
  FCrcOn := False;
  ReadBytes(Footer, 4);
  if FFailed then
    Exit;
  if (LongWord(Footer[0]) or (LongWord(Footer[1]) shl 8) or (LongWord(Footer[2]) shl 16) or
      (LongWord(Footer[3]) shl 24)) <> Crc then
    begin
      Fail('CRC32 індексу не збігається');
      Exit;
    end;
  IndexSize := FInTotal - IndexStart;
  ReadBytes(Footer, 12);
  if FFailed then
    Exit;
  if XzCrc32(Footer[4], 6, 0) <> (LongWord(Footer[0]) or (LongWord(Footer[1]) shl 8) or
      (LongWord(Footer[2]) shl 16) or (LongWord(Footer[3]) shl 24)) then
    begin
      Fail('CRC32 підвалу не збігається');
      Exit;
    end;
  Backward := QWord(Footer[4]) or (QWord(Footer[5]) shl 8) or (QWord(Footer[6]) shl 16) or
    (QWord(Footer[7]) shl 24);
  if IndexSize <> (Backward + 1) * 4 then
    begin
      Fail('розмір індексу в підвалі не збігається');
      Exit;
    end;
  if (Footer[8] <> Flags[0]) or (Footer[9] <> Flags[1]) then
    begin
      Fail('прапорці підвалу не збігаються із заголовком');
      Exit;
    end;
  if (Footer[10] <> $59) or (Footer[11] <> $5A) then
    begin
      Fail('хибний кінцевий підпис xz');
      Exit;
    end;
  if (FInPos < FInLen) or (FIn.Read(B, 1) <> 0) then
    begin
      Fail('після xz-потоку є зайві байти');
      Exit;
    end;
  FlushOut;
end;

function XzDecode(Input, Output: TStream; MaxOutput: QWord; var Written: QWord;
  var ErrorText: string): Boolean;
var
  D: TXzDecoder;
begin
  XzDecode := False;
  ErrorText := '';
  Written := 0;
  D.Init(Input, Output, MaxOutput);
  D.Run;
  Written := D.Written;
  if D.Failed then
    ErrorText := D.FailMsg
  else
    XzDecode := True;
  D.Done;
end;

end.
