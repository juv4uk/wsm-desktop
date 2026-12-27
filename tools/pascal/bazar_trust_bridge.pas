{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Міст між перевіркою підпису і рівнем довіри.

  Розділення навмисне: bazar_guix_signature знає криптографію, але не
  знає рішень; bazar_trust знає рішення, але не знає криптографії. Цей
  модуль перекладає одне в одне - і теж без криптографії, тому його
  можна перевірити селфтестом.

  FAIL-CLOSED у кожному переході: якщо факт невідомий, рівень не
  підвищується.
}
{$mode fpc}{$H-}{$CODEPAGE UTF8}
unit bazar_trust_bridge;

interface

uses
  bazar_trust;

{ Чи є в narinfo поле підпису взагалі.

  Перевіряємо саме початок рядка "Signature:" - поле підпису в narinfo
  завжди з початку рядка. Підрядок усередині іншого поля не рахуємо:
  інакше коментар із словом Signature вдав би наявність підпису. }
function HasSignatureField(const NarInfoText: RawByteString): Boolean;

{ Факти -> стан підпису.

  Verified - результат VerifyGuixNarInfoSignatureWithFingerprint.
  Present  - HasSignatureField.

  Verified без поля Signature - суперечливі факти, тому ssInvalid.
  Лише наявне поле разом з успішною перевіркою дає ssValidKnown.
  Якщо поле є, але перевірка не пройшла - ssInvalid: розрізнити
  "чужий ключ" від "зіпсований підпис" на цьому рівні неможливо,
  і вгадувати не будемо. Обидва випадки дають tlBroken, тобто заборону. }
function SignatureStateOf(Verified, Present: Boolean): TSignatureState;

{ Повний перехід: текст narinfo + результат перевірки -> рівень довіри. }
function TrustOfNarInfo(const NarInfoText: RawByteString;
  Verified: Boolean): TTrustLevel;

implementation

function HasSignatureField(const NarInfoText: RawByteString): Boolean;
const
  Field = 'Signature:';
var
  I, J, N: LongInt;
begin
  HasSignatureField := False;
  N := Length(NarInfoText);
  if N < Length(Field) then
    Exit;
  { Початок тексту або одразу після переводу рядка. }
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
        begin HasSignatureField := True; Exit; end;
    end;
    Inc(I);
  end;
end;

function SignatureStateOf(Verified, Present: Boolean): TSignatureState;
begin
  if not Present then
  begin
    if Verified then
      begin SignatureStateOf := ssInvalid; Exit; end;
    SignatureStateOf := ssAbsent; Exit;
  end;
  if Verified then
    begin SignatureStateOf := ssValidKnown; Exit; end;
  SignatureStateOf := ssInvalid;
end;

function TrustOfNarInfo(const NarInfoText: RawByteString;
  Verified: Boolean): TTrustLevel;
begin
  TrustOfNarInfo := TrustOf(SignatureStateOf(Verified, HasSignatureField(NarInfoText)));
end;

end.
