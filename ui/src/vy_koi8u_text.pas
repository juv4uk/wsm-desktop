{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Спільний тип внутрішнього тексту Вишні.

  TKoi8UText містить готові байти KOI8-U (RFC 2319). KOI8-U однобайтний:
  один байт є однією текстовою позицією, а Length повертає кількість байтів.

  Тип має статичну кодову сторінку CP21866. Зміна мітки через SetCodePage
  завжди виконується з Convert=False: вона НЕ перекодовує дані. Тому
  Koi8UTextFromBytes дозволено викликати лише для байтів, які вже є KOI8-U.
  Перетворення з UTF-8 та інших зовнішніх кодувань належить окремому
  строгому кодеку/адаптеру; не покладайтеся на неявне перетворення FPC RTL.

  Цей юніт не містить таблиці символів, не залежить від SysUtils і придатний
  для спільного використання хостовою Вишнею та ядром.
}
unit vy_koi8u_text;

{$mode objfpc}{$H+}{$codepage UTF8}

interface

const
  Koi8UCodePage = 21866;
  Koi8UMibEnum = 2088;
  Koi8UCharsetName = 'KOI8-U';
  Koi8UMimeName = 'koi8-u';

type
  { Сильний тип: байти KOI8-U, а не UTF-8 або системна кодова сторінка. }
  TKoi8UText = type AnsiString(Koi8UCodePage);

{ Позначає вже закодовані байти як KOI8-U без зміни жодного байта. }
function Koi8UTextFromBytes(const Bytes: RawByteString): TKoi8UText;
{ Повертає ті самі байти без перекодування. Динамічна мітка CP21866 зберігається. }
function Koi8UTextToBytes(const Value: TKoi8UText): RawByteString;
{ Нульовий індекс; False для позиції поза межами, Value тоді дорівнює 0. }
function Koi8UTextByteAt(const Value: TKoi8UText; Index: SizeInt;
  out ByteValue: Byte): Boolean;
{ Додає один байт KOI8-U. }
procedure Koi8UTextAppendByte(var Value: TKoi8UText; ByteValue: Byte);
{ Додає суфікс KOI8-U без перекодування. }
procedure Koi8UTextAppend(var Value: TKoi8UText; const Suffix: TKoi8UText);
{ Порівнює вміст побайтно, незалежно від будь-яких зовнішніх мовних правил. }
function Koi8UTextEqual(const Left, Right: TKoi8UText): Boolean;

implementation

{ Мітка CP21866 виставляється без перетворення байтів. Це потрібне після
  операцій над порожнім рядком і для значень, що прийшли як RawByteString. }
procedure TagAsKoi8U(var Value: TKoi8UText);
var
  Raw: RawByteString;
begin
  Raw := RawByteString(Value);
  SetCodePage(Raw, Koi8UCodePage, False);
  Value := TKoi8UText(Raw);
end;

function Koi8UTextFromBytes(const Bytes: RawByteString): TKoi8UText;
var
  Raw: RawByteString;
begin
  Raw := Bytes;
  SetCodePage(Raw, Koi8UCodePage, False);
  Result := TKoi8UText(Raw);
end;

function Koi8UTextToBytes(const Value: TKoi8UText): RawByteString;
begin
  Result := RawByteString(Value);
end;

function Koi8UTextByteAt(const Value: TKoi8UText; Index: SizeInt;
  out ByteValue: Byte): Boolean;
begin
  ByteValue := 0;
  Result := (Index >= 0) and (Index < Length(Value));
  if Result then
    ByteValue := Ord(Value[Index + 1]);
end;

procedure Koi8UTextAppendByte(var Value: TKoi8UText; ByteValue: Byte);
var
  N: SizeInt;
begin
  N := Length(Value);
  SetLength(Value, N + 1);
  Value[N + 1] := AnsiChar(ByteValue);
  TagAsKoi8U(Value);
end;

procedure Koi8UTextAppend(var Value: TKoi8UText; const Suffix: TKoi8UText);
var
  N, M: SizeInt;
begin
  N := Length(Value);
  M := Length(Suffix);
  if M = 0 then
  begin
    TagAsKoi8U(Value);
    Exit;
  end;
  SetLength(Value, N + M);
  Move(Suffix[1], Value[N + 1], M);
  TagAsKoi8U(Value);
end;

function Koi8UTextEqual(const Left, Right: TKoi8UText): Boolean;
var
  I: SizeInt;
begin
  if Length(Left) <> Length(Right) then
    Exit(False);
  for I := 1 to Length(Left) do
    if Left[I] <> Right[I] then
      Exit(False);
  Result := True;
end;

end.
