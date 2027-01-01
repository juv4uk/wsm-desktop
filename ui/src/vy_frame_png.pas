{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Кадр екрана у PNG (1 біт на точку, палітра паперу й чорнила).

  Окремо від vy_agent_host: кодування кадру не залежить ні від сокета, ні від
  прав, ні від MCP — це чиста функція кадру в байти PNG. Стискання zlib
  сховане в stored-блоках, тож модуль не тягне zlib і не має залежностей,
  крім vy_frame і кольорів vy_fb.
}
unit vy_frame_png;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_frame;

{ Кадр у PNG (два кольори, логічний розмір): те, що бачить screen.read. }
function FramePng(const F: TFrame): RawByteString;

implementation

uses
  vy_fb;   { кольори кадру для PNG: потрібні й там, де агента нема }

function Be32(V: LongWord): RawByteString;
begin
  SetLength(Be32, 4);
  Be32[1] := AnsiChar(V shr 24);
  Be32[2] := AnsiChar((V shr 16) and $FF);
  Be32[3] := AnsiChar((V shr 8) and $FF);
  Be32[4] := AnsiChar(V and $FF);
end;

function Crc32(const S: RawByteString): LongWord;
var
  I, K: LongInt;
begin
  Crc32 := $FFFFFFFF;
  for I := 1 to Length(S) do
  begin
    Crc32 := Crc32 xor Ord(S[I]);
    for K := 1 to 8 do
      if (Crc32 and 1) <> 0 then
        Crc32 := (Crc32 shr 1) xor $EDB88320
      else
        Crc32 := Crc32 shr 1;
  end;
  Crc32 := Crc32 xor $FFFFFFFF;
end;

function Chunk(const Kind, Data: RawByteString): RawByteString;
begin
  Chunk := Be32(Length(Data)) + Kind + Data + Be32(Crc32(Kind + Data));
end;

function FramePng(const F: TFrame): RawByteString;
const
  Magic: array[0..7] of Byte = (137, 80, 78, 71, 13, 10, 26, 10);
var
  W, H, X, Y, Stride, At, N, I: LongInt;
  Raw, Z, Head, Pal: RawByteString;
  S1, S2: LongWord;
begin
  W := FrameW(F);
  H := FrameH(F);
  Stride := 1 + (W + 7) div 8;
  SetLength(Raw, Stride * H);
  FillChar(Raw[1], Length(Raw), 0);
  for Y := 0 to H - 1 do
    for X := 0 to W - 1 do
      if FrameGet(F, X, Y) then
      begin
        At := Y * Stride + 2 + X div 8;
        Raw[At] := AnsiChar(Ord(Raw[At]) or ($80 shr (X and 7)));
      end;
  { zlib без стискання: блоки stored по 65535 байтів і Adler-32 }
  Z := #$78#$01;
  At := 1;
  repeat
    N := Length(Raw) - At + 1;
    if N > 65535 then N := 65535;
    if At + N > Length(Raw) then Z := Z + #1 else Z := Z + #0;
    Z := Z + AnsiChar(N and $FF) + AnsiChar(N shr 8) +
      AnsiChar((not N) and $FF) + AnsiChar(((not N) shr 8) and $FF) + Copy(Raw, At, N);
    Inc(At, N);
  until At > Length(Raw);
  S1 := 1; S2 := 0;
  for I := 1 to Length(Raw) do
  begin
    S1 := (S1 + Ord(Raw[I])) mod 65521;
    S2 := (S2 + S1) mod 65521;
  end;
  Z := Z + Be32((S2 shl 16) or S1);
  Head := Be32(W) + Be32(H) + #1#3#0#0#0;       { 1 біт, палітра }
  Pal := AnsiChar(PaperR) + AnsiChar(PaperG) + AnsiChar(PaperB) +
    AnsiChar(InkR) + AnsiChar(InkG) + AnsiChar(InkB);
  SetLength(FramePng, 8);
  Move(Magic, FramePng[1], 8);
  FramePng := FramePng + Chunk('IHDR', Head) + Chunk('PLTE', Pal) + Chunk('IDAT', Z) +
    Chunk('IEND', '');
end;

end.
