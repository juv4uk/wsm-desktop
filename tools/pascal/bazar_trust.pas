{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Рівень довіри пакета - ЧИСТА функція від фактів, які вже відомі.

  Ні криптографії, ні читання файлів, ні UI. Модуль лише перетворює
  набір фактів на рівень довіри й причину. Це дозволяє перевірити
  логіку селфтестом, не маючи ні ключів, ні підписаних narinfo.

  Принцип fail-closed: невідомий стан - не "довірений", а найнижчий
  рівень. Краще чесно сказати "не знаю", ніж показати зелене.
}
{$mode fpc}{$modeswitch out}{$modeswitch result}{$H-}{$CODEPAGE UTF8}
unit bazar_trust;

interface

type
  { Що нам відомо про підпис пакета. }
  TSignatureState = (
    ssAbsent,        { підпису немає }
    ssInvalid,       { підпис є, але не сходиться }
    ssValidUnknown,  { підпис сходиться, ключ не з нашого набору }
    ssValidKnown     { підпис сходиться, ключ відомий }
  );

  TTrustLevel = (
    tlBroken,     { підпис є, але хибний - найгірше }
    tlUnsigned,   { без підпису }
    tlUnknownKey, { підписано невідомим ключем }
    tlTrusted     { підписано відомим ключем }
  );

const
  { Типізацію string[15] знято: FPC з ⟨$CODEPAGE UTF8⟩ не кладе
    Unicode-літерал у ShortString на етапі компіляції, а в UTF-8
    найдовша назва ("без підпису") вже не вкладається в 15 байтів.
    Юніт у режимі ⟨$H-⟩, тому явно AnsiString, а не string. }
  TrustLevelName: array[TTrustLevel] of AnsiString = (
    'зіпсовано', 'без підпису', 'чужий ключ', 'довірено'
  );

{ Рівень довіри зі стану підпису. }
function TrustOf(Signature: TSignatureState): TTrustLevel;

{ Чи можна ставити пакет без окремого дозволу. }
function TrustAllowsInstall(Level: TTrustLevel): Boolean;

{ Чи потрібне явне підтвердження людини. }
function TrustNeedsConfirmation(Level: TTrustLevel): Boolean;

implementation

function TrustOf(Signature: TSignatureState): TTrustLevel;
begin
  case Signature of
    ssValidKnown:    Result := tlTrusted;
    ssValidUnknown:  Result := tlUnknownKey;
    ssAbsent:        Result := tlUnsigned;
    ssInvalid:       Result := tlBroken;
  else
    { Невідомий стан - fail-closed: не довіряємо. }
    Result := tlBroken;
  end;
end;

function TrustAllowsInstall(Level: TTrustLevel): Boolean;
begin
  Result := Level = tlTrusted;
end;

function TrustNeedsConfirmation(Level: TTrustLevel): Boolean;
begin
  { Без підпису або з чужим ключем - можна, але з питанням.
    Зіпсований підпис не питає: він забороняє. }
  Result := (Level = tlUnsigned) or (Level = tlUnknownKey);
end;

end.
