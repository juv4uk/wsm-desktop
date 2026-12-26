{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Текстовий буфер редактора: KOI8-U, байтові позиції, виділення, скасування, пошук, файли. }
program vy_editbuf_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, Classes, vy_utf8, vy_editbuf, vy_editfile;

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
  Start, P: LongInt;
  Raw: RawByteString;
begin
  Raw := RawByteString(S);
  P := 1;
  while P <= Length(Raw) do
  begin
    Start := P;
    NextUtf8CodePoint(Raw, P);
    EditType(B, Copy(S, Start, P - Start));
  end;
end;

procedure Roundtrip(const Text, Name: string);
begin
  Fresh(Text);
  Check(EditGetText(B) = Text, 'байт у байт: ' + Name);
end;

{ Випадкові правки: зміст мусить збігатися з тим, що дає склеювання рядків, а скасування
  всього повертає початковий текст. }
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
    Check(EditGetText(B) = Start, 'випадкові правки: скасування всього, раунд ' + IntToStr(Round));
    while EditRedo(B) do ;
    Check(EditGetText(B) = Snap[0], 'випадкові правки: повторення всього, раунд ' + IntToStr(Round));
    { межі рядків не порушені; будь-який байт може стояти окремо }
    for I := 0 to EditLineCount(B) - 1 do
      if Pos(#10, EditLineText(B, I)) > 0 then
        Inc(N);
    Check(N = 0, 'у рядку немає перенесення, раунд ' + IntToStr(Round));
  end;
end;

procedure TestUtf8Positions;
var
  P: TEditPos;
begin
  Fresh('Жї');
  Check(Length(EditGetText(B)) = 4, 'дві кириличні літери займають чотири UTF-8 байти');
  P := EditPosAtColumn(B, 0, 1);
  Check(P.Col = 0, 'байтова колонка всередині символу зсувається на його початок');
  At(0, 1);
  Check(B.Cursor.Col = 0, 'EditMoveTo не залишає курсор усередині UTF-8 символу');
  EditRight(B, False);
  Check(B.Cursor.Col = 2, 'Right переходить через повний UTF-8 символ');
  EditRight(B, False);
  Check(B.Cursor.Col = 4, 'Right доходить до кінця двобайтової літери');
  EditBackspace(B);
  Check((EditGetText(B) = 'Ж') and (B.Cursor.Col = 2),
    'Backspace видаляє одну цілу кодову точку');

  Fresh('Жї');
  At(0, 0);
  EditDelete(B);
  Check(EditGetText(B) = 'ї', 'Delete видаляє одну цілу кодову точку');
end;

var
  I: LongInt;
  T0: QWord;
  Big, Path, S: string;
  L: TStringList;
  F: TFileStream;
  Found: Boolean;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Checks := 0;
  Fails := 0;

  Roundtrip('', 'порожній');
  Roundtrip('a'#10'b'#10, 'LF з кінцевим переносом');
  Roundtrip('a'#13#10'b', 'CRLF без кінцевого');
  Roundtrip('a'#13#10'b'#10'c'#13'd'#13#10, 'мішані кінці й самотній CR');
  SetLength(S, 256);
  for I := 0 to 255 do S[I + 1] := Chr(I);
  Roundtrip(S, 'усі 256 байтів KOI8-U без змін');
  Roundtrip(#$EF#$BB#$BF'program x;'#10, 'байти UTF-8 BOM зберігаються як вміст');

  { Український текст редактора — UTF-8; курсор і виділення стоять на межах кодових точок. }
  Fresh('їжак');
  EditEnd(B, False);
  Check((B.Cursor.Col = 8) and (EditColumn(B, B.Cursor) = 8),
    'колонка рахує байти UTF-8, а не кількість літер');
  EditBackspace(B);
  Check(EditGetText(B) = 'їжа', 'Backspace стирає одну цілу UTF-8 кодову точку');
  At(0, 0);
  EditDelete(B);
  Check(EditGetText(B) = 'жа', 'Delete стирає одну цілу UTF-8 кодову точку');
  At(0, 1);
  Check(B.Cursor.Col = 0, 'позиція всередині UTF-8 символу зсувається на його початок');
  EditRight(B, False);
  Check(B.Cursor.Col = 2, 'крок праворуч проходить цілу UTF-8 кодову точку');
  Fresh('єіїґЄІЇҐ');
  Check(EditGetText(B) = 'єіїґЄІЇҐ',
    'вісім українських літер RFC 2319 збережено у UTF-8');
  Fresh('єіїґ');
  Check(EditFind(B, 'ЄІЇҐ', False, False) and
    (EditSelectedText(B) = 'єіїґ'),
    'пошук без регістру для Є/є, І/і, Ї/ї та Ґ/ґ');

  { рядки }
  Fresh('аб'#10'вг');
  At(1, 0);
  EditBackspace(B);
  Check((EditGetText(B) = 'абвг') and (B.Cursor.Col = 4), 'Backspace зшиває рядки UTF-8');
  EditInsert(B, #10);
  Check(EditGetText(B) = 'аб'#10'вг', 'Enter розрізає UTF-8 рядок');
  Fresh('a'#13#10'b');
  EditDocEnd(B, False);
  EditInsert(B, #10'c');
  Check(EditGetText(B) = 'a'#13#10'b'#13#10'c', 'новий рядок бере кінець файла');

  { виділення, вирізання, вставка }
  Fresh('один два'#10'три');
  { Колонка TEditPos - байтовий зсув UTF-8, не номер символа: 'один ' це
    9 байтів, тож 'д' починається з 9, а 'т' займає байти 1..2. }
  At(0, 9);
  EditMoveTo(B, EditPos(1, 2), True);
  Check(EditSelectedText(B) = 'два'#10'т', 'виділення через рядки UTF-8');
  S := EditSelectedText(B);
  EditBackspace(B);
  Check(EditGetText(B) = 'один ри', 'виділене стерто');
  EditInsert(B, S);
  Check(EditGetText(B) = 'один два'#10'три', 'вставлене назад');
  EditSelectAll(B);
  EditType(B, 'x');
  Check(EditGetText(B) = 'x', 'набір замінює виділення');
  Check(EditUndo(B) and (EditGetText(B) = 'один два'#10'три') and EditHasSelection(B),
    'скасування повертає й виділення');

  { скасування набору словами }
  Fresh('');
  Typing('привіт світе');
  Check(EditUndo(B) and (EditGetText(B) = 'привіт '), 'спершу друге слово');
  Check(EditUndo(B) and (EditGetText(B) = ''), 'потім перше');
  Check(not EditUndo(B), 'далі нема чого');
  Check(EditRedo(B) and EditRedo(B) and
    (EditGetText(B) = 'привіт світе'), 'повторення');
  EditUndo(B);
  Typing('!');
  Check(not EditRedo(B), 'нова правка стирає повторення');
  Fresh('');
  Typing('ab');
  At(0, 0);
  At(0, 2);
  Typing('cd');
  Check(EditUndo(B) and (EditGetText(B) = 'ab'), 'рух курсора розділяє набір');

  { позначка "змінено" }
  Fresh('a');
  Check(not EditModified(B), 'щойно прочитаний не змінений');
  Typing('b');
  Check(EditModified(B), 'після набору змінений');
  EditUndo(B);
  Check(not EditModified(B), 'скасував усе: не змінений');
  EditRedo(B);
  EditMarkSaved(B);
  Typing('c');
  Check(EditModified(B), 'набір після збереження не зливається зі збереженим');
  EditUndo(B);
  Check((not EditModified(B)) and (EditGetText(B) = 'ba'), 'назад до збереженого');

  { межа історії: найстаріше забувається, і "не змінений" тоді неправда }
  Fresh('');
  for I := 1 to UndoMax + 5 do
    EditInsert(B, 'x');
  I := 0;
  while EditUndo(B) do
    Inc(I);
  Check((I = UndoMax) and (EditGetText(B) = 'xxxxx') and EditModified(B), 'межа історії');

  { вгору й вниз пам'ятають колонку }
  Fresh('longer line'#10'no'#10'longer');
  At(0, 0);
  for I := 1 to 6 do
    EditRight(B, False);
  EditDown(B, False, 1);
  Check(EditColumn(B, B.Cursor) = 2, 'короткий рядок: у кінець');
  EditDown(B, False, 1);
  Check(EditColumn(B, B.Cursor) = 6, 'далі знову шоста колонка');
  EditUp(B, False, 100);
  Check(B.Cursor.Line = 0, 'вгору за край: перший рядок');

  { слова й початок рядка }
  Fresh('  if їжак_1 then');
  EditEnd(B, False);
  EditWordLeft(B, False);
  Check(EditColumn(B, B.Cursor) = 16, 'слово ліворуч');
  EditWordLeft(B, False);
  Check(EditColumn(B, B.Cursor) = 5, 'кирилиця з підкресленням це одне слово');
  EditHome(B, False);
  Check(B.Cursor.Col = 2, 'Home: до тексту');
  EditHome(B, False);
  Check(B.Cursor.Col = 0, 'Home удруге: на початок');
  EditWordRight(B, False);
  Check(B.Cursor.Col = 2, 'слово праворуч');
  Fresh('a'#$A1'b');
  At(0, 3);
  EditWordLeft(B, False);
  Check(B.Cursor.Col = 2, 'не-UTF-8 байт не вважається літерою');

  { пошук }
  Fresh('Вишня цвіте'#10'вишня зріє'#10'END');
  Check(EditFind(B, 'вишня', False, False) and (B.Anchor.Line = 0) and
    (EditSelectedText(B) = 'Вишня'), 'пошук без регістру UTF-8');
  Check(EditFind(B, 'вишня', False, False) and (B.Cursor.Line = 1), 'наступне');
  Check(EditFind(B, 'вишня', False, False) and (B.Cursor.Line = 0), 'по колу');
  Check(EditFind(B, 'вишня', False, True) and (B.Cursor.Line = 1), 'назад по колу');
  Check(EditFind(B, 'вишня', True, False) and (B.Cursor.Line = 1), 'з регістром лише мала');
  Check(EditFind(B, 'end', False, False) and (B.Cursor.Line = 2), 'латиниця');
  Check(not EditFind(B, 'груша', False, False) and not EditFind(B, '', False, False),
    'нема або порожньо');
  Fresh('aa bb aa');
  Check(EditFind(B, 'aa', True, False) and (B.Anchor.Col = 0) and
    EditFind(B, 'aa', True, False) and (B.Anchor.Col = 6) and
    EditFind(B, 'aa', True, False) and (B.Anchor.Col = 0), 'два входження в рядку по колу');

  Fuzz;

  { великий текст: 100 тисяч рядків }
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
    EditType(B, 'ж');
    EditInsert(B, #10);
  end;
  for I := 1 to 400 do
    EditUndo(B);
  Check(EditGetText(B) = Big, 'великий файл: цілий після 400 правок і скасувань');
  WriteLn('100 тисяч рядків, 400 правок: ', GetTickCount64 - T0, ' мс');
  Check(GetTickCount64 - T0 < 20000, 'великий файл: без помітних затримок');

  { файли }
  Path := IncludeTrailingPathDelimiter(GetTempDir) + 'vy-edit-' + IntToStr(GetProcessID) + '.pas';
  F := TFileStream.Create(Path, fmCreate);
  S := 'program x;'#13#10'begin end.'#13#10;
  F.WriteBuffer(S[1], Length(S));
  F.Free;
  EditInit(B);
  Check((EditLoadFile(Path, B) = '') and (EditLineCount(B) = 3), 'файл прочитано');
  EditDocEnd(B, False);
  EditInsert(B, '{ кінець }');
  Check((EditSaveFile(Path, B) = '') and not EditModified(B), 'файл записано');
  Check((EditLoadFile(Path, B) = '') and (EditGetText(B) = S + '{ кінець }'), 'прочитане назад');
  Check(not FileExists(Path + '.vy-tmp'), 'тимчасового файла не лишилось');
  Check((EditLoadFile(Path + '.немає', B) <> '') and
    (EditGetText(B) = S + '{ кінець }'),
    'відсутній файл: помилка, буфер цілий');
  Check(EditSaveFile(Path + '.немає' + PathDelim + 'x', B) <> '', 'запис у нікуди: помилка');
  DeleteFile(Path);

  if Fails = 0 then
    WriteLn('vy_editbuf: усі ', Checks, ' перевірок пройшли')
  else
  begin
    WriteLn('vy_editbuf: не пройшло ', Fails, ' з ', Checks);
    Halt(1);
  end;
end.
