{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Приведення до Char як операнд конкатенації: `D.Model := D.Model + Char(Ch)`.
  Стіна: kernel/wsm_nvme.pas:565 (CleanModel) - парсер дає `Char(Ch)` як
  виклик із akNamedType у першому вузлі, тож IsCharOperandNode його не
  бачив і Кісточка відмовляла ceTypeMismatch, хоч FPC збирає й друкує той
  самий рядок.

  Що перевіряється: приведення змінної Byte, літерала й виразу; зліва й
  справа від рядка; у циклі, як CleanModel; обрізання до місткості
  string[40]. Режим H+ і objfpc - як у wsm_nvme. Вивід і код виходу
  звіряються з FPC побайтно. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_char_cast_concat;

type
  TDev = record
    Model: string[40];
  end;

var
  D: TDev;
  Buf: array[0..7] of Byte;
  Ch: Byte;
  I: LongInt;
  S: string;

begin
  Buf[0] := 65; Buf[1] := 66; Buf[2] := 0; Buf[3] := 67;
  Buf[4] := 126; Buf[5] := 32; Buf[6] := 68; Buf[7] := 69;
  D.Model := '';
  for I := 0 to 7 do
  begin
    Ch := Buf[I];
    if (Ch < 32) or (Ch > 126) then
      Ch := Ord('?');
    D.Model := D.Model + Char(Ch);
  end;
  WriteLn('[', D.Model, '] ', Length(D.Model));

  S := 'x';
  S := S + Char(65);
  S := Char(48 + 1) + S;
  WriteLn('[', S, '] ', Length(S));

  Ch := 122;
  S := S + Char(Ch) + '!';
  WriteLn('[', S, '] ', Length(S));

  for I := 1 to 50 do
    D.Model := D.Model + Char(48 + (I mod 10));
  WriteLn('[', D.Model, '] ', Length(D.Model));
end.
