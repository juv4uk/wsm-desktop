{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Спільні перевірки шістнадцяткового тексту.

  Раніше в чотирьох модулях Базара лежали чотири майже однакові цикли
  `for ... if not (S[I] in ['0'..'9','a'..'f'])`. Різнилися вони лише
  довжиною й тим, чи приймають великі літери - і саме на цій різниці
  легко помилитися.

  Тут одна множина (Pascal `set of Char` - рідна для мови річ) і тонкі
  обгортки над нею. Кожен виклик зберігає свою первісну строгість:
  `IsHexLower` - лише малі, `IsHexAny` - обидва регістри,
  `IsHexLen` - ще й точна довжина. }
unit bazar_hex;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  { Скільки шістнадцяткових символів у відбитку SHA-256. }
  HexDigestLen = 64;

{ Множини цифр. Тримаємо їх константами, щоб перевірка була одна. }
const
  HexLower = ['0'..'9', 'a'..'f'];
  HexAny = ['0'..'9', 'a'..'f', 'A'..'F'];

{ Чи це шістнадцятковий текст (непорожній, лише малі літери). }
function IsHexLower(const S: string): Boolean;
{ Те саме, але приймає обидва регістри. }
function IsHexAny(const S: string): Boolean;
{ Непорожній шістнадцятковий текст рівно з Len символів. }
function IsHexLen(const S: string; Len: LongInt; AllowUpper: Boolean): Boolean;
{ Один символ - шістнадцяткова цифра. }
function IsHexDigit(C: Char; AllowUpper: Boolean): Boolean;

implementation

function IsHexDigit(C: Char; AllowUpper: Boolean): Boolean;
begin
  if AllowUpper then
    IsHexDigit := C in HexAny
  else
    IsHexDigit := C in HexLower;
end;

function IsHexLower(const S: string): Boolean;
var
  I: LongInt;
begin
  IsHexLower := S <> '';
  if not IsHexLower then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in HexLower) then
      begin IsHexLower := False; Exit; end;
end;

function IsHexAny(const S: string): Boolean;
var
  I: LongInt;
begin
  IsHexAny := S <> '';
  if not IsHexAny then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in HexAny) then
      begin IsHexAny := False; Exit; end;
end;

function IsHexLen(const S: string; Len: LongInt; AllowUpper: Boolean): Boolean;
var
  I: LongInt;
begin
  IsHexLen := Length(S) = Len;
  if not IsHexLen then
    Exit;
  for I := 1 to Length(S) do
    if not IsHexDigit(S[I], AllowUpper) then
      begin IsHexLen := False; Exit; end;
end;

end.
