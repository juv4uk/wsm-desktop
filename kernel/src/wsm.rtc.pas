{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Апаратний годинник (CMOS RTC): лише читання години й хвилини. Пояс не вгадується:
  показуємо те, що є в годиннику. }
unit wsm.rtc;

{$mode objfpc}{$H-}{$J-}{$asmmode intel}{$CODEPAGE UTF8}

interface

{ Чисте перетворення упакованого BCD-байта. -1 означає некоректну цифру. }
function WsmRtcFromBcd(B: Byte): LongInt;

{ False, якщо годинник відповідає нісенітницею або не дає стабільного зразка. }
function WsmRtcRead(out Hour, Min: LongInt): Boolean;

{$ifndef WSM_KERNEL}
{ Тестовий вхід для host self-test. У freestanding kernel API цього типу немає. }
type
  TWsmRtcReader = function(Reg: Byte): Byte;

function WsmRtcReadUsing(Reader: TWsmRtcReader;
  out Hour, Min: LongInt): Boolean;
{$endif}

implementation

{$ifdef WSM_KERNEL}
type
  TWsmRtcReader = function(Reg: Byte): Byte;
{$endif}

const
  RTC_UIP_POLL_LIMIT = 100000;
  RTC_STABLE_SAMPLE_LIMIT = 8;

function CmosRead(Reg: Byte): Byte; assembler; nostackframe;
asm
  mov al, dil
  out 70h, al
  in al, 71h
end;

function WsmRtcFromBcd(B: Byte): LongInt;
var
  HighDigit, LowDigit: Byte;
begin
  HighDigit := B shr 4;
  LowDigit := B and $0F;
  if (HighDigit > 9) or (LowDigit > 9) then
  begin
    Result := -1;
    Exit;
  end;
  Result := HighDigit * 10 + LowDigit;
end;

function DecodeRtcByte(B: Byte; BinaryMode: Boolean;
  out Value: LongInt): Boolean;
begin
  if BinaryMode then
    Value := B
  else
    Value := WsmRtcFromBcd(B);
  Result := Value >= 0;
end;

function DecodeRtcTime(RawHour, RawMin, Format: Byte;
  out Hour, Min: LongInt): Boolean;
var
  H, M: LongInt;
  Pm, BinaryMode, TwentyFourHour: Boolean;
begin
  Hour := 0;
  Min := 0;
  Result := False;

  Pm := (RawHour and $80) <> 0;
  RawHour := RawHour and $7F;
  BinaryMode := (Format and $04) <> 0;
  TwentyFourHour := (Format and $02) <> 0;

  if not DecodeRtcByte(RawHour, BinaryMode, H) then
    Exit;
  if not DecodeRtcByte(RawMin, BinaryMode, M) then
    Exit;
  if M > 59 then
    Exit;

  if TwentyFourHour then
  begin
    { Біт PM має значення лише в 12-годинному режимі. }
    if Pm or (H > 23) then
      Exit;
    Hour := H;
  end
  else
  begin
    if (H < 1) or (H > 12) then
      Exit;
    if H = 12 then
      Hour := 0
    else
      Hour := H;
    if Pm then
      Inc(Hour, 12);
  end;

  Min := M;
  Result := True;
end;

function ReadRtcUsing(Reader: TWsmRtcReader;
  out Hour, Min: LongInt): Boolean;
var
  Attempt, PollCount: LongInt;
  Hour1, Min1, Hour2, Min2: Byte;
  Format1, Format2: Byte;
begin
  Hour := 0;
  Min := 0;
  Result := False;
  if not Assigned(Reader) then
    Exit;

  for Attempt := 1 to RTC_STABLE_SAMPLE_LIMIT do
  begin
    { Не читаємо час усередині оновлення CMOS. Тайм-аут означає відмову. }
    PollCount := 0;
    while (Reader($0A) and $80) <> 0 do
    begin
      Inc(PollCount);
      if PollCount >= RTC_UIP_POLL_LIMIT then
        Exit;
    end;

    Format1 := Reader($0B);
    Hour1 := Reader($04);
    Min1 := Reader($02);
    Hour2 := Reader($04);
    Min2 := Reader($02);
    Format2 := Reader($0B);

    { Якщо оновлення почалось під час зразка або змінився формат - повторюємо. }
    if (Reader($0A) and $80) <> 0 then
      Continue;
    if ((Format1 xor Format2) and $06) <> 0 then
      Continue;
    if (Hour1 <> Hour2) or (Min1 <> Min2) then
      Continue;

    Result := DecodeRtcTime(Hour1, Min1, Format2, Hour, Min);
    Exit;
  end;
end;

function WsmRtcRead(out Hour, Min: LongInt): Boolean;
begin
  Result := ReadRtcUsing(@CmosRead, Hour, Min);
end;

{$ifndef WSM_KERNEL}
function WsmRtcReadUsing(Reader: TWsmRtcReader;
  out Hour, Min: LongInt): Boolean;
begin
  Result := ReadRtcUsing(Reader, Hour, Min);
end;
{$endif}

end.
