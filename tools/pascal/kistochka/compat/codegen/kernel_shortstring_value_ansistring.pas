{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ShortString-значення без місця в пам'яті в AnsiString-приймач у режимі H+.

  Стіна: kernel/src/wsm.kernel_heci.pas:126 -
  `Text := WsmHwDecName(Version.Major) + '.' + WsmHwDecName(Version.Minor) + ...`
  давав ceTypeMismatch, хоч FPC перетворює ShortString у AnsiString неявно.
  AnsiOperandDesc для виклику, що повертає ShortString, віддає -1 (результат
  приходить прихованим вказівником, ResultByRef), а для конкатенації
  ShortString-значень бере лише H+-гілку з AnsiString-операндом. Тож у
  ExpressionForDesc гілка `D2 >= 0 and ShortStr` не спрацьовувала.

  Що перевіряється:

  - результат функції, що повертає ShortString (`S := DecName(205)`);
  - конкатенація ShortString-змінної з Char з обох боків, з літералом і з
    іншою ShortString;
  - ланцюг, як у стіні: виклик + '.' + виклик, поле запису + '.' + виклик;
  - Char + Char лишається AnsiString-гілкою (HexNibble + HexNibble) - це
    сторож проти того, щоб нова гілка перехопила чужий шлях;
  - присвоєння в ShortString-приймач (`T := Sh + C`) не зламалося;
  - довжини й байти збігаються з FPC побайтово (stdout і код виходу).

  Межа: `S := S + DecName(9)` (AnsiString + ShortString-значення) на момент
  цієї фікстури була окремою стіною H+-конкатенації; тепер її закриває
  kernel_ansistring_shortstring_concat.pas. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_shortstring_value_ansistring;

type
  TDev = record
    Model: string[16];
  end;

function DecName(N: LongWord): ShortString;
begin
  Result := '';
  if N = 0 then
    Result := '0'
  else
    while N > 0 do
    begin
      Result := Chr(Ord('0') + N mod 10) + Result;
      N := N div 10;
    end;
end;

function HexNibble(V: LongInt): Char;
begin
  if V < 10 then
    Result := Chr(Ord('0') + V)
  else
    Result := Chr(Ord('a') + V - 10);
end;

var
  S: string;
  Sh, T: ShortString;
  C: Char;
  R: TDev;

begin
  Sh := 'ab';
  C := 'c';
  R.Model := 'NVMe';

  S := DecName(205);
  WriteLn('[', S, '] ', Length(S));

  S := Sh + C;
  WriteLn('[', S, '] ', Length(S));

  S := C + Sh;
  WriteLn('[', S, '] ', Length(S));

  S := Sh + Sh;
  WriteLn('[', S, '] ', Length(S));

  S := Sh + 'x';
  WriteLn('[', S, '] ', Length(S));

  S := DecName(7) + '.' + DecName(42);
  WriteLn('[', S, '] ', Length(S));

  S := R.Model + '.' + DecName(0);
  WriteLn('[', S, '] ', Length(S));

  S := Sh + '.' + HexNibble(10);
  WriteLn('[', S, '] ', Length(S));

  S := HexNibble(11) + HexNibble(2);
  WriteLn('[', S, '] ', Length(S));

  T := Sh + C;
  WriteLn('[', T, '] ', Length(T));

  WriteLn('ok');
end.
