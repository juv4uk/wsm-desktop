{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_high_low_enum;

{ High(T)/Low(T) для ПЕРЕЛ╤КУ: у дужках сто╖ть ╕м'я типу, а не масив ╕ не
  зм╕нна. Саме так kistochka_codegen.pas раху╓ таблицю дескриптор╕в:
  DescCount := Ord(High(TTypeId)) + 1, ╕ обх╕д for T := Low(TTypeId) to
  High(TTypeId) do. Меж╕ перел╕ку беремо з оголошення (0 .. Count-1),
  як FPC; значення лиша╓ться перел╕ком, а не голим LongWord. }

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

type
  TTypeId = (ttNone, ttByte, ttWord, ttQWord);
{$Z1}
  TState = (stReady, stRunning, stBlocked);

var
  C, N: LongInt;
  T: TTypeId;
begin
  C := 0;

  { Меж╕ як значення перел╕ку. }
  if High(TTypeId) = ttQWord then
    C := C + 1;
  if Low(TTypeId) = ttNone then
    C := C + 2;

  { Ord в╕д перел╕ку-меж╕: беззнакове значення лиша╓ться перел╕ком. }
  if Ord(High(TTypeId)) = 3 then
    C := C + 4;
  if Ord(Low(TTypeId)) = 0 then
    C := C + 8;
  if Ord(High(TTypeId)) + 1 = 4 then
    C := C + 16;

  { Компактний перел╕к ($Z1) ма╓ т╕ сам╕ меж╕, лише ╕ншу ширину. }
  if Ord(High(TState)) = 2 then
    C := C + 32;
  if Ord(Low(TState)) = 0 then
    C := C + 64;

  { Обх╕д ус╕х значень перел╕ку - форма з InitDescs. }
  N := 0;
  for T := Low(TTypeId) to High(TTypeId) do
    Inc(N);
  if N = 4 then
    C := C + 128;

  Halt(C);
end.
