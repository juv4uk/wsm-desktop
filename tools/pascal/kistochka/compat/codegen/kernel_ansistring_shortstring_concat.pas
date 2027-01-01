{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ AnsiString + ShortString-значення в конкатенації режиму H+.

  Стіна: ui/src/vy_disk_view.pas:374 -
  `Result := Result + Hex(B, 2) + ' '` давав ceTypeMismatch, хоч FPC друкує
  рядок. AnsiString-гілка `+` брала лише AnsiString і Char, а ShortString-
  значення (результат функції, змінна, поле запису) лишалося поза нею;
  AnsiOperandDesc для вкладеного `S + Hex(..)` теж віддавав -1, тож
  тридоданковий ланцюг не потрапляв у жодну гілку.

  Що перевіряється (усе побайтово проти FPC, stdout і код виходу):

  - ланцюг як у стіні: `S + Hex(B, 2) + ' '` у циклі;
  - AnsiString + ShortString-змінна, ShortString-змінна + AnsiString;
  - AnsiString + поле запису string[16];
  - літерал + виклик, що повертає string[31];
  - довгий ланцюг із різних операндів;
  - сторож: `ShortString + Char` і `ShortString + ShortString` у H+ лишаються
    ShortString (обрізання до 255), а `ShortString + 'літерал'` - AnsiString
    (201 знак), як у FPC. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_ansistring_shortstring_concat;

type
  TNum = string[31];
  TDev = record
    Model: string[16];
  end;

function Hex(V: LongInt; Digits: LongInt): TNum;
var
  I, N: LongInt;
  Digit: Char;
begin
  Result := '';
  for I := Digits - 1 downto 0 do
  begin
    N := (V shr (4 * I)) and 15;
    if N < 10 then
      Digit := Chr(Ord('0') + N)
    else
      Digit := Chr(Ord('A') + N - 10);
    Result := Result + Digit;
  end;
end;

function LongSh(N: LongInt): ShortString;
var
  I: LongInt;
begin
  Result := '';
  for I := 1 to N do
    Result := Result + 'x';
end;

var
  S: string;
  Sh: ShortString;
  C: Char;
  R: TDev;
  B: LongInt;

begin
  S := 'B:';
  for B := 1 to 3 do
    S := S + Hex(B, 2) + ' ';
  WriteLn('[', S, '] ', Length(S));

  Sh := 'ab';
  C := 'c';
  R.Model := 'NVMe';

  S := 'x';
  S := S + Sh;
  WriteLn('[', S, '] ', Length(S));

  S := 'x';
  S := Sh + S;
  WriteLn('[', S, '] ', Length(S));

  S := 'dev:';
  S := S + R.Model;
  WriteLn('[', S, '] ', Length(S));

  S := 'pre' + Hex(15, 2);
  WriteLn('[', S, '] ', Length(S));

  S := 'q';
  S := S + Hex(1, 1) + '-' + Sh + C;
  WriteLn('[', S, '] ', Length(S));

  { Сторож: у H+ FPC не робить AnsiString із ShortString + Char і
    ShortString + ShortString, а от ShortString + літерал - робить. }
  Sh := LongSh(200);
  S := Sh + C;
  WriteLn('short+char=', Length(S));
  S := Sh + Sh;
  WriteLn('short+short=', Length(S));
  S := Sh + 'y';
  WriteLn('short+lit=', Length(S));

  WriteLn('ok');
end.
