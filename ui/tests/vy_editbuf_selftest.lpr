{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Текстовий буфер редактора: KOI8-U, байтов╕ позиц╕╖, вид╕лення, скасування, пошук, файли. }
program vy_editbuf_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, vy_editbuf, vy_editfile;

var
  Checks, Fails: LongInt;

procedure Check(Ok: Boolean; const Name: string);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Fails);
    WriteLn(#$EE#$E5' '#$F0#$F2#$EF#$EA#$FB#$EC#$EF': ', Name);
  end;
end;

var
  B: TEditBuf;

procedure Fresh(const Text: string);
begin
  EditSetText(B, Text);
end;

procedure At(Line, Col: LongInt);
begin
  EditMoveTo(B, EditPos(Line, Col), False);
end;

procedure Typing(const S: string);
var
  I: LongInt;
begin
  for I := 1 to Length(S) do
    EditType(B, S[I]);
end;

procedure Roundtrip(const Text, Name: string);
begin
  Fresh(Text);
  Check(EditGetText(B) = Text, #$C2#$C1#$CA#$D4' '#$D5' '#$C2#$C1#$CA#$D4': ' + Name);
end;

{ Випадков╕ правки: зм╕ст мусить зб╕гатися з тим, що да╓ склеювання рядк╕в, а скасування
  всього поверта╓ початковий текст. }
procedure Fuzz;
const
  Bits: array[0..7] of string = ('a', #$A7, ' ', #10, 'xyz', #$BD#10#$B4, '', #$FF);
var
  Start: string;
  I, Steps, Round: LongInt;
  Snap: array of string;
  N: LongInt;
begin
  RandSeed := 1472;
  for Round := 1 to 40 do
  begin
    Start := #$CF#$C4#$C9#$CE#$0D#$0A#$C4#$D7#$C1#$0A#$D4#$D2#$C9#$0D#$0A;
    Fresh(Start);
    SetLength(Snap, 0);
    N := 0;
    for Steps := 1 to 60 do
    begin
      EditMoveTo(B, EditPos(Random(EditLineCount(B)), Random(20)), False);
      if Random(3) = 0 then
        EditMoveTo(B, EditPos(Random(EditLineCount(B)), Random(20)), True);
      case Random(4) of
        0: EditBackspace(B);
        1: EditDelete(B);
      else
        EditInsert(B, Bits[Random(8)]);
      end;
    end;
    Snap := nil;
    SetLength(Snap, 1);
    Snap[0] := EditGetText(B);
    while EditUndo(B) do ;
    Check(EditGetText(B) = Start, #$D7#$C9#$D0#$C1#$C4#$CB#$CF#$D7#$A6' '#$D0#$D2#$C1#$D7#$CB#$C9': '#$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$D7#$D3#$D8#$CF#$C7#$CF', '#$D2#$C1#$D5#$CE#$C4' ' + IntToStr(Round));
    while EditRedo(B) do ;
    Check(EditGetText(B) = Snap[0], #$D7#$C9#$D0#$C1#$C4#$CB#$CF#$D7#$A6' '#$D0#$D2#$C1#$D7#$CB#$C9': '#$D0#$CF#$D7#$D4#$CF#$D2#$C5#$CE#$CE#$D1' '#$D7#$D3#$D8#$CF#$C7#$CF', '#$D2#$C1#$D5#$CE#$C4' ' + IntToStr(Round));
    { меж╕ рядк╕в не порушен╕; будь-який байт може стояти окремо }
    for I := 0 to EditLineCount(B) - 1 do
      if Pos(#10, EditLineText(B, I)) > 0 then
        Inc(N);
    Check(N = 0, #$D5' '#$D2#$D1#$C4#$CB#$D5' '#$CE#$C5#$CD#$C1#$A4' '#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1', '#$D2#$C1#$D5#$CE#$C4' ' + IntToStr(Round));
  end;
end;

var
  I: LongInt;
  T0: QWord;
  Big, Path, S: string;
  L: TStringList;
  F: TFileStream;

begin
  Checks := 0;
  Fails := 0;

  Roundtrip('', #$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'');
  Roundtrip('a'#10'b'#10, 'LF '#$DA' '#$CB#$A6#$CE#$C3#$C5#$D7#$C9#$CD' '#$D0#$C5#$D2#$C5#$CE#$CF#$D3#$CF#$CD'');
  Roundtrip('a'#13#10'b', 'CRLF '#$C2#$C5#$DA' '#$CB#$A6#$CE#$C3#$C5#$D7#$CF#$C7#$CF'');
  Roundtrip('a'#13#10'b'#10'c'#13'd'#13#10, #$CD#$A6#$DB#$C1#$CE#$A6' '#$CB#$A6#$CE#$C3#$A6' '#$CA' '#$D3#$C1#$CD#$CF#$D4#$CE#$A6#$CA' CR');
  SetLength(S, 256);
  for I := 0 to 255 do S[I + 1] := Chr(I);
  Roundtrip(S, #$D5#$D3#$A6' 256 '#$C2#$C1#$CA#$D4#$A6#$D7' KOI8-U '#$C2#$C5#$DA' '#$DA#$CD#$A6#$CE'');
  Roundtrip(#$EF#$BB#$BF'program x;'#10, #$C2#$C1#$CA#$D4#$C9' EF BB BF '#$CE#$C5' '#$A4' UTF-8 BOM '#$D5' KOI8-U');

  { один байт KOI8-U - одна позиц╕я, зокрема укра╖нськ╕ л╕тери }
  Fresh(#$A7#$D6#$C1#$CB);
  EditEnd(B, False);
  Check((B.Cursor.Col = 4) and (EditColumn(B, B.Cursor) = 4), #$CB#$CF#$CC#$CF#$CE#$CB#$C1' '#$D2#$C1#$C8#$D5#$A4' '#$C2#$C1#$CA#$D4#$C9' KOI8-U');
  EditBackspace(B);
  Check(EditGetText(B) = #$A7#$D6#$C1, 'Backspace '#$D3#$D4#$C9#$D2#$C1#$A4' '#$D2#$A6#$D7#$CE#$CF' '#$CF#$C4#$C9#$CE' '#$C2#$C1#$CA#$D4'');
  At(0, 0);
  EditDelete(B);
  Check(EditGetText(B) = #$D6#$C1, 'Delete '#$D3#$D4#$C9#$D2#$C1#$A4' '#$D2#$A6#$D7#$CE#$CF' '#$CF#$C4#$C9#$CE' '#$C2#$C1#$CA#$D4'');
  At(0, 1);
  Check(B.Cursor.Col = 1, #$D0#$CF#$DA#$C9#$C3#$A6#$D1' '#$CE#$C5' '#$D7#$C9#$D2#$A6#$D7#$CE#$C0#$A4#$D4#$D8#$D3#$D1' '#$DA#$C1' UTF-8 continuation bits');
  EditRight(B, False);
  Check(B.Cursor.Col = 2, #$CB#$D2#$CF#$CB' '#$D0#$D2#$C1#$D7#$CF#$D2#$D5#$DE' '#$CE#$C1' '#$CF#$C4#$C9#$CE' '#$C2#$C1#$CA#$D4'');
  Fresh(#$A4#$A6#$A7#$AD#$B4#$B6#$B7#$BD);
  Check(EditGetText(B) = #$A4#$A6#$A7#$AD#$B4#$B6#$B7#$BD,
    #$D7#$A6#$D3#$A6#$CD' '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$D8#$CE#$C9#$C8' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$C9#$C8' '#$C2#$C1#$CA#$D4#$A6#$D7' RFC 2319 '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'');
  Fresh(#$B4#$B6#$B7#$BD);
  Check(EditFind(B, #$A4#$A6#$A7#$AD, False, False) and
    (EditSelectedText(B) = #$B4#$B6#$B7#$BD),
    #$D0#$CF#$DB#$D5#$CB' '#$C2#$C5#$DA' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$D5' '#$C4#$CC#$D1' '#$B4'/'#$A4', '#$B6'/'#$A6', '#$B7'/'#$A7' '#$D4#$C1' '#$BD'/'#$AD'');

  { рядки }
  Fresh(#$C1#$C2#10#$D7#$C7);
  At(1, 0);
  EditBackspace(B);
  Check((EditGetText(B) = #$C1#$C2#$D7#$C7) and (B.Cursor.Col = 2), 'Backspace '#$DA#$DB#$C9#$D7#$C1#$A4' '#$D2#$D1#$C4#$CB#$C9'');
  EditInsert(B, #10);
  Check(EditGetText(B) = #$C1#$C2#10#$D7#$C7, 'Enter '#$D2#$CF#$DA#$D2#$A6#$DA#$C1#$A4'');
  Fresh('a'#13#10'b');
  EditDocEnd(B, False);
  EditInsert(B, #10'c');
  Check(EditGetText(B) = 'a'#13#10'b'#13#10'c', #$CE#$CF#$D7#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$C2#$C5#$D2#$C5' '#$CB#$A6#$CE#$C5#$C3#$D8' '#$C6#$C1#$CA#$CC#$C1'');

  { вид╕лення, вир╕зання, вставка }
  Fresh(#$CF#$C4#$C9#$CE' '#$C4#$D7#$C1#10#$D4#$D2#$C9);
  At(0, 5);
  EditMoveTo(B, EditPos(1, 1), True);
  Check(EditSelectedText(B) = #$C4#$D7#$C1#10#$D4, #$D7#$C9#$C4#$A6#$CC#$C5#$CE#$CE#$D1' '#$DE#$C5#$D2#$C5#$DA' '#$D2#$D1#$C4#$CB#$C9'');
  S := EditSelectedText(B);
  EditBackspace(B);
  Check(EditGetText(B) = #$CF#$C4#$C9#$CE' '#$D2#$C9, #$D7#$C9#$C4#$A6#$CC#$C5#$CE#$C5' '#$D3#$D4#$C5#$D2#$D4#$CF'');
  EditInsert(B, S);
  Check(EditGetText(B) = #$CF#$C4#$C9#$CE' '#$C4#$D7#$C1#10#$D4#$D2#$C9, #$D7#$D3#$D4#$C1#$D7#$CC#$C5#$CE#$C5' '#$CE#$C1#$DA#$C1#$C4'');
  EditSelectAll(B);
  EditType(B, 'x');
  Check(EditGetText(B) = 'x', #$CE#$C1#$C2#$A6#$D2' '#$DA#$C1#$CD#$A6#$CE#$C0#$A4' '#$D7#$C9#$C4#$A6#$CC#$C5#$CE#$CE#$D1'');
  Check(EditUndo(B) and (EditGetText(B) = #$CF#$C4#$C9#$CE' '#$C4#$D7#$C1#10#$D4#$D2#$C9) and EditHasSelection(B),
    #$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$CA' '#$D7#$C9#$C4#$A6#$CC#$C5#$CE#$CE#$D1'');

  { скасування набору словами }
  Fresh('');
  Typing(#$D0#$D2#$C9#$D7#$A6#$D4' '#$D3#$D7#$A6#$D4#$C5);
  Check(EditUndo(B) and (EditGetText(B) = #$D0#$D2#$C9#$D7#$A6#$D4' '), #$D3#$D0#$C5#$D2#$DB#$D5' '#$C4#$D2#$D5#$C7#$C5' '#$D3#$CC#$CF#$D7#$CF'');
  Check(EditUndo(B) and (EditGetText(B) = ''), #$D0#$CF#$D4#$A6#$CD' '#$D0#$C5#$D2#$DB#$C5'');
  Check(not EditUndo(B), #$C4#$C1#$CC#$A6' '#$CE#$C5#$CD#$C1' '#$DE#$CF#$C7#$CF'');
  Check(EditRedo(B) and EditRedo(B) and
    (EditGetText(B) = #$D0#$D2#$C9#$D7#$A6#$D4' '#$D3#$D7#$A6#$D4#$C5), #$D0#$CF#$D7#$D4#$CF#$D2#$C5#$CE#$CE#$D1'');
  EditUndo(B);
  Typing('!');
  Check(not EditRedo(B), #$CE#$CF#$D7#$C1' '#$D0#$D2#$C1#$D7#$CB#$C1' '#$D3#$D4#$C9#$D2#$C1#$A4' '#$D0#$CF#$D7#$D4#$CF#$D2#$C5#$CE#$CE#$D1'');
  Fresh('');
  Typing('ab');
  At(0, 0);
  At(0, 2);
  Typing('cd');
  Check(EditUndo(B) and (EditGetText(B) = 'ab'), #$D2#$D5#$C8' '#$CB#$D5#$D2#$D3#$CF#$D2#$C1' '#$D2#$CF#$DA#$C4#$A6#$CC#$D1#$A4' '#$CE#$C1#$C2#$A6#$D2'');

  { позначка "зм╕нено" }
  Fresh('a');
  Check(not EditModified(B), #$DD#$CF#$CA#$CE#$CF' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$C9#$CA' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C5#$CE#$C9#$CA'');
  Typing('b');
  Check(EditModified(B), #$D0#$A6#$D3#$CC#$D1' '#$CE#$C1#$C2#$CF#$D2#$D5' '#$DA#$CD#$A6#$CE#$C5#$CE#$C9#$CA'');
  EditUndo(B);
  Check(not EditModified(B), #$D3#$CB#$C1#$D3#$D5#$D7#$C1#$D7' '#$D5#$D3#$C5': '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C5#$CE#$C9#$CA'');
  EditRedo(B);
  EditMarkSaved(B);
  Typing('c');
  Check(EditModified(B), #$CE#$C1#$C2#$A6#$D2' '#$D0#$A6#$D3#$CC#$D1' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$CC#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA#$A6' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$C9#$CD'');
  EditUndo(B);
  Check((not EditModified(B)) and (EditGetText(B) = 'ba'), #$CE#$C1#$DA#$C1#$C4' '#$C4#$CF' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF#$C7#$CF'');

  { межа ╕стор╕╖: найстар╕ше забува╓ться, ╕ "не зм╕нений" тод╕ неправда }
  Fresh('');
  for I := 1 to UndoMax + 5 do
    EditInsert(B, 'x');
  I := 0;
  while EditUndo(B) do
    Inc(I);
  Check((I = UndoMax) and (EditGetText(B) = 'xxxxx') and EditModified(B), #$CD#$C5#$D6#$C1' '#$A6#$D3#$D4#$CF#$D2#$A6#$A7'');

  { вгору й вниз пам'ятають колонку }
  Fresh('longer line'#10'no'#10'longer');
  At(0, 0);
  for I := 1 to 6 do
    EditRight(B, False);
  EditDown(B, False, 1);
  Check(EditColumn(B, B.Cursor) = 2, #$CB#$CF#$D2#$CF#$D4#$CB#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB': '#$D5' '#$CB#$A6#$CE#$C5#$C3#$D8'');
  EditDown(B, False, 1);
  Check(EditColumn(B, B.Cursor) = 6, #$C4#$C1#$CC#$A6' '#$DA#$CE#$CF#$D7#$D5' '#$DB#$CF#$D3#$D4#$C1' '#$CB#$CF#$CC#$CF#$CE#$CB#$C1'');
  EditUp(B, False, 100);
  Check(B.Cursor.Line = 0, #$D7#$C7#$CF#$D2#$D5' '#$DA#$C1' '#$CB#$D2#$C1#$CA': '#$D0#$C5#$D2#$DB#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB'');

  { слова й початок рядка }
  Fresh('  if '#$A7#$D6#$C1#$CB'_1 then');
  EditEnd(B, False);
  EditWordLeft(B, False);
  Check(EditColumn(B, B.Cursor) = 12, #$D3#$CC#$CF#$D7#$CF' '#$CC#$A6#$D7#$CF#$D2#$D5#$DE'');
  EditWordLeft(B, False);
  Check(EditColumn(B, B.Cursor) = 5, #$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1' '#$DA' '#$D0#$A6#$C4#$CB#$D2#$C5#$D3#$CC#$C5#$CE#$CE#$D1#$CD' '#$C3#$C5' '#$CF#$C4#$CE#$C5' '#$D3#$CC#$CF#$D7#$CF'');
  EditHome(B, False);
  Check(B.Cursor.Col = 2, 'Home: '#$C4#$CF' '#$D4#$C5#$CB#$D3#$D4#$D5'');
  EditHome(B, False);
  Check(B.Cursor.Col = 0, 'Home '#$D5#$C4#$D2#$D5#$C7#$C5': '#$CE#$C1' '#$D0#$CF#$DE#$C1#$D4#$CF#$CB'');
  EditWordRight(B, False);
  Check(B.Cursor.Col = 2, #$D3#$CC#$CF#$D7#$CF' '#$D0#$D2#$C1#$D7#$CF#$D2#$D5#$DE'');
  Fresh('a'#$A1'b');
  At(0, 3);
  EditWordLeft(B, False);
  Check(B.Cursor.Col = 2, #$C7#$D2#$C1#$C6#$A6#$DE#$CE#$C9#$CA' '#$C2#$C1#$CA#$D4' KOI8-U '#$CE#$C5' '#$D7#$D7#$C1#$D6#$C1#$A4#$D4#$D8#$D3#$D1' '#$CC#$A6#$D4#$C5#$D2#$CF#$C0'');

  { пошук }
  Fresh(#$F7#$C9#$DB#$CE#$D1' '#$C3#$D7#$A6#$D4#$C5#10 +
    #$D7#$C9#$DB#$CE#$D1' '#$DA#$D2#$A6#$A4#10'END');
  Check(EditFind(B, #$D7#$C9#$DB#$CE#$D1, False, False) and (B.Anchor.Line = 0) and
    (EditSelectedText(B) = #$F7#$C9#$DB#$CE#$D1), #$D0#$CF#$DB#$D5#$CB' '#$C2#$C5#$DA' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$D5' KOI8-U');
  Check(EditFind(B, #$D7#$C9#$DB#$CE#$D1, False, False) and (B.Cursor.Line = 1), #$CE#$C1#$D3#$D4#$D5#$D0#$CE#$C5'');
  Check(EditFind(B, #$D7#$C9#$DB#$CE#$D1, False, False) and (B.Cursor.Line = 0), #$D0#$CF' '#$CB#$CF#$CC#$D5'');
  Check(EditFind(B, #$D7#$C9#$DB#$CE#$D1, False, True) and (B.Cursor.Line = 1), #$CE#$C1#$DA#$C1#$C4' '#$D0#$CF' '#$CB#$CF#$CC#$D5'');
  Check(EditFind(B, #$D7#$C9#$DB#$CE#$D1, True, False) and (B.Cursor.Line = 1), #$DA' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$CF#$CD' '#$CC#$C9#$DB#$C5' '#$CD#$C1#$CC#$C1'');
  Check(EditFind(B, 'end', False, False) and (B.Cursor.Line = 2), #$CC#$C1#$D4#$C9#$CE#$C9#$C3#$D1'');
  Check(not EditFind(B, #$C7#$D2#$D5#$DB#$C1, False, False) and not EditFind(B, '', False, False),
    #$CE#$C5#$CD#$C1' '#$C1#$C2#$CF' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF'');
  Fresh('aa bb aa');
  Check(EditFind(B, 'aa', True, False) and (B.Anchor.Col = 0) and
    EditFind(B, 'aa', True, False) and (B.Anchor.Col = 6) and
    EditFind(B, 'aa', True, False) and (B.Anchor.Col = 0), #$C4#$D7#$C1' '#$D7#$C8#$CF#$C4#$D6#$C5#$CE#$CE#$D1' '#$D7' '#$D2#$D1#$C4#$CB#$D5' '#$D0#$CF' '#$CB#$CF#$CC#$D5'');

  Fuzz;

  { великий текст: 100 тисяч рядк╕в }
  L := TStringList.Create;
  for I := 1 to 100000 do
    L.Add('  Writeln(''line ' + IntToStr(I) + ''');');
  Big := L.Text;
  L.Free;
  T0 := GetTickCount64;
  Fresh(Big);
  At(50000, 0);
  for I := 1 to 200 do
  begin
    EditType(B, #$D1);
    EditInsert(B, #10);
  end;
  for I := 1 to 400 do
    EditUndo(B);
  Check(EditGetText(B) = Big, #$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$C6#$C1#$CA#$CC': '#$C3#$A6#$CC#$C9#$CA' '#$D0#$A6#$D3#$CC#$D1' 400 '#$D0#$D2#$C1#$D7#$CF#$CB' '#$A6' '#$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$D8'');
  WriteLn('100 '#$D4#$C9#$D3#$D1#$DE' '#$D2#$D1#$C4#$CB#$A6#$D7', 400 '#$D0#$D2#$C1#$D7#$CF#$CB': ', GetTickCount64 - T0, ' '#$CD#$D3'');
  Check(GetTickCount64 - T0 < 20000, #$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$C6#$C1#$CA#$CC': '#$C2#$C5#$DA' '#$D0#$CF#$CD#$A6#$D4#$CE#$C9#$C8' '#$DA#$C1#$D4#$D2#$C9#$CD#$CF#$CB'');

  { файли }
  Path := IncludeTrailingPathDelimiter(GetTempDir) + 'vy-edit-' + IntToStr(GetProcessID) + '.pas';
  F := TFileStream.Create(Path, fmCreate);
  S := 'program x;'#13#10'begin end.'#13#10;
  F.WriteBuffer(S[1], Length(S));
  F.Free;
  EditInit(B);
  Check((EditLoadFile(Path, B) = '') and (EditLineCount(B) = 3), #$C6#$C1#$CA#$CC' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$CF'');
  EditDocEnd(B, False);
  EditInsert(B, '{ '#$CB#$A6#$CE#$C5#$C3#$D8' }');
  Check((EditSaveFile(Path, B) = '') and not EditModified(B), #$C6#$C1#$CA#$CC' '#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$CF'');
  Check((EditLoadFile(Path, B) = '') and (EditGetText(B) = S + '{ '#$CB#$A6#$CE#$C5#$C3#$D8' }'), #$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$C5' '#$CE#$C1#$DA#$C1#$C4'');
  Check(not FileExists(Path + '.vy-tmp'), #$D4#$C9#$CD#$DE#$C1#$D3#$CF#$D7#$CF#$C7#$CF' '#$C6#$C1#$CA#$CC#$C1' '#$CE#$C5' '#$CC#$C9#$DB#$C9#$CC#$CF#$D3#$D8'');
  Check((EditLoadFile(Path + '.'#$CE#$C5#$CD#$C1#$A4'', B) <> '') and
    (EditGetText(B) = S + '{ '#$CB#$A6#$CE#$C5#$C3#$D8' }'),
    #$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA' '#$C6#$C1#$CA#$CC': '#$D0#$CF#$CD#$C9#$CC#$CB#$C1', '#$C2#$D5#$C6#$C5#$D2' '#$C3#$A6#$CC#$C9#$CA'');
  Check(EditSaveFile(Path + '.'#$CE#$C5#$CD#$C1#$A4'' + PathDelim + 'x', B) <> '', #$DA#$C1#$D0#$C9#$D3' '#$D5' '#$CE#$A6#$CB#$D5#$C4#$C9': '#$D0#$CF#$CD#$C9#$CC#$CB#$C1'');
  DeleteFile(Path);

  if Fails = 0 then
    WriteLn('vy_editbuf: '#$D5#$D3#$A6' ', Checks, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB' '#$D0#$D2#$CF#$CA#$DB#$CC#$C9'')
  else
  begin
    WriteLn('vy_editbuf: '#$CE#$C5' '#$D0#$D2#$CF#$CA#$DB#$CC#$CF' ', Fails, ' '#$DA' ', Checks);
    Halt(1);
  end;
end.
