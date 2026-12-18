{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Текстовий буфер редактора (#1472): UTF-8, вид╕лення, скасування, пошук, файли, великий
  текст ╕ випадков╕ правки проти просто╖ еталонно╖ модел╕. }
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
  I, N: LongInt;
begin
  I := 1;
  while I <= Length(S) do
  begin
    N := 1;
    while (I + N <= Length(S)) and ((Ord(S[I + N]) and $C0) = $80) do
      Inc(N);
    EditType(B, Copy(S, I, N));
    Inc(I, N);
  end;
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
  Bits: array[0..7] of string = ('a', '╖', ' ', #10, 'xyz', '╫'#10'╓', '', #$FF);
var
  Start: string;
  I, Steps, Round: LongInt;
  Snap: array of string;
  N: LongInt;
begin
  RandSeed := 1472;
  for Round := 1 to 40 do
  begin
    Start := 'один'#13#10'два'#10'три'#13#10;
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
    { меж╕ символ╕в ╕ рядк╕в не порушен╕ }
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
  Checks := 0;
  Fails := 0;

  Roundtrip('', 'порожн╕й');
  Roundtrip('a'#10'b'#10, 'LF з к╕нцевим переносом');
  Roundtrip('a'#13#10'b', 'CRLF без к╕нцевого');
  Roundtrip('a'#13#10'b'#10'c'#13'd'#13#10, 'м╕шан╕ к╕нц╕ й самотн╕й CR');
  Roundtrip(#$EF#$BB#$BF'program x;'#10, 'з BOM');
  Roundtrip('до'#$C3'к╕нця'#$80#10#$FF, 'з╕псован╕ байти');
  Fresh('a'#$C3'b');
  Check(EditHasBadUtf8(B), 'про з╕псований UTF-8 в╕домо');
  Fresh('╜анок');
  Check(not EditHasBadUtf8(B), 'добрий UTF-8');

  { кирилиця: символи, а не байти }
  Fresh('╖жак');
  EditEnd(B, False);
  Check((B.Cursor.Col = 8) and (EditColumn(B, B.Cursor) = 4), 'колонка в символах');
  EditBackspace(B);
  Check(EditGetText(B) = '╖жа', 'Backspace стира╓ л╕теру ц╕лком');
  At(0, 0);
  EditDelete(B);
  Check(EditGetText(B) = 'жа', 'Delete стира╓ л╕теру ц╕лком');
  At(0, 1);
  Check(B.Cursor.Col = 0, 'посеред л╕тери вир╕вню╓ться на ╖╖ початок');
  EditRight(B, False);
  Check(B.Cursor.Col = 2, 'крок праворуч на л╕теру');

  { рядки }
  Fresh('аб'#10'вг');
  At(1, 0);
  EditBackspace(B);
  Check((EditGetText(B) = 'абвг') and (B.Cursor.Col = 4), 'Backspace зшива╓ рядки');
  EditInsert(B, #10);
  Check(EditGetText(B) = 'аб'#10'вг', 'Enter розр╕за╓');
  Fresh('a'#13#10'b');
  EditDocEnd(B, False);
  EditInsert(B, #10'c');
  Check(EditGetText(B) = 'a'#13#10'b'#13#10'c', 'новий рядок бере к╕нець файла');

  { вид╕лення, вир╕зання, вставка }
  Fresh('один два'#10'три');
  At(0, 9);
  EditMoveTo(B, EditPos(1, 2), True);
  Check(EditSelectedText(B) = 'два'#10'т', 'вид╕лення через рядки');
  S := EditSelectedText(B);
  EditBackspace(B);
  Check(EditGetText(B) = 'один ри', 'вид╕лене стерто');
  EditInsert(B, S);
  Check(EditGetText(B) = 'один два'#10'три', 'вставлене назад');
  EditSelectAll(B);
  EditType(B, 'x');
  Check(EditGetText(B) = 'x', 'наб╕р зам╕ню╓ вид╕лення');
  Check(EditUndo(B) and (EditGetText(B) = 'один два'#10'три') and EditHasSelection(B),
    'скасування поверта╓ й вид╕лення');

  { скасування набору словами }
  Fresh('');
  Typing('прив╕т св╕те');
  Check(EditUndo(B) and (EditGetText(B) = 'прив╕т '), 'спершу друге слово');
  Check(EditUndo(B) and (EditGetText(B) = ''), 'пот╕м перше');
  Check(not EditUndo(B), 'дал╕ нема чого');
  Check(EditRedo(B) and EditRedo(B) and (EditGetText(B) = 'прив╕т св╕те'), 'повторення');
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
  Fresh('довгий рядок'#10'н╕'#10'ще довгий');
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
  Fresh('  if ╖жак_1 then');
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

  { пошук }
  Fresh('Вишня цв╕те'#10'вишня зр╕╓'#10'END');
  Check(EditFind(B, 'вишня', False, False) and (B.Anchor.Line = 0) and
    (EditSelectedText(B) = 'Вишня'), 'пошук без рег╕стру кирилиц╕');
  Check(EditFind(B, 'вишня', False, False) and (B.Cursor.Line = 1), 'наступне');
  Check(EditFind(B, 'вишня', False, False) and (B.Cursor.Line = 0), 'по колу');
  Check(EditFind(B, 'вишня', False, True) and (B.Cursor.Line = 1), 'назад по колу');
  Check(EditFind(B, 'вишня', True, False) and (B.Cursor.Line = 1), 'з рег╕стром лише мала');
  Check(EditFind(B, 'end', False, False) and (B.Cursor.Line = 2), 'латиниця');
  Check(not EditFind(B, 'груша', False, False) and not EditFind(B, '', False, False),
    'нема або порожньо');
  Fresh('aa bb aa');
  Check(EditFind(B, 'aa', True, False) and (B.Anchor.Col = 0) and
    EditFind(B, 'aa', True, False) and (B.Anchor.Col = 6) and
    EditFind(B, 'aa', True, False) and (B.Anchor.Col = 0), 'два входження в рядку по колу');

  Fuzz;

  { великий текст: 100 тисяч рядк╕в }
  L := TStringList.Create;
  for I := 1 to 100000 do
    L.Add('  Writeln(''рядок ' + IntToStr(I) + ''');');
  Big := L.Text;
  L.Free;
  T0 := GetTickCount64;
  Fresh(Big);
  At(50000, 0);
  for I := 1 to 200 do
  begin
    EditType(B, 'я');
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
  EditInsert(B, '{ к╕нець }');
  Check((EditSaveFile(Path, B) = '') and not EditModified(B), 'файл записано');
  Check((EditLoadFile(Path, B) = '') and (EditGetText(B) = S + '{ к╕нець }'), 'прочитане назад');
  Check(not FileExists(Path + '.vy-tmp'), 'тимчасового файла не лишилось');
  Check((EditLoadFile(Path + '.нема╓', B) <> '') and (EditGetText(B) = S + '{ к╕нець }'),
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
