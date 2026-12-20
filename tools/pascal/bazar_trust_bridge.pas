{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  М╕ст м╕ж перев╕ркою п╕дпису ╕ р╕внем дов╕ри.

  Розд╕лення навмисне: bazar_guix_signature зна╓ криптограф╕ю, але не
  зна╓ р╕шень; bazar_trust зна╓ р╕шення, але не зна╓ криптограф╕╖. Цей
  модуль переклада╓ одне в одне - ╕ теж без криптограф╕╖, тому його
  можна перев╕рити селфтестом.

  FAIL-CLOSED у кожному переход╕: якщо факт нев╕домий, р╕вень не
  п╕двищу╓ться.
}
{$mode objfpc}{$H-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
unit bazar_trust_bridge;

interface

uses
  bazar_trust;

{ Чи ╓ в narinfo поле п╕дпису взагал╕.

  Перев╕ря╓мо саме початок рядка "Signature:" - поле п╕дпису в narinfo
  завжди з початку рядка. П╕дрядок усередин╕ ╕ншого поля не раху╓мо:
  ╕накше коментар ╕з словом Signature вдав би наявн╕сть п╕дпису. }
function HasSignatureField(const NarInfoText: RawByteString): Boolean;

{ Факти -> стан п╕дпису.

  Verified - результат VerifyGuixNarInfoSignatureWithFingerprint.
  Present  - HasSignatureField.

  Verified без поля Signature - суперечлив╕ факти, тому ssInvalid.
  Лише наявне поле разом з усп╕шною перев╕ркою да╓ ssValidKnown.
  Якщо поле ╓, але перев╕рка не пройшла - ssInvalid: розр╕знити
  "чужий ключ" в╕д "з╕псований п╕дпис" на цьому р╕вн╕ неможливо,
  ╕ вгадувати не будемо. Обидва випадки дають tlBroken, тобто заборону. }
function SignatureStateOf(Verified, Present: Boolean): TSignatureState;

{ Повний перех╕д: текст narinfo + результат перев╕рки -> р╕вень дов╕ри. }
function TrustOfNarInfo(const NarInfoText: RawByteString;
  Verified: Boolean): TTrustLevel;

implementation

function HasSignatureField(const NarInfoText: RawByteString): Boolean;
const
  Field = 'Signature:';
var
  I, J, N: LongInt;
begin
  Result := False;
  N := Length(NarInfoText);
  if N < Length(Field) then
    Exit;
  { Початок тексту або одразу п╕сля переводу рядка. }
  I := 1;
  while I <= N do
  begin
    if (I = 1) or (NarInfoText[I - 1] = #10) then
    begin
      J := 1;
      while (J <= Length(Field)) and (I + J - 1 <= N) and
            (NarInfoText[I + J - 1] = Field[J]) do
        Inc(J);
      if J > Length(Field) then
        Exit(True);
    end;
    Inc(I);
  end;
end;

function SignatureStateOf(Verified, Present: Boolean): TSignatureState;
begin
  if not Present then
  begin
    if Verified then
      Exit(ssInvalid);
    Exit(ssAbsent);
  end;
  if Verified then
    Exit(ssValidKnown);
  Result := ssInvalid;
end;

function TrustOfNarInfo(const NarInfoText: RawByteString;
  Verified: Boolean): TTrustLevel;
begin
  Result := TrustOf(SignatureStateOf(Verified, HasSignatureField(NarInfoText)));
end;

end.
