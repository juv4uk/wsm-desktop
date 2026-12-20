{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Неволодіючий байтовий зріз внутрішнього тексту Вишні.

  KOI8-U - однобайтове кодування: один байт є однією текстовою позицією.
  TKoi8UText описує вже закодований буфер KOI8-U; він НЕ володіє пам'яттю,
  не копіює і не перекодовує байтів. Data має залишатися чинним протягом
  усього життя зрізу. ByteLength - кількість байтів/позицій; індекси API
  нульові.

  Такий запис придатний для хостової Вишні та freestanding-ядра: немає
  керованих рядків, динамічної пам'яті, SysUtils, класів, винятків чи
  залежності від RTL. Буфер виділяє і звільняє його власник.

  Ідентичність профілю та його зовнішні назви визначає wsm_text_profile.
  Таблиця Unicode<->KOI8-U та адаптери зовнішніх UTF-8 форматів живуть
  окремо; цей зріз працює тільки з байтами й не створює власної таблиці.
}
unit vy_koi8u_text;

{$mode objfpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

interface

type
  TKoi8UText = record
    Data: PByte;
    ByteLength: SizeInt;
    Capacity: SizeInt;
  end;

{ Створює зріз над наявним буфером. False для некоректних меж/вказівника;
  у разі відмови Value скидається в порожній безпечний стан. }
function Koi8UTextInit(out Value: TKoi8UText; Buffer: PByte;
  ByteLength, Capacity: SizeInt): Boolean;
{ Скидає логічну довжину, не звільняючи буфер. }
procedure Koi8UTextClear(var Value: TKoi8UText);
{ Читає байт за нульовим індексом. При відмові ByteValue = 0. }
function Koi8UTextByteAt(const Value: TKoi8UText; Index: SizeInt;
  out ByteValue: Byte): Boolean;
{ Додає один байт, якщо вистачає місткості. False - стан не змінено. }
function Koi8UTextAppendByte(var Value: TKoi8UText;
  ByteValue: Byte): Boolean;
{ Додає байти іншого зрізу. Move допускає перекриття джерела й приймача. }
function Koi8UTextAppend(var Value: TKoi8UText;
  const Suffix: TKoi8UText): Boolean;
{ Побайтне порівняння двох зрізів. Некоректний зріз не дорівнює жодному. }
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
