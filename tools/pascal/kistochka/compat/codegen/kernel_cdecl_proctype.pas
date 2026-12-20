{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Конвенція виклику в ПРОЦЕДУРНОМУ ТИПІ:
    T = function(...): B; cdecl;
  Тіло не генерується - директива лише позначає підпис. Межа та сама,
  що для рутин: до шести скалярних параметрів System V кладе в
  регістри так само, як Кісточка.
  На цьому стояв kernel/wsm_dma.pas, а від нього - чотири модулі ядра. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_cdecl_proctype;

type
  TRead = function(Context: Pointer; Address: QWord;
    out Value: QWord): Boolean; cdecl;
  TPlain = function(A: LongInt): LongInt;

var
  R: TRead;
  P: TPlain;

begin
  R := nil;
  P := nil;
  if R <> nil then Halt(1);
  if P <> nil then Halt(2);
end.
