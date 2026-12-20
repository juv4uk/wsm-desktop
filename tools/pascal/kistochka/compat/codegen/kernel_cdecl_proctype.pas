{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Конвенц╕я виклику в ПРОЦЕДУРНОМУ ТИП╤:
    T = function(...): B; cdecl;
  Т╕ло не генеру╓ться - директива лише познача╓ п╕дпис. Межа та сама,
  що для рутин: до шести скалярних параметр╕в System V кладе в
  рег╕стри так само, як К╕сточка.
  На цьому стояв kernel/wsm_dma.pas, а в╕д нього - чотири модул╕ ядра. }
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
