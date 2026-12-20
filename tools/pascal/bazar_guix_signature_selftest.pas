{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест предикатів bazar_guix_signature: шістнадцятковий рядок і
  безпечний підпис. Сам перевірювач підпису не запускається. }
program bazar_guix_signature_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

uses
  SysUtils, bazar_guix_signature;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

begin
  Failures := 0;

  { IsHexText }
  Check(not IsHexText(''), 'порожній рядок не шістнадцятковий');
  Check(IsHexText('abc'), 'нижній регістр - шістнадцятковий');
  Check(IsHexText('ABC'), 'верхній регістр - шістнадцятковий');
  Check(IsHexText('0123456789abcdefABCDEF'), 'усі цифри разом');
  Check(not IsHexText('xyz'), 'літери поза a-f відхиляються');
  Check(not IsHexText('ab c'), 'пробіл відхиляється');
  Check(not IsHexText('ab;c'), 'крапка з комою відхиляється');

  { IsSafeSignatureLabel }
  Check(not IsSafeSignatureLabel(''), 'порожній підпис небезпечний');
  Check(IsSafeSignatureLabel('nix-sig'), 'звичайний підпис безпечний');
  Check(IsSafeSignatureLabel('key-1.example'), 'крапка й дефіс безпечні');
  Check(not IsSafeSignatureLabel('a;b'), 'крапка з комою небезпечна');
  Check(not IsSafeSignatureLabel('a b'), 'пробіл небезпечний');
  Check(not IsSafeSignatureLabel('a' + #9), 'табуляція небезпечна');
  Check(not IsSafeSignatureLabel('a' + #127), 'DEL небезпечний');
  Check(not IsSafeSignatureLabel('a' + #1), 'керуючий байт небезпечний');

  WriteLn('bazar_guix_signature selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
