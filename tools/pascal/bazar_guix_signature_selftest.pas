{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест предикат╕в bazar_guix_signature: ш╕стнадцятковий рядок ╕
  безпечний п╕дпис. Сам перев╕рювач п╕дпису не запуска╓ться. }
program bazar_guix_signature_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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
  Check(not IsHexText(''), 'порожн╕й рядок не ш╕стнадцятковий');
  Check(IsHexText('abc'), 'нижн╕й рег╕стр - ш╕стнадцятковий');
  Check(IsHexText('ABC'), 'верхн╕й рег╕стр - ш╕стнадцятковий');
  Check(IsHexText('0123456789abcdefABCDEF'), 'ус╕ цифри разом');
  Check(not IsHexText('xyz'), 'л╕тери поза a-f в╕дхиляються');
  Check(not IsHexText('ab c'), 'проб╕л в╕дхиля╓ться');
  Check(not IsHexText('ab;c'), 'крапка з комою в╕дхиля╓ться');

  { IsSafeSignatureLabel }
  Check(not IsSafeSignatureLabel(''), 'порожн╕й п╕дпис небезпечний');
  Check(IsSafeSignatureLabel('nix-sig'), 'звичайний п╕дпис безпечний');
  Check(IsSafeSignatureLabel('key-1.example'), 'крапка й деф╕с безпечн╕');
  Check(not IsSafeSignatureLabel('a;b'), 'крапка з комою небезпечна');
  Check(not IsSafeSignatureLabel('a b'), 'проб╕л небезпечний');
  Check(not IsSafeSignatureLabel('a' + #9), 'табуляц╕я небезпечна');
  Check(not IsSafeSignatureLabel('a' + #127), 'DEL небезпечний');
  Check(not IsSafeSignatureLabel('a' + #1), 'керуючий байт небезпечний');

  WriteLn('bazar_guix_signature selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
