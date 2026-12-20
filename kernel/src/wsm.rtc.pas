{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Апаратний годинник (CMOS RTC): лише читання години й хвилини. Пояс не вгадується:
  показуємо те, що є в годиннику. }
unit wsm.rtc;

{$mode objfpc}{$H-}{$J-}{$asmmode intel}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

interface

{ Чисте перетворення упакованого BCD-байта; не звертається до CMOS. }
function WsmRtcFromBcd(B: Byte): LongInt;

{ False, якщо годинник відповідає нісенітницею. }
function WsmRtcRead(out Hour, Min: LongInt): Boolean;

implementation

function CmosRead(Reg: Byte): Byte; assembler; nostackframe;
asm
  mov al, dil
  out 70h, al
  in al, 71h
end;

function WsmRtcFromBcd(B: Byte): LongInt;
begin
  Result := (B shr 4) * 10 + (B and $0F);
end;

function WsmRtcRead(out Hour, Min: LongInt): Boolean;
var
  H, M, Format, H2, M2: Byte;
  Tries: LongInt;
  Pm: Boolean;
begin
  Hour := 0;
  Min := 0;
  Tries := 0;
  { Двічі те саме значить, що читання не потрапило на оновлення. }
  repeat
    while ((CmosRead($0A) and $80) <> 0) and (Tries < 100000) do
      Inc(Tries);
    H := CmosRead($04);
    M := CmosRead($02);
    H2 := CmosRead($04);
    M2 := CmosRead($02);
    Inc(Tries);
  until ((H = H2) and (M = M2)) or (Tries >= 100000);

  Format := CmosRead($0B);
  Pm := (H and $80) <> 0;
  H := H and $7F;
  if (Format and $04) = 0 then
  begin
    Hour := WsmRtcFromBcd(H);
    Min := WsmRtcFromBcd(M);
  end
  else
  begin
    Hour := H;
    Min := M;
  end;
  if (Format and $02) = 0 then
  begin
    Hour := Hour mod 12;
    if Pm then
      Inc(Hour, 12);
  end;
  Result := (Hour < 24) and (Min < 60);
end;

end.
