{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Конкатенація AnsiString у модулі без {$H+} (типово H- для {$mode objfpc}).

  Стіна: kernel/src/wsm.vmx.pas:1296 ({$mode objfpc}, без {$H+}) -
  `Line := 'VMX: fail, step ' + Step;` давав ceTypeMismatch, хоч FPC
  приймає й друкує рядок. Причина: гілка конкатенації AnsiString у
  Binary/AnsiOperandDesc працювала лише за ModuleLongStrings (явний {$H+}),
  а в H- режимі `+` з AnsiString-операндом падав у шлях ShortString.

  Правило FPC 3.2.2 (звірено перевантаженням const ShortString/AnsiString):
  у H- `+` дає AnsiString лише тоді, коли хоч один операнд - справжнє
  значення AnsiString; літерал і Char там ShortString, тож `'a' + 'b'` і
  `C + C` лишаються ShortString. У H+ літерал теж AnsiString.

  Що перевіряється: AnsiString + літерал, літерал + AnsiString,
  AnsiString + AnsiString, AnsiString + Char і Char + AnsiString,
  AnsiString + ShortString-змінна, ланцюг із трьох доданків, присвоєння
  результату в AnsiString і в ShortString-приймач, Length і порівняння.
  Межа H-: пара ShortString + ShortString і Char + Char не стають AnsiString
  (їхній результат однаковий у обох шляхах, але шлях лишається ShortString).
  Вивід і код виходу звіряються з FPC побайтово.

  Літерали тут лише ASCII: у H- режимі FPC 3.2.2 зашиває кириличний
  літерал у ShortString як '?', і фікстура перевіряла б версію FPC, а не
  правило конкатенації (див. kernel_utf8_literal). }
{$mode objfpc}{$CODEPAGE UTF8}
program kernel_ansistring_concat_short_mode;

var
  A, B, Line: AnsiString;
  Sh: ShortString;
  C: Char;
  N: LongInt;

procedure Fill(out S: AnsiString; const Prefix, Tail: AnsiString);
begin
  S := Prefix + Tail;
end;

begin
  A := 'step';
  B := 'done';
  C := '!';

  Line := 'VMX: fail, step ' + A;
  WriteLn('[', Line, '] ', Length(Line));

  Line := A + ': ' + B;
  WriteLn('[', Line, '] ', Length(Line));

  Line := A + B;
  WriteLn('[', Line, '] ', Length(Line));

  Line := A + C;
  WriteLn('[', Line, '] ', Length(Line));

  Line := C + A;
  WriteLn('[', Line, '] ', Length(Line));

  Sh := 'short';
  Line := A + Sh;
  WriteLn('[', Line, '] ', Length(Line));

  Line := Sh + A;
  WriteLn('[', Line, '] ', Length(Line));

  Line := 'a' + 'b' + A;
  WriteLn('[', Line, '] ', Length(Line));

  N := 0;
  if Line = 'ab' + A then
    Inc(N);
  if Line <> 'ab' + B then
    Inc(N);
  WriteLn('compare=', N);

  Sh := A + '-' + B;
  WriteLn('[', Sh, '] ', Length(Sh));

  Line := '';
  Fill(Line, 'pre', A);
  WriteLn('[', Line, '] ', Length(Line));
end.
