{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_high_low_enum;

{ High(T)/Low(T) для ПЕРЕЛІКУ: у дужках стоїть ім'я типу, а не масив і не
  змінна. Саме так kistochka_codegen.pas рахує таблицю дескрипторів:
  DescCount := Ord(High(TTypeId)) + 1, і обхід for T := Low(TTypeId) to
  High(TTypeId) do. Межі переліку беремо з оголошення (0 .. Count-1),
  як FPC; значення лишається переліком, а не голим LongWord. }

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

  { Межі як значення переліку. }
  if High(TTypeId) = ttQWord then
    C := C + 1;
  if Low(TTypeId) = ttNone then
    C := C + 2;

  { Ord від переліку-межі: беззнакове значення лишається переліком. }
  if Ord(High(TTypeId)) = 3 then
    C := C + 4;
  if Ord(Low(TTypeId)) = 0 then
    C := C + 8;
  if Ord(High(TTypeId)) + 1 = 4 then
    C := C + 16;

  { Компактний перелік ($Z1) має ті самі межі, лише іншу ширину. }
  if Ord(High(TState)) = 2 then
    C := C + 32;
  if Ord(Low(TState)) = 0 then
    C := C + 64;

  { Обхід усіх значень переліку - форма з InitDescs. }
  N := 0;
  for T := Low(TTypeId) to High(TTypeId) do
    Inc(N);
  if N = 4 then
    C := C + 128;

  Halt(C);
end.
