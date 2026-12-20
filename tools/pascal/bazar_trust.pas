{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Р╕вень дов╕ри пакета - ЧИСТА функц╕я в╕д факт╕в, як╕ вже в╕дом╕.

  Н╕ криптограф╕╖, н╕ читання файл╕в, н╕ UI. Модуль лише перетворю╓
  наб╕р факт╕в на р╕вень дов╕ри й причину. Це дозволя╓ перев╕рити
  лог╕ку селфтестом, не маючи н╕ ключ╕в, н╕ п╕дписаних narinfo.

  Принцип fail-closed: нев╕домий стан - не "дов╕рений", а найнижчий
  р╕вень. Краще чесно сказати "не знаю", н╕ж показати зелене.
}
{$mode objfpc}{$H-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
unit bazar_trust;

interface

type
  { Що нам в╕домо про п╕дпис пакета. }
  TSignatureState = (
    ssAbsent,        { п╕дпису нема╓ }
    ssInvalid,       { п╕дпис ╓, але не сходиться }
    ssValidUnknown,  { п╕дпис сходиться, ключ не з нашого набору }
    ssValidKnown     { п╕дпис сходиться, ключ в╕домий }
  );

  TTrustLevel = (
    tlBroken,     { п╕дпис ╓, але хибний - найг╕рше }
    tlUnsigned,   { без п╕дпису }
    tlUnknownKey, { п╕дписано нев╕домим ключем }
    tlTrusted     { п╕дписано в╕домим ключем }
  );

const
  TrustLevelName: array[TTrustLevel] of string[15] = (
    'з╕псовано', 'без п╕дпису', 'чужий ключ', 'дов╕рено'
  );

{ Р╕вень дов╕ри з╕ стану п╕дпису. }
function TrustOf(Signature: TSignatureState): TTrustLevel;

{ Чи можна ставити пакет без окремого дозволу. }
function TrustAllowsInstall(Level: TTrustLevel): Boolean;

{ Чи потр╕бне явне п╕дтвердження людини. }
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
    { Нев╕домий стан - fail-closed: не дов╕ря╓мо. }
    Result := tlBroken;
  end;
end;

function TrustAllowsInstall(Level: TTrustLevel): Boolean;
begin
  Result := Level = tlTrusted;
end;

function TrustNeedsConfirmation(Level: TTrustLevel): Boolean;
begin
  { Без п╕дпису або з чужим ключем - можна, але з питанням.
    З╕псований п╕дпис не пита╓: в╕н забороня╓. }
  Result := (Level = tlUnsigned) or (Level = tlUnknownKey);
end;

end.
