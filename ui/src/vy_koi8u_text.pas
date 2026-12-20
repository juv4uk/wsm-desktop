{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Неволод╕ючий байтовий зр╕з внутр╕шнього тексту Вишн╕.

  KOI8-U - однобайтове кодування: один байт ╓ одн╕╓ю текстовою позиц╕╓ю.
  TKoi8UText опису╓ вже закодований буфер KOI8-U; в╕н НЕ волод╕╓ пам'яттю,
  не коп╕ю╓ ╕ не перекодову╓ байт╕в. Data ма╓ залишатися чинним протягом
  усього життя зр╕зу. ByteLength - к╕льк╕сть байт╕в/позиц╕й; ╕ндекси API
  нульов╕.

  Такий запис придатний для хостово╖ Вишн╕ та freestanding-ядра: нема╓
  керованих рядк╕в, динам╕чно╖ пам'ят╕, SysUtils, клас╕в, винятк╕в чи
  залежност╕ в╕д RTL. Буфер вид╕ля╓ ╕ зв╕льня╓ його власник.

  ╤дентичн╕сть проф╕лю та його зовн╕шн╕ назви визнача╓ wsm_text_profile.
  Таблиця Unicode<->KOI8-U та адаптери зовн╕шн╕х UTF-8 формат╕в живуть
  окремо; цей зр╕з працю╓ т╕льки з байтами й не створю╓ власно╖ таблиц╕.
}
unit vy_koi8u_text;

{$mode objfpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

type
  TKoi8UText = record
    Data: PByte;
    ByteLength: SizeInt;
    Capacity: SizeInt;
  end;

{ Створю╓ зр╕з над наявним буфером. False для некоректних меж/вказ╕вника;
  у раз╕ в╕дмови Value скида╓ться в порожн╕й безпечний стан. }
function Koi8UTextInit(out Value: TKoi8UText; Buffer: PByte;
  ByteLength, Capacity: SizeInt): Boolean;
{ Скида╓ лог╕чну довжину, не зв╕льняючи буфер. }
procedure Koi8UTextClear(var Value: TKoi8UText);
{ Чита╓ байт за нульовим ╕ндексом. При в╕дмов╕ ByteValue = 0. }
function Koi8UTextByteAt(const Value: TKoi8UText; Index: SizeInt;
  out ByteValue: Byte): Boolean;
{ Дода╓ один байт, якщо вистача╓ м╕сткост╕. False - стан не зм╕нено. }
function Koi8UTextAppendByte(var Value: TKoi8UText;
  ByteValue: Byte): Boolean;
{ Дода╓ байти ╕ншого зр╕зу. Move допуска╓ перекриття джерела й приймача. }
function Koi8UTextAppend(var Value: TKoi8UText;
  const Suffix: TKoi8UText): Boolean;
{ Побайтне пор╕вняння двох зр╕з╕в. Некоректний зр╕з не дор╕вню╓ жодному. }
function Koi8UTextEqual(const Left, Right: TKoi8UText): Boolean;

implementation

function Koi8UTextValid(const Value: TKoi8UText): Boolean;
begin
  Result := (Value.ByteLength >= 0) and
    (Value.Capacity >= Value.ByteLength) and
    (Value.Capacity >= 0) and
    ((Value.Capacity = 0) or (Value.Data <> nil));
end;

function Koi8UTextInit(out Value: TKoi8UText; Buffer: PByte;
  ByteLength, Capacity: SizeInt): Boolean;
begin
  Value.Data := nil;
  Value.ByteLength := 0;
  Value.Capacity := 0;
  Result := False;
  if (ByteLength < 0) or (Capacity < 0) or
     (ByteLength > Capacity) or ((Capacity > 0) and (Buffer = nil)) then
    Exit;
  Value.Data := Buffer;
  Value.ByteLength := ByteLength;
  Value.Capacity := Capacity;
  Result := True;
end;

procedure Koi8UTextClear(var Value: TKoi8UText);
begin
  Value.ByteLength := 0;
end;

function Koi8UTextByteAt(const Value: TKoi8UText; Index: SizeInt;
  out ByteValue: Byte): Boolean;
begin
  ByteValue := 0;
  Result := Koi8UTextValid(Value) and
    (Index >= 0) and (Index < Value.ByteLength);
  if Result then
    ByteValue := Value.Data[Index];
end;

function Koi8UTextAppendByte(var Value: TKoi8UText;
  ByteValue: Byte): Boolean;
begin
  Result := False;
  if not Koi8UTextValid(Value) then
    Exit;
  if Value.ByteLength >= Value.Capacity then
    Exit;
  Value.Data[Value.ByteLength] := ByteValue;
  Inc(Value.ByteLength);
  Result := True;
end;

function Koi8UTextAppend(var Value: TKoi8UText;
  const Suffix: TKoi8UText): Boolean;
var
  OldLength: SizeInt;
begin
  Result := False;
  if (not Koi8UTextValid(Value)) or (not Koi8UTextValid(Suffix)) then
    Exit;
  if Suffix.ByteLength = 0 then
    Exit(True);
  if (Value.ByteLength > Value.Capacity - Suffix.ByteLength) or
     (Suffix.Data = nil) or (Value.Data = nil) then
    Exit;
  OldLength := Value.ByteLength;
  Move(Suffix.Data^, Value.Data[OldLength], Suffix.ByteLength);
  Value.ByteLength := OldLength + Suffix.ByteLength;
  Result := True;
end;

function Koi8UTextEqual(const Left, Right: TKoi8UText): Boolean;
var
  I: SizeInt;
begin
  Result := False;
  if (not Koi8UTextValid(Left)) or (not Koi8UTextValid(Right)) then
    Exit;
  if Left.ByteLength <> Right.ByteLength then
    Exit;
  for I := 0 to Left.ByteLength - 1 do
    if Left.Data[I] <> Right.Data[I] then
      Exit;
  Result := True;
end;

end.
