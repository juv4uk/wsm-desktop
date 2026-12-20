{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест мосту: текст narinfo + результат перев╕рки -> р╕вень дов╕ри. }
program bazar_trust_bridge_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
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
  { Слово Signature усередин╕ ╕ншого поля не ма╓ вводити в оману. }
  Trick   = 'StorePath: /bazar/Signature: fake'#10'URL: nar/abc';
  SigFirst = 'Signature: 1;key:BBBB'#10'StorePath: /bazar/x';
begin
  Failures := 0;

  Check('поле п╕дпису ╓', Ord(HasSignatureField(WithSig)), 1);
  Check('поля п╕дпису нема╓', Ord(HasSignatureField(NoSig)), 0);
  Check('Signature усередин╕ поля - не п╕дпис', Ord(HasSignatureField(Trick)), 0);
  Check('п╕дпис першим рядком', Ord(HasSignatureField(SigFirst)), 1);
  Check('порожн╕й текст', Ord(HasSignatureField('')), 0);

  Check('перев╕рено -> в╕домий ключ',
    Ord(SignatureStateOf(True, True)), Ord(ssValidKnown));
  Check('не перев╕рено, п╕дпис ╓ -> хибний',
    Ord(SignatureStateOf(False, True)), Ord(ssInvalid));
  Check('не перев╕рено, п╕дпису нема╓ -> в╕дсутн╕й',
    Ord(SignatureStateOf(False, False)), Ord(ssAbsent));

  Check('п╕дписано й перев╕рено -> дов╕рено',
    Ord(TrustOfNarInfo(WithSig, True)), Ord(tlTrusted));
  Check('п╕дпис ╓, не сходиться -> з╕псовано',
    Ord(TrustOfNarInfo(WithSig, False)), Ord(tlBroken));
  Check('без п╕дпису -> без п╕дпису',
    Ord(TrustOfNarInfo(NoSig, False)), Ord(tlUnsigned));
  Check('Verified без поля Signature -> суперечливий стан',
    Ord(SignatureStateOf(True, False)), Ord(ssInvalid));
  Check('без п╕дпису й суперечлива перев╕рка -> з╕псовано',
    Ord(TrustOfNarInfo(NoSig, True)), Ord(tlBroken));
  Check('суперечлив╕ факти не дозволяють встановлення',
    Ord(TrustAllowsInstall(TrustOfNarInfo(NoSig, True))), 0);
  Check('хитрий текст -> без п╕дпису',
    Ord(TrustOfNarInfo(Trick, False)), Ord(tlUnsigned));

  if Failures > 0 then begin WriteLn('збо╖в: ', Failures); Halt(1); end;
  WriteLn('bazar_trust_bridge: ус╕ перев╕рки пройдено');
end.
