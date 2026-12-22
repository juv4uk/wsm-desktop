{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Апаратний годинник (CMOS RTC): лише читання дати й часу. Пояс тут не вгадується,
  цим займається wsm.time. Рік двозначний, тож вважаємо його 2000..2099. }
unit wsm.rtc;

{$mode objfpc}{$H-}{$J-}{$asmmode intel}{$CODEPAGE UTF8}

interface

{ Чисте перетворення упакованого BCD-байта; не звертається до CMOS. }
function WsmRtcFromBcd(B: Byte): LongInt;

{ False, якщо годинник відповідає нісенітницею. }
function WsmRtcRead(out Year, Month, Day, Hour, Min, Sec: LongInt): Boolean;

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

function WsmRtcRead(out Year, Month, Day, Hour, Min, Sec: LongInt): Boolean;
var
  Format, S1, M1, H1, D1, N1, Y1, S2, M2, H2, D2, N2, Y2: Byte;
  Tries: LongInt;
  Pm, Same: Boolean;
begin
  Tries := 0;
  { Двічі те саме значить, що читання не потрапило на оновлення. }
  repeat
    while ((CmosRead($0A) and $80) <> 0) and (Tries < 100000) do
      Inc(Tries);
    S1 := CmosRead($00);
    M1 := CmosRead($02);
    H1 := CmosRead($04);
    D1 := CmosRead($07);
    N1 := CmosRead($08);
    Y1 := CmosRead($09);
    S2 := CmosRead($00);
    M2 := CmosRead($02);
    H2 := CmosRead($04);
    D2 := CmosRead($07);
    N2 := CmosRead($08);
    Y2 := CmosRead($09);
    Same := (S1 = S2) and (M1 = M2) and (H1 = H2) and (D1 = D2) and (N1 = N2) and (Y1 = Y2);
    Inc(Tries);
  until Same or (Tries >= 100000);

  Format := CmosRead($0B);
  Pm := (H1 and $80) <> 0;
  H1 := H1 and $7F;
  if (Format and $04) = 0 then
  begin
    Sec := WsmRtcFromBcd(S1);
    Min := WsmRtcFromBcd(M1);
    Hour := WsmRtcFromBcd(H1);
    Day := WsmRtcFromBcd(D1);
    Month := WsmRtcFromBcd(N1);
    Year := 2000 + WsmRtcFromBcd(Y1);
  end
  else
  begin
    Sec := S1;
    Min := M1;
    Hour := H1;
    Day := D1;
    Month := N1;
    Year := 2000 + Y1;
  end;
  if (Format and $02) = 0 then
  begin
    Hour := Hour mod 12;
    if Pm then
      Inc(Hour, 12);
  end;
  Result := Same and (Hour < 24) and (Min < 60) and (Sec < 60) and
    (Day >= 1) and (Day <= 31) and (Month >= 1) and (Month <= 12) and (Year <= 2099);
end;

end.
