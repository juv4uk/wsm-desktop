{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  bazar_system_hwfmt: граматика блоку заліза (ADR 0050).

  Одна відповідальність: сказати, чи годиться значення для ключа заліза —
  і нічого більше. Ним користуються і декларація (bazar_system_decl), і
  маніфест покоління (bazar_system_manifest), щоб правила не розійшлися.

  Чисті функції: без SysUtils, без файлів, без винятків.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit bazar_system_hwfmt;

interface

const
  HwMinWidth = 320;
  HwMaxWidth = 16384;
  HwMinHeight = 240;
  HwMaxHeight = 16384;
  HwMinMemoryMib = 64;
  HwMaxMemoryMib = 1048576;

{ Ім'я плати, ім'я пакета-драйвера: літери, цифри, '.', '_', '-', до 128. }
function BazarHwNameValid(const Value: string): Boolean;

{ hardware.screen = <ширина>x<висота>, канонічні числа без ведучого нуля. }
function BazarHwScreenValid(const Value: string): Boolean;

{ device.N = pci:<ven>:<dev>, рівно 4+4 малі шістнадцятирічні цифри. }
function BazarHwPciIdValid(const Value: string): Boolean;

{ Канонічне додатне ціле без ведучого нуля в межах 1..Maximum. }
function BazarHwNumberValid(const Value: string; Maximum: LongInt): Boolean;

implementation

function IsNameChar(C: Char): Boolean;
begin
  IsNameChar := (C in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '-']);
end;

function IsHexDigit(C: Char): Boolean;
begin
  IsHexDigit := (C in ['0'..'9', 'a'..'f']);
end;

function BazarHwNameValid(const Value: string): Boolean;
var
  I: LongInt;
begin
  BazarHwNameValid := (Value <> '') and (Length(Value) <= 128);
  if not BazarHwNameValid then
    Exit;
  for I := 1 to Length(Value) do
    if not IsNameChar(Value[I]) then
    begin
      BazarHwNameValid := False;
      Exit;
    end;
end;

function ParseNumber(const Value: string; Maximum: LongInt;
  var Number: LongInt): Boolean;
var
  I: SizeInt;
  Accum: QWord;
begin
  ParseNumber := False;
  Number := 0;
  if (Value = '') or (Length(Value) > 9) then
    Exit;
  if (Length(Value) > 1) and (Value[1] = '0') then
    Exit;
  Accum := 0;
  for I := 1 to Length(Value) do
  begin
    if not (Value[I] in ['0'..'9']) then
      Exit;
    Accum := Accum * 10 + QWord(Ord(Value[I]) - Ord('0'));
    if Accum > QWord(Maximum) then
      Exit;
  end;
  if Accum = 0 then
    Exit;
  Number := LongInt(Accum);
  ParseNumber := True;
end;

function BazarHwNumberValid(const Value: string; Maximum: LongInt): Boolean;
var
  Number: LongInt;
begin
  BazarHwNumberValid := ParseNumber(Value, Maximum, Number);
end;

function BazarHwScreenValid(const Value: string): Boolean;
var
  At: SizeInt;
  Width, Height: LongInt;
begin
  BazarHwScreenValid := False;
  At := Pos('x', Value);
  if At <= 1 then
    Exit;
  if not ParseNumber(Copy(Value, 1, At - 1), HwMaxWidth, Width) then
    Exit;
  if not ParseNumber(Copy(Value, At + 1, MaxInt), HwMaxHeight, Height) then
    Exit;
  if (Width < HwMinWidth) or (Height < HwMinHeight) then
    Exit;
  BazarHwScreenValid := True;
end;

function BazarHwPciIdValid(const Value: string): Boolean;
var
  I: LongInt;
begin
  BazarHwPciIdValid := False;
  if Length(Value) <> 13 then
    Exit;
  if Copy(Value, 1, 4) <> 'pci:' then
    Exit;
  if Value[9] <> ':' then
    Exit;
  for I := 5 to 8 do
    if not IsHexDigit(Value[I]) then
      Exit;
  for I := 10 to 13 do
    if not IsHexDigit(Value[I]) then
      Exit;
  BazarHwPciIdValid := True;
end;

end.
