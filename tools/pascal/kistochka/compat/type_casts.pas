{$codepage koi8-u}
{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Differential fixture: scalar ObjFPC type casts. }

program type_casts;

{$mode objfpc}{$H-}{$J-}


var
  ByteValue: Byte;
  WordValue: Word;
  LongValue: LongWord;
  WideValue: QWord;
  AddressValue: PtrUInt;
  PointerValue: Pointer;

function ToLongWord(Value: QWord): LongWord;
begin
  ToLongWord := LongWord(Value);
end;

begin
  ByteValue := Byte($FF);
  WordValue := Word(ByteValue);
  LongValue := LongWord(WordValue);
  WideValue := QWord(ToLongWord(LongValue));
  AddressValue := PtrUInt(WideValue);
  PointerValue := Pointer(AddressValue);
end.
