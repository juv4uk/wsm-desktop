{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Константа як операнд asm: `mov eax, Magic`. FPC ставить значення
  безпосередньо. Доти К╕сточка в╕дкидала таке ╕м'я як ceUnknownName -
  на цьому падав kernel/src/wsm.vmmouse.pas. }
{$mode objfpc}{$H-}{$asmmode intel}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_asm_const;
const
  Magic = LongWord($564D5868);
var
  Got: LongWord;

procedure ReadMagic;
var
  R: LongWord;
begin
  asm
    mov eax, Magic
    mov R, eax
  end;
  Got := R;
end;

begin
  ReadMagic;
  if Got = Magic then
    Halt(0)
  else
    Halt(1);
end.
