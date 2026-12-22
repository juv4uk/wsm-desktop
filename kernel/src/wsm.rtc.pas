{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Апаратний годинник (CMOS RTC): лише читання години й хвилини. Пояс не вгадується:
  показуємо те, що є в годиннику. }
unit wsm.rtc;

{$mode objfpc}{$H-}{$J-}{$asmmode intel}{$CODEPAGE UTF8}

interface

{ Перетворює BCD-байт; -1 означає, що один із ніблів не є десятковою цифрою. }
function WsmRtcFromBcd(B: Byte): LongInt;

{$ifndef WSM_KERNEL}
type
  { Тестова точка входу доступна лише host self-test, не freestanding kernel API. }
  TWsmRtcReadRegister = function(Reg: Byte): Byte;

{ Той самий bounded read path із переданим джерелом регістрів; лише для host self-test. }
function WsmRtcReadWithReader(ReadRegister: TWsmRtcReadRegister;
  out Hour, Min: LongInt): Boolean;
{$endif}

{ Читає CMOS RTC. False означає некоректний формат, тайм-аут або нестабільні дані. }
function WsmRtcRead(out Hour, Min: LongInt): Boolean;

implementation

{$ifdef WSM_KERNEL}
type
  { Приватний тип: у freestanding kernel він не входить до unit interface. }
  TWsmRtcReadRegister = function(Reg: Byte): Byte;
{$endif}

const
  WSM_RTC_UIP_POLL_LIMIT = 100000;
  WSM_RTC_SAMPLE_LIMIT = 1000;

function CmosRead(Reg: Byte): Byte; assembler; nostackframe;
asm
  mov al, dil
  out 70h, al
  in al, 71h
end;

function WsmRtcFromBcd(B: Byte): LongInt;
begin
  Result := -1;
  if ((B shr 4) > 9) or ((B and $0F) > 9) then
    Exit;
  Result := (B shr 4) * 10 + (B and $0F);
end;

function WaitForUpdateEnd(ReadRegister: TWsmRtcReadRegister): Boolean;
var
  Poll: LongInt;
begin
  Result := False;
  for Poll := 1 to WSM_RTC_UIP_POLL_LIMIT do
    if (ReadRegister($0A) and $80) = 0 then
      Exit(True);
end;

function WsmRtcReadWithReader(ReadRegister: TWsmRtcReadRegister;
  out Hour, Min: LongInt): Boolean;
var
  H1, M1, H2, M2, Format: Byte;
  Sample: LongInt;
  Stable, Pm: Boolean;
  HourValue, MinuteValue: LongInt;
begin
  Hour := 0;
  Min := 0;
  Result := False;
  if not Assigned(ReadRegister) then
    Exit;

  Stable := False;
  for Sample := 1 to WSM_RTC_SAMPLE_LIMIT do
  begin
    if not WaitForUpdateEnd(ReadRegister) then
      Exit;

    H1 := ReadRegister($04);
    M1 := ReadRegister($02);

    if not WaitForUpdateEnd(ReadRegister) then
      Exit;

    H2 := ReadRegister($04);
    M2 := ReadRegister($02);

    { UIP могло початися під час читання H2/M2. Не приймаємо такий зразок:
      дочікуємося завершення оновлення й беремо обидва значення знову. }
    if (ReadRegister($0A) and $80) <> 0 then
    begin
      if not WaitForUpdateEnd(ReadRegister) then
        Exit;
      Continue;
    end;

    if (H1 = H2) and (M1 = M2) then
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
    HourValue := WsmRtcFromBcd(H2);
    MinuteValue := WsmRtcFromBcd(M2);
  end
  else
  begin
    HourValue := H2;
    MinuteValue := M2;
  end;

  if (HourValue < 0) or (MinuteValue < 0) or (MinuteValue > 59) then
    Exit;

  if (Format and $02) = 0 then
  begin
    if (HourValue < 1) or (HourValue > 12) then
      Exit;
    if Pm then
    begin
      if HourValue < 12 then
        Inc(HourValue, 12);
    end
    else if HourValue = 12 then
      HourValue := 0;
  end
  else if Pm or (HourValue > 23) then
    Exit;

  Hour := HourValue;
  Min := MinuteValue;
  Result := True;
end;

function WsmRtcRead(out Hour, Min: LongInt): Boolean;
begin
  Result := WsmRtcReadWithReader(@CmosRead, Hour, Min);
end;

end.
