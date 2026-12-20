{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест р╕вня дов╕ри: факти -> р╕вень -> р╕шення. }
program bazar_trust_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
uses SysUtils, bazar_trust;
var Failures: LongInt;
procedure Check(const N: string; Got, Want: LongInt);
begin
  if Got <> Want then begin WriteLn('FAIL: ', N, ': ', Got, ' <> ', Want); Inc(Failures); end
  else WriteLn('PASS: ', N);
end;
begin
  Failures := 0;
  { Факти -> р╕вень }
  Check('в╕домий ключ -> дов╕рено', Ord(TrustOf(ssValidKnown)), Ord(tlTrusted));
  Check('чужий ключ -> чужий ключ', Ord(TrustOf(ssValidUnknown)), Ord(tlUnknownKey));
  Check('без п╕дпису -> без п╕дпису', Ord(TrustOf(ssAbsent)), Ord(tlUnsigned));
  Check('хибний п╕дпис -> з╕псовано', Ord(TrustOf(ssInvalid)), Ord(tlBroken));

  { Р╕шення про встановлення }
  Check('дов╕рено -> ставити можна', Ord(TrustAllowsInstall(tlTrusted)), 1);
  Check('чужий ключ -> без дозволу не можна', Ord(TrustAllowsInstall(tlUnknownKey)), 0);
  Check('без п╕дпису -> без дозволу не можна', Ord(TrustAllowsInstall(tlUnsigned)), 0);
  Check('з╕псовано -> не можна', Ord(TrustAllowsInstall(tlBroken)), 0);

  { П╕дтвердження }
  Check('без п╕дпису -> питати', Ord(TrustNeedsConfirmation(tlUnsigned)), 1);
  Check('чужий ключ -> питати', Ord(TrustNeedsConfirmation(tlUnknownKey)), 1);
  Check('з╕псовано -> НЕ питати (заборона)', Ord(TrustNeedsConfirmation(tlBroken)), 0);
  Check('дов╕рено -> не питати', Ord(TrustNeedsConfirmation(tlTrusted)), 0);

  if Failures > 0 then begin WriteLn('збо╖в: ', Failures); Halt(1); end;
  WriteLn('bazar_trust: ус╕ перев╕рки пройдено');
end.
