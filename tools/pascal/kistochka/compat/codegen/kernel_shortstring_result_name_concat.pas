{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Ім'я власного результату-ShortString (`F` у тілі function F: ShortString) як
  операнд конкатенації: `F := Chr(...) + F`, `F := F + C`, `F := F + '...'`.

  Стіна: kernel/src/wsm.kernel_hw.pas:250 (WsmHwDecName) -
  `WsmHwDecName := Chr(Ord('0') + N mod 10) + WsmHwDecName;` давав
  ceTypeMismatch, хоч FPC друкує число. EmitStringOperandAddress бачив
  ByRefCallResultDesc >= 0 (CalledRoutine знаходить поточну рутину на ім'я) і
  йшов гілкою «виклик без дужок», а Expression на ShortString-результаті
  відмовляв. FindSymbol же знає це ім'я як місце за прихованим вказівником.

  Що перевіряється:

  - `Chr(...) + F` у циклі - як WsmHwDecName;
  - `F + Chr(...)` і `F + C` (символ-змінна), `F + 'літерал'`;
  - читання результату в тілі: `S := F`, `Length(F)`, `WriteLn(F)`;
  - усе порівнюється з FPC побайтно (stdout і код виходу). }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_shortstring_result_name_concat;

function DecName(N: LongWord): ShortString;
begin
  if N = 0 then Exit('0');
  DecName := '';
  while N > 0 do
  begin
    DecName := Chr(Ord('0') + N mod 10) + DecName;
    N := N div 10;
  end;
end;

function Twice(Ch: Char): ShortString;
begin
  Twice := '';
  Twice := Twice + Ch;
  Twice := Ch + Twice;
end;

function AppendLit: ShortString;
begin
  AppendLit := 'a';
  AppendLit := AppendLit + 'bc';
end;

function WithRead(N: LongWord): ShortString;
var
  S: ShortString;
begin
  WithRead := 'xy';
  S := WithRead;
  WriteLn(Length(WithRead));
  WriteLn(WithRead);
  WithRead := S + '!';
end;

var
  S: ShortString;
begin
  WriteLn(DecName(0));
  WriteLn(DecName(7));
  WriteLn(DecName(42));
  WriteLn(DecName(4294967295));
  WriteLn(Twice('Z'));
  WriteLn(AppendLit);
  S := DecName(123);
  WriteLn(Length(S));
  WriteLn(S);
  WriteLn(WithRead(5));
end.
