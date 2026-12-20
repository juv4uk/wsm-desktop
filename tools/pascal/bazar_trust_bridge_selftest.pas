{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест мосту: текст narinfo + результат перевірки -> рівень довіри. }
program bazar_trust_bridge_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
uses SysUtils, bazar_trust, bazar_trust_bridge;
var Failures: LongInt;
procedure Check(const N: string; Got, Want: LongInt);
begin
  if Got <> Want then begin WriteLn('FAIL: ', N, ': ', Got, ' <> ', Want); Inc(Failures); end
  else WriteLn('PASS: ', N);
end;
const
  WithSig = 'StorePath: /bazar/abc'#10'Signature: 1;key:AAAA'#10'URL: nar/abc';
  NoSig   = 'StorePath: /bazar/abc'#10'URL: nar/abc'#10'FileSize: 12';
  { Слово Signature усередині іншого поля не має вводити в оману. }
  Trick   = 'StorePath: /bazar/Signature: fake'#10'URL: nar/abc';
  SigFirst = 'Signature: 1;key:BBBB'#10'StorePath: /bazar/x';
begin
  Failures := 0;

  Check('поле підпису є', Ord(HasSignatureField(WithSig)), 1);
  Check('поля підпису немає', Ord(HasSignatureField(NoSig)), 0);
  Check('Signature усередині поля - не підпис', Ord(HasSignatureField(Trick)), 0);
  Check('підпис першим рядком', Ord(HasSignatureField(SigFirst)), 1);
  Check('порожній текст', Ord(HasSignatureField('')), 0);

  Check('перевірено -> відомий ключ',
    Ord(SignatureStateOf(True, True)), Ord(ssValidKnown));
  Check('не перевірено, підпис є -> хибний',
    Ord(SignatureStateOf(False, True)), Ord(ssInvalid));
  Check('не перевірено, підпису немає -> відсутній',
    Ord(SignatureStateOf(False, False)), Ord(ssAbsent));

  Check('підписано й перевірено -> довірено',
    Ord(TrustOfNarInfo(WithSig, True)), Ord(tlTrusted));
  Check('підпис є, не сходиться -> зіпсовано',
    Ord(TrustOfNarInfo(WithSig, False)), Ord(tlBroken));
  Check('без підпису -> без підпису',
    Ord(TrustOfNarInfo(NoSig, False)), Ord(tlUnsigned));
  Check('Verified без поля Signature -> суперечливий стан',
    Ord(SignatureStateOf(True, False)), Ord(ssInvalid));
  Check('без підпису й суперечлива перевірка -> зіпсовано',
    Ord(TrustOfNarInfo(NoSig, True)), Ord(tlBroken));
  Check('суперечливі факти не дозволяють встановлення',
    Ord(TrustAllowsInstall(TrustOfNarInfo(NoSig, True))), 0);
  Check('хитрий текст -> без підпису',
    Ord(TrustOfNarInfo(Trick, False)), Ord(tlUnsigned));

  if Failures > 0 then begin WriteLn('збоїв: ', Failures); Halt(1); end;
  WriteLn('bazar_trust_bridge: усі перевірки пройдено');
end.
