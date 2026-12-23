{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Запис у cs неможливий: 8E /r має поле /r = 1 лише для читання, а `mov cs, r16`
  процесор відкидає як недійсну інструкцію. FPC не збирає цей файл, і
  кодогенерація Кісточки теж мусить відмовити, а не вигадати код. }
program refuse_asm_segment_cs_write;

{$mode fpc}{$H-}{$J-}{$asmmode intel}{$CODEPAGE UTF8}

var
  Value: Word;

begin
  Value := 0;
  asm
    mov ax, Value
    mov cs, ax
  end ['RAX'];
end.
