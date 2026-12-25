{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Символ-значення як операнд конкатенації ShortString у режимі H-:
  `C + 'b'`, `'b' + C`, `S + C`, `C + S`, `C + C`, `S := C`, а також
  ланцюг `HexDigitChar(..) + ':' + ...` і `Chr(...) + Result`.

  Стіна: kernel/src/wsm.kernel_hw.pas:239 (WsmHwBdfName) -
  `Result := HexDigitChar(Bus shr 4) + HexDigitChar(Bus and 15) + ':' + ...`
  давав ceTypeMismatch, хоч FPC друкує рядок. IsStringOperandNode символ не
  бачив, тож ні конкатенація, ні присвоєння ShortString його не брали.

  Що перевіряється:

  - символ ліворуч, праворуч, з обох боків і в ланцюгу з трьох частин;
  - елемент масиву Char і виклик, що повертає Char, як операнд;
  - `S := C` (символ у ShortString-призначення) і поле запису;
  - обрізання до місткості `string[6]`;
  - `Chr(...) + Result` у циклі - як WsmHwDecName;
  - усе порівнюється з FPC побайтно (stdout і код виходу).

  Межа: символи в AnsiString-конкатенації (режим H+) уже покривала
  kernel_ansistring_char_concat; тут саме H-. }
{$mode objfpc}{$H-}{$CODEPAGE UTF8}
program kernel_shortstring_char_concat;

type
  TDev = record
    Model: string[16];
  end;

function HexDigitChar(N: LongWord): Char;
begin
  if N < 10 then Result := Chr(Ord('0') + N)
  else Result := Chr(Ord('a') + N - 10);
end;

function Bdf(Bus, Dev, Func: Byte): ShortString;
begin
  Result := HexDigitChar(Bus shr 4) + HexDigitChar(Bus and 15) + ':' +
    HexDigitChar(Dev shr 4) + HexDigitChar(Dev and 15) + '.' +
    HexDigitChar(Func and 7);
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

var
  C, D: Char;
  S, T: ShortString;
  Narrow: string[6];
  Buf: array[0..3] of Char;
  R: TDev;

begin
  C := 'x';
  D := 'y';
  S := 'ab';

  T := C + 'b';
  WriteLn('[', T, '] ', Length(T));
  T := 'b' + C;
  WriteLn('[', T, '] ', Length(T));
  T := S + C;
  WriteLn('[', T, '] ', Length(T));
  T := C + S;
  WriteLn('[', T, '] ', Length(T));
  T := C + D;
  WriteLn('[', T, '] ', Length(T));
  T := C;
  WriteLn('[', T, '] ', Length(T));
  T := C + C + D + '!';
  WriteLn('[', T, '] ', Length(T));

  Buf[0] := 'p';
  Buf[1] := 'q';
  T := Buf[0] + Buf[1];
  WriteLn('[', T, '] ', Length(T));
  T := Buf[1] + '-';
  WriteLn('[', T, '] ', Length(T));

  Narrow := C + 'cdefghij';
  WriteLn('[', Narrow, '] ', Length(Narrow));

  T := Bdf($3a, $1f, 2);
  WriteLn('[', T, '] ', Length(T));
  WriteLn('[', DecName(0), ']');
  WriteLn('[', DecName(205), ']');

  R.Model := C + D + '9';
  WriteLn('[', R.Model, ']');

  T := '';
  T := T + C;
  T := T + D;
  WriteLn('[', T, '] ', Length(T));

  WriteLn('ok');
end.
