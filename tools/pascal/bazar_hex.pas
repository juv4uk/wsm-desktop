{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Сп╕льн╕ перев╕рки ш╕стнадцяткового тексту.

  Ран╕ше в чотирьох модулях Базара лежали чотири майже однаков╕ цикли
  `for ... if not (S[I] in ['0'..'9','a'..'f'])`. Р╕знилися вони лише
  довжиною й тим, чи приймають велик╕ л╕тери - ╕ саме на ц╕й р╕зниц╕
  легко помилитися.

  Тут одна множина (Pascal `set of Char` - р╕дна для мови р╕ч) ╕ тонк╕
  обгортки над нею. Кожен виклик збер╕га╓ свою перв╕сну строг╕сть:
  `IsHexLower` - лише мал╕, `IsHexAny` - обидва рег╕стри,
  `IsHexLen` - ще й точна довжина. }
unit bazar_hex;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

const
  { Ск╕льки ш╕стнадцяткових символ╕в у в╕дбитку SHA-256. }
  HexDigestLen = 64;

{ Множини цифр. Трима╓мо ╖х константами, щоб перев╕рка була одна. }
const
  HexLower = ['0'..'9', 'a'..'f'];
  HexAny = ['0'..'9', 'a'..'f', 'A'..'F'];

{ Чи це ш╕стнадцятковий текст (непорожн╕й, лише мал╕ л╕тери). }
function IsHexLower(const S: string): Boolean;
{ Те саме, але прийма╓ обидва рег╕стри. }
function IsHexAny(const S: string): Boolean;
{ Непорожн╕й ш╕стнадцятковий текст р╕вно з Len символ╕в. }
function IsHexLen(const S: string; Len: Integer; AllowUpper: Boolean): Boolean;
{ Один символ - ш╕стнадцяткова цифра. }
function IsHexDigit(C: Char; AllowUpper: Boolean): Boolean;

implementation

function IsHexDigit(C: Char; AllowUpper: Boolean): Boolean;
begin
  if AllowUpper then
    Result := C in HexAny
  else
    Result := C in HexLower;
end;

function IsHexLower(const S: string): Boolean;
var
  I: Integer;
begin
  Result := S <> '';
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in HexLower) then
      Exit(False);
end;

function IsHexAny(const S: string): Boolean;
var
  I: Integer;
begin
  Result := S <> '';
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in HexAny) then
      Exit(False);
end;

function IsHexLen(const S: string; Len: Integer; AllowUpper: Boolean): Boolean;
var
  I: Integer;
begin
  Result := Length(S) = Len;
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not IsHexDigit(S[I], AllowUpper) then
      Exit(False);
end;

end.
