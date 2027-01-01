{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Апаратний годинник (CMOS RTC): лише читання дати й часу. Пояс тут не вгадується,
  цим займається wsm.time. Рік двозначний, тож вважаємо його 2000..2099. }
unit wsm.rtc;

{$mode fpc}{$H-}{$J-}{$asmmode intel}{$CODEPAGE UTF8}

interface

{ Перетворює BCD-байт; -1 означає, що один із ніблів не є десятковою цифрою. }
function WsmRtcFromBcd(B: Byte): LongInt;

{$ifndef WSM_KERNEL}
type
  { Тестова точка входу доступна лише host self-test, не freestanding kernel API. }
  { `cdecl` явно: це System V, тобто ті самі регістри, у яких `CmosRead`
    читає `dil`. Без явної конвенції адресу асемблерної routine не можна
    покласти в процедурну змінну (FPC вимагає однакову конвенцію), а
    Кісточка таку адресу без `cdecl` відхиляє навмисно. }
  TWsmRtcReadRegister = function(Reg: Byte): Byte; cdecl;

{ Той самий bounded read path із переданим джерелом регістрів; лише для host self-test. }
function WsmRtcReadWithReader(ReadRegister: TWsmRtcReadRegister;
  var Year, Month, Day, Hour, Min, Sec: LongInt): Boolean;
{$endif}

{ Читає CMOS RTC. False означає некоректний формат, тайм-аут або нестабільні дані. }
function WsmRtcRead(var Year, Month, Day, Hour, Min, Sec: LongInt): Boolean;

implementation

{$ifdef WSM_KERNEL}
type
  { Приватний тип: у freestanding kernel він не входить до unit interface. }
  TWsmRtcReadRegister = function(Reg: Byte): Byte; cdecl;
{$endif}

const
  WSM_RTC_UIP_POLL_LIMIT = 100000;
  WSM_RTC_SAMPLE_LIMIT = 1000;

function CmosRead(Reg: Byte): Byte; cdecl; assembler; nostackframe;
asm
  mov al, dil
  out 70h, al
  in al, 71h
end;

function WsmRtcFromBcd(B: Byte): LongInt;
begin
  WsmRtcFromBcd := -1;
  if ((B shr 4) > 9) or ((B and $0F) > 9) then
    Exit;
  WsmRtcFromBcd := (B shr 4) * 10 + (B and $0F);
end;

function WaitForUpdateEnd(ReadRegister: TWsmRtcReadRegister): Boolean;
var
  Poll: LongInt;
begin
  WaitForUpdateEnd := False;
  for Poll := 1 to WSM_RTC_UIP_POLL_LIMIT do
    if (ReadRegister($0A) and $80) = 0 then
      begin WaitForUpdateEnd := True; Exit; end;
end;

function WsmRtcReadWithReader(ReadRegister: TWsmRtcReadRegister;
  var Year, Month, Day, Hour, Min, Sec: LongInt): Boolean;
var
  S1, M1, H1, D1, N1, Y1, S2, M2, H2, D2, N2, Y2, Format: Byte;
  Sample, V, Mi, Se, D, Mo, Y: LongInt;
  Stable, Pm: Boolean;
begin
  Year := 0;
  Month := 0;
  Day := 0;
  Hour := 0;
  Min := 0;
  Sec := 0;
  WsmRtcReadWithReader := False;
  if not Assigned(ReadRegister) then
    Exit;

  Stable := False;
  for Sample := 1 to WSM_RTC_SAMPLE_LIMIT do
  begin
    if not WaitForUpdateEnd(ReadRegister) then
      Exit;

    S1 := ReadRegister($00);
    M1 := ReadRegister($02);
    H1 := ReadRegister($04);
    D1 := ReadRegister($07);
    N1 := ReadRegister($08);
    Y1 := ReadRegister($09);

    if not WaitForUpdateEnd(ReadRegister) then
      Exit;

    S2 := ReadRegister($00);
    M2 := ReadRegister($02);
    H2 := ReadRegister($04);
    D2 := ReadRegister($07);
    N2 := ReadRegister($08);
    Y2 := ReadRegister($09);

    { UIP могло початися під час другого читання. Такий зразок не приймаємо:
      дочікуємося завершення оновлення й читаємо все знову. }
    if (ReadRegister($0A) and $80) <> 0 then
    begin
      if not WaitForUpdateEnd(ReadRegister) then
        Exit;
      Continue;
    end;

    if (S1 = S2) and (M1 = M2) and (H1 = H2) and (D1 = D2) and (N1 = N2) and (Y1 = Y2) then
    begin
      Stable := True;
      Break;
    end;
  end;
  if not Stable then
    Exit;

  Format := ReadRegister($0B);
  Pm := (H2 and $80) <> 0;
  H2 := H2 and $7F;

  if (Format and $04) = 0 then
  begin
    Se := WsmRtcFromBcd(S2);
    Mi := WsmRtcFromBcd(M2);
    V := WsmRtcFromBcd(H2);
    D := WsmRtcFromBcd(D2);
    Mo := WsmRtcFromBcd(N2);
    Y := WsmRtcFromBcd(Y2);
  end
  else
  begin
    Se := S2;
    Mi := M2;
    V := H2;
    D := D2;
    Mo := N2;
    Y := Y2;
  end;

  if (V < 0) or (Mi < 0) or (Mi > 59) or (Se < 0) or (Se > 59) or
     (D < 1) or (D > 31) or (Mo < 1) or (Mo > 12) or (Y < 0) or (Y > 99) then
    Exit;

  if (Format and $02) = 0 then
  begin
    if (V < 1) or (V > 12) then
      Exit;
    if Pm then
    begin
      if V < 12 then
        Inc(V, 12);
    end
    else if V = 12 then
      V := 0;
  end
  else if Pm or (V > 23) then
    Exit;

  Year := 2000 + Y;
  Month := Mo;
  Day := D;
  Hour := V;
  Min := Mi;
  Sec := Se;
  WsmRtcReadWithReader := True;
end;

function WsmRtcRead(var Year, Month, Day, Hour, Min, Sec: LongInt): Boolean;
begin
  WsmRtcRead := WsmRtcReadWithReader(@CmosRead, Year, Month, Day, Hour, Min, Sec);
end;

end.
