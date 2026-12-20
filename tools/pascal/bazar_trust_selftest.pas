{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест рівня довіри: факти -> рівень -> рішення. }
program bazar_trust_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
uses SysUtils, bazar_trust;
var Failures: LongInt;
procedure Check(const N: string; Got, Want: LongInt);
begin
  if Got <> Want then begin WriteLn('FAIL: ', N, ': ', Got, ' <> ', Want); Inc(Failures); end
  else WriteLn('PASS: ', N);
end;
begin
  Failures := 0;
  { Факти -> рівень }
  Check('відомий ключ -> довірено', Ord(TrustOf(ssValidKnown)), Ord(tlTrusted));
  Check('чужий ключ -> чужий ключ', Ord(TrustOf(ssValidUnknown)), Ord(tlUnknownKey));
  Check('без підпису -> без підпису', Ord(TrustOf(ssAbsent)), Ord(tlUnsigned));
  Check('хибний підпис -> зіпсовано', Ord(TrustOf(ssInvalid)), Ord(tlBroken));

  { Рішення про встановлення }
  Check('довірено -> ставити можна', Ord(TrustAllowsInstall(tlTrusted)), 1);
  Check('чужий ключ -> без дозволу не можна', Ord(TrustAllowsInstall(tlUnknownKey)), 0);
  Check('без підпису -> без дозволу не можна', Ord(TrustAllowsInstall(tlUnsigned)), 0);
  Check('зіпсовано -> не можна', Ord(TrustAllowsInstall(tlBroken)), 0);

  { Підтвердження }
  Check('без підпису -> питати', Ord(TrustNeedsConfirmation(tlUnsigned)), 1);
  Check('чужий ключ -> питати', Ord(TrustNeedsConfirmation(tlUnknownKey)), 1);
  Check('зіпсовано -> НЕ питати (заборона)', Ord(TrustNeedsConfirmation(tlBroken)), 0);
  Check('довірено -> не питати', Ord(TrustNeedsConfirmation(tlTrusted)), 0);

  if Failures > 0 then begin WriteLn('збоїв: ', Failures); Halt(1); end;
  WriteLn('bazar_trust: усі перевірки пройдено');
end.
