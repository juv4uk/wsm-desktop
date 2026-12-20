{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Текстовий буфер редактора: KOI8-U, байтов╕ позиц╕╖, вид╕лення, скасування, пошук, файли. }
program vy_editbuf_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
    WriteLn('НЕ ПРОЙШЛО: ', Name);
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
  Check(EditGetText(B) = Text, 'байт у байт: ' + Name);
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
    Check(EditGetText(B) = Start, 'випадков╕ правки: скасування всього, раунд ' + IntToStr(Round));
    while EditRedo(B) do ;
    Check(EditGetText(B) = Snap[0], 'випадков╕ правки: повторення всього, раунд ' + IntToStr(Round));
    { меж╕ рядк╕в не порушен╕; будь-який байт може стояти окремо }
    for I := 0 to EditLineCount(B) - 1 do
      if Pos(#10, EditLineText(B, I)) > 0 then
        Inc(N);
    Check(N = 0, 'у рядку нема╓ перенесення, раунд ' + IntToStr(Round));
  end;
end;

var
  I: LongInt;
  T0: QWord;
  Big, Path, S: string;
  L: TStringList;
  F: TFileStream;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Checks := 0;
  Fails := 0;

  Roundtrip('', 'порожн╕й');
  Roundtrip('a'#10'b'#10, 'LF з к╕нцевим переносом');
  Roundtrip('a'#13#10'b', 'CRLF без к╕нцевого');
  Roundtrip('a'#13#10'b'#10'c'#13'd'#13#10, 'м╕шан╕ к╕нц╕ й самотн╕й CR');
  SetLength(S, 256);
  for I := 0 to 255 do S[I + 1] := Chr(I);
  Roundtrip(S, 'ус╕ 256 байт╕в KOI8-U без зм╕н');
  Roundtrip(#$EF#$BB#$BF'program x;'#10, 'байти EF BB BF не ╓ UTF-8 BOM у KOI8-U');

  { один байт KOI8-U - одна позиц╕я, зокрема укра╖нськ╕ л╕тери }
  Fresh(#$A7#$D6#$C1#$CB);
  EditEnd(B, False);
  Check((B.Cursor.Col = 4) and (EditColumn(B, B.Cursor) = 4), 'колонка раху╓ байти KOI8-U');
  EditBackspace(B);
  Check(EditGetText(B) = #$A7#$D6#$C1, 'Backspace стира╓ р╕вно один байт');
  At(0, 0);
  EditDelete(B);
  Check(EditGetText(B) = #$D6#$C1, 'Delete стира╓ р╕вно один байт');
  At(0, 1);
  Check(B.Cursor.Col = 1, 'позиц╕я не вир╕вню╓ться за UTF-8 continuation bits');
  EditRight(B, False);
  Check(B.Cursor.Col = 2, 'крок праворуч на один байт');
  Fresh(#$A4#$A6#$A7#$AD#$B4#$B6#$B7#$BD);
  Check(EditGetText(B) = #$A4#$A6#$A7#$AD#$B4#$B6#$B7#$BD,
    'в╕с╕м контрольних укра╖нських байт╕в RFC 2319 збережено');
  Fresh(#$B4#$B6#$B7#$BD);
  Check(EditFind(B, #$A4#$A6#$A7#$AD, False, False) and
    (EditSelectedText(B) = #$B4#$B6#$B7#$BD),
    'пошук без рег╕стру для ╢/╓, ╤/╕, ╥/╖ та ╫/╜');

  { рядки }
  Fresh(#$C1#$C2#10#$D7#$C7);
  At(1, 0);
  EditBackspace(B);
  Check((EditGetText(B) = #$C1#$C2#$D7#$C7) and (B.Cursor.Col = 2), 'Backspace зшива╓ рядки');
  EditInsert(B, #10);
  Check(EditGetText(B) = #$C1#$C2#10#$D7#$C7, 'Enter розр╕за╓');
  Fresh('a'#13#10'b');
  EditDocEnd(B, False);
  EditInsert(B, #10'c');
  Check(EditGetText(B) = 'a'#13#10'b'#13#10'c', 'новий рядок бере к╕нець файла');

  { вид╕лення, вир╕зання, вставка }
  Fresh(#$CF#$C4#$C9#$CE' '#$C4#$D7#$C1#10#$D4#$D2#$C9);
  At(0, 5);
  EditMoveTo(B, EditPos(1, 1), True);
  Check(EditSelectedText(B) = #$C4#$D7#$C1#10#$D4, 'вид╕лення через рядки');
  S := EditSelectedText(B);
  EditBackspace(B);
  Check(EditGetText(B) = #$CF#$C4#$C9#$CE' '#$D2#$C9, 'вид╕лене стерто');
  EditInsert(B, S);
  Check(EditGetText(B) = #$CF#$C4#$C9#$CE' '#$C4#$D7#$C1#10#$D4#$D2#$C9, 'вставлене назад');
  EditSelectAll(B);
  EditType(B, 'x');
  Check(EditGetText(B) = 'x', 'наб╕р зам╕ню╓ вид╕лення');
  Check(EditUndo(B) and (EditGetText(B) = #$CF#$C4#$C9#$CE' '#$C4#$D7#$C1#10#$D4#$D2#$C9) and EditHasSelection(B),
    'скасування поверта╓ й вид╕лення');

  { скасування набору словами }
  Fresh('');
  Typing(#$D0#$D2#$C9#$D7#$A6#$D4' '#$D3#$D7#$A6#$D4#$C5);
  Check(EditUndo(B) and (EditGetText(B) = #$D0#$D2#$C9#$D7#$A6#$D4' '), 'спершу друге слово');
  Check(EditUndo(B) and (EditGetText(B) = ''), 'пот╕м перше');
  Check(not EditUndo(B), 'дал╕ нема чого');
  Check(EditRedo(B) and EditRedo(B) and
    (EditGetText(B) = #$D0#$D2#$C9#$D7#$A6#$D4' '#$D3#$D7#$A6#$D4#$C5), 'повторення');
  EditUndo(B);
  Typing('!');
  Check(not EditRedo(B), 'нова правка стира╓ повторення');
  Fresh('');
  Typing('ab');
  At(0, 0);
  At(0, 2);
  Typing('cd');
  Check(EditUndo(B) and (EditGetText(B) = 'ab'), 'рух курсора розд╕ля╓ наб╕р');

  { позначка "зм╕нено" }
  Fresh('a');
  Check(not EditModified(B), 'щойно прочитаний не зм╕нений');
  Typing('b');
  Check(EditModified(B), 'п╕сля набору зм╕нений');
  EditUndo(B);
  Check(not EditModified(B), 'скасував усе: не зм╕нений');
  EditRedo(B);
  EditMarkSaved(B);
  Typing('c');
  Check(EditModified(B), 'наб╕р п╕сля збереження не злива╓ться з╕ збереженим');
  EditUndo(B);
  Check((not EditModified(B)) and (EditGetText(B) = 'ba'), 'назад до збереженого');

  { межа ╕стор╕╖: найстар╕ше забува╓ться, ╕ "не зм╕нений" тод╕ неправда }
  Fresh('');
  for I := 1 to UndoMax + 5 do
    EditInsert(B, 'x');
  I := 0;
  while EditUndo(B) do
    Inc(I);
  Check((I = UndoMax) and (EditGetText(B) = 'xxxxx') and EditModified(B), 'межа ╕стор╕╖');

  { вгору й вниз пам'ятають колонку }
  Fresh('longer line'#10'no'#10'longer');
  At(0, 0);
  for I := 1 to 6 do
    EditRight(B, False);
  EditDown(B, False, 1);
  Check(EditColumn(B, B.Cursor) = 2, 'короткий рядок: у к╕нець');
  EditDown(B, False, 1);
  Check(EditColumn(B, B.Cursor) = 6, 'дал╕ знову шоста колонка');
  EditUp(B, False, 100);
  Check(B.Cursor.Line = 0, 'вгору за край: перший рядок');

  { слова й початок рядка }
  Fresh('  if '#$A7#$D6#$C1#$CB'_1 then');
  EditEnd(B, False);
  EditWordLeft(B, False);
  Check(EditColumn(B, B.Cursor) = 12, 'слово л╕воруч');
  EditWordLeft(B, False);
  Check(EditColumn(B, B.Cursor) = 5, 'кирилиця з п╕дкресленням це одне слово');
  EditHome(B, False);
  Check(B.Cursor.Col = 2, 'Home: до тексту');
  EditHome(B, False);
  Check(B.Cursor.Col = 0, 'Home удруге: на початок');
  EditWordRight(B, False);
  Check(B.Cursor.Col = 2, 'слово праворуч');
  Fresh('a'#$A1'b');
  At(0, 3);
  EditWordLeft(B, False);
  Check(B.Cursor.Col = 2, 'граф╕чний байт KOI8-U не вважа╓ться л╕терою');

  { пошук }
  Fresh(#$F7#$C9#$DB#$CE#$D1' '#$C3#$D7#$A6#$D4#$C5#10 +
    #$D7#$C9#$DB#$CE#$D1' '#$DA#$D2#$A6#$A4#10'END');
  Check(EditFind(B, #$D7#$C9#$DB#$CE#$D1, False, False) and (B.Anchor.Line = 0) and
    (EditSelectedText(B) = #$F7#$C9#$DB#$CE#$D1), 'пошук без рег╕стру KOI8-U');
  Check(EditFind(B, #$D7#$C9#$DB#$CE#$D1, False, False) and (B.Cursor.Line = 1), 'наступне');
  Check(EditFind(B, #$D7#$C9#$DB#$CE#$D1, False, False) and (B.Cursor.Line = 0), 'по колу');
  Check(EditFind(B, #$D7#$C9#$DB#$CE#$D1, False, True) and (B.Cursor.Line = 1), 'назад по колу');
  Check(EditFind(B, #$D7#$C9#$DB#$CE#$D1, True, False) and (B.Cursor.Line = 1), 'з рег╕стром лише мала');
  Check(EditFind(B, 'end', False, False) and (B.Cursor.Line = 2), 'латиниця');
  Check(not EditFind(B, #$C7#$D2#$D5#$DB#$C1, False, False) and not EditFind(B, '', False, False),
    'нема або порожньо');
  Fresh('aa bb aa');
  Check(EditFind(B, 'aa', True, False) and (B.Anchor.Col = 0) and
    EditFind(B, 'aa', True, False) and (B.Anchor.Col = 6) and
    EditFind(B, 'aa', True, False) and (B.Anchor.Col = 0), 'два входження в рядку по колу');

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
  Check(EditGetText(B) = Big, 'великий файл: ц╕лий п╕сля 400 правок ╕ скасувань');
  WriteLn('100 тисяч рядк╕в, 400 правок: ', GetTickCount64 - T0, ' мс');
  Check(GetTickCount64 - T0 < 20000, 'великий файл: без пом╕тних затримок');

  { файли }
  Path := IncludeTrailingPathDelimiter(GetTempDir) + 'vy-edit-' + IntToStr(GetProcessID) + '.pas';
  F := TFileStream.Create(Path, fmCreate);
  S := 'program x;'#13#10'begin end.'#13#10;
  F.WriteBuffer(S[1], Length(S));
  F.Free;
  EditInit(B);
  Check((EditLoadFile(Path, B) = '') and (EditLineCount(B) = 3), 'файл прочитано');
  EditDocEnd(B, False);
  EditInsert(B, '{ '#$CB#$A6#$CE#$C5#$C3#$D8' }');
  Check((EditSaveFile(Path, B) = '') and not EditModified(B), 'файл записано');
  Check((EditLoadFile(Path, B) = '') and (EditGetText(B) = S + '{ '#$CB#$A6#$CE#$C5#$C3#$D8' }'), 'прочитане назад');
  Check(not FileExists(Path + '.vy-tmp'), 'тимчасового файла не лишилось');
  Check((EditLoadFile(Path + '.нема╓', B) <> '') and
    (EditGetText(B) = S + '{ '#$CB#$A6#$CE#$C5#$C3#$D8' }'),
    'в╕дсутн╕й файл: помилка, буфер ц╕лий');
  Check(EditSaveFile(Path + '.нема╓' + PathDelim + 'x', B) <> '', 'запис у н╕куди: помилка');
  DeleteFile(Path);

  if Fails = 0 then
    WriteLn('vy_editbuf: ус╕ ', Checks, ' перев╕рок пройшли')
  else
  begin
    WriteLn('vy_editbuf: не пройшло ', Fails, ' з ', Checks);
    Halt(1);
  end;
end.
