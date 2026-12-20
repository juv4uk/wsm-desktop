{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вбудован╕ GetMem ╕ FreeMem: вид╕лення, запис, читання, зв╕льнення й nil.
  Адреси у вив╕д не потрапляють - зв╕ряються байти, а не числа, бо
  tests/codegen.sh вимага╓ в╕д К╕сточки того самого stdout ╕ того самого
  коду виходу, що да╓ FPC. К╕сточка бере пам'ять сисколом mmap, FPC - сво╖м
  менеджером купи; для програми р╕зниц╕ бути не повинно. }
{$mode objfpc}{$H-}
program kernel_heap_getmem;

var
  Block: PChar;
  Index, Sum: LongInt;

begin
  { 1. GetMem(P, Size) ╕ запис у кожен байт. }
  GetMem(Block, 8);
  for Index := 0 to 7 do
    Block[Index] := Chr(Ord('a') + Index);
  Write('first=', Block[0], Block[7]);
  WriteLn;

  { 2. Друге вид╕лення не псу╓ перше. }
  FreeMem(Block);
  GetMem(Block, 4);
  Block[0] := 'y';
  Block[3] := 'z';
  Write('second=', Block[0], Block[3]);
  WriteLn;

  { 3. GetMem(Size) без зм╕нно╖-приймача поверта╓ вказ╕вник. }
  Block := GetMem(16);
  Block[0] := 'k';
  Block[15] := 'o';
  Write('plain=', Block[0], Block[15]);
  WriteLn;
  FreeMem(Block);

  { 4. FreeMem(nil) - не помилка, ╕ зм╕нну FreeMem не обнуля╓. }
  Block := nil;
  FreeMem(Block);
  if Block = nil then
    WriteLn('nil=kept')
  else
    WriteLn('nil=lost');

  { 5. Код виходу раху╓мо з того, що прочитали п╕сля вид╕лення. }
  Sum := 0;
  Block := GetMem(4);
  for Index := 0 to 3 do
    Block[Index] := Chr(Ord('A') + Index);
  for Index := 0 to 3 do
    Inc(Sum, Ord(Block[Index]) - Ord('A'));
  FreeMem(Block);
  Halt(Sum);
end.
