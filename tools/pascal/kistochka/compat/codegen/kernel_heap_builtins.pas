{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вбудовані GetMem, FreeMem і ReallocMem: виділення, запис, читання,
  перевиділення зі збереженням вмісту, звільнення й nil. Адреси у вивід
  не потрапляють — звіряються байти, а не числа, бо tests/codegen.sh
  вимагає від Кісточки того самого stdout і того самого коду виходу, що
  дає FPC. Кісточка бере пам'ять сисколом mmap, FPC — своїм менеджером
  купи; для програми різниці бути не повинно. }
{$mode objfpc}{$H-}
program kernel_heap_builtins;

var
  Block: PChar;
  Grow: PChar;
  Index, Sum: LongInt;

begin
  { 1. GetMem(P, Size) і запис у кожен байт. }
  GetMem(Block, 8);
  for Index := 0 to 7 do
    Block[Index] := Chr(Ord('a') + Index);
  Block[7] := 'z';
  Write('first=', Block[0], Block[7]);
  WriteLn;

  { 2. ReallocMem більше: старі байти мусять пережити переїзд. }
  Grow := Block;
  ReallocMem(Grow, 64);
  Write('grown=', Grow[0], Grow[1], Grow[6]);
  Grow[63] := 'Q';
  Write(' tail=', Grow[63]);
  WriteLn;

  { 3. ReallocMem менше: лишається префікс. }
  ReallocMem(Grow, 4);
  Write('shrunk=', Grow[0], Grow[3]);
  WriteLn;

  { 4. GetMem(Size) без змінної-приймача повертає вказівник. }
  Block := GetMem(16);
  Block[0] := 'k';
  Block[15] := 'o';
  Write('plain=', Block[0], Block[15]);
  WriteLn;
  FreeMem(Block);

  { 5. FreeMem(nil) — не помилка. }
  Block := nil;
  FreeMem(Block);

  { 6. ReallocMem(P, 0) звільняє ділянку й обнуляє вказівник, як у FPC. }
  ReallocMem(Grow, 0);
  if Grow = nil then
    WriteLn('zero=nil')
  else
    WriteLn('zero=notnil');

  { 7. Код виходу рахуємо з того, що прочитали після виділення. }
  Sum := 0;
  Block := GetMem(4);
  for Index := 0 to 3 do
    Block[Index] := Chr(Ord('A') + Index);
  for Index := 0 to 3 do
    Inc(Sum, Ord(Block[Index]) - Ord('A'));
  FreeMem(Block);
  Halt(Sum);
end.
