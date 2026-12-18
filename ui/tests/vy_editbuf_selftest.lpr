{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест байтового буфера KOI8-U: позиції, виділення, скасування, пошук і файлові байти. }
program vy_editbuf_selftest;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  SysUtils, Classes, vy_editbuf, vy_editfile, fpwidestring, cpkoi8_u;

var
  Checks, Fails: LongInt;
  B: TEditBuf;

procedure Check(Ok: Boolean; const Name: string);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Fails);
    WriteLn('НЕ ПРОЙШЛО: ', Name);
  end;
end;

function ByteText(const Values: array of Byte): TKoi8UString;
var
  I: LongInt;
begin
  SetLength(Result, Length(Values));
  for I := 0 to High(Values) do
    Result[I + 1] := AnsiChar(Values[I]);
end;

function AllBytes: TKoi8UString;
var
  I: LongInt;
begin
  SetLength(Result, 256);
  for I := 0 to 255 do
    Result[I + 1] := AnsiChar(I);
end;

function HighBytes: TKoi8UString;
var
  I: LongInt;
begin
  SetLength(Result, 128);
  for I := 0 to 127 do
    Result[I + 1] := AnsiChar(I + 128);
end;

{ Використовуємо штатну FPC-таблицю cpkoi8_u й Unicode manager fpwidestring.
  Тут немає локальної таблиці KOI8-U або ручного перерахунку українських літер. }
function FoldKoi8U(const S: TKoi8UString): TKoi8UString;
var
  U: UnicodeString;
begin
  U := UnicodeString(S);
  U := System.LowerCase(U);
  Result := TKoi8UString(U);
end;

procedure Fresh(const Text: TKoi8UString);
begin
  EditSetText(B, Text);
end;

procedure At(Line, Col: LongInt);
begin
  EditMoveTo(B, EditPos(Line, Col), False);
end;

procedure Typing(const S: TKoi8UString);
var
  I: LongInt;
begin
  { У KOI8-U кожен байт є окремим натисканням/позицією. }
  for I := 1 to Length(S) do
    EditType(B, Copy(S, I, 1));
end;

procedure Roundtrip(const Text: TKoi8UString; const Name: string);
begin
  Fresh(Text);
  Check(EditGetText(B) = Text, 'байт у байт: ' + Name);
end;

function Fragment(Index: LongInt): TKoi8UString;
begin
  case Index of
    0: Result := 'a';
    1: Result := ByteText([$A7]);
    2: Result := ' ';
    3: Result := #10;
    4: Result := 'xyz';
    5: Result := ByteText([$AD]) + #10 + ByteText([$A4]);
    6: Result := '';
  else
    Result := ByteText([$FF]);
  end;
end;

procedure Fuzz;
var
  Start, FinalText: TKoi8UString;
  I, Steps, Round, N: LongInt;
begin
  RandSeed := 1472;
  for Round := 1 to 40 do
  begin
    Start := ByteText([$CF,$C4,$C9,$CE]) + #13#10 +
      ByteText([$C4,$D7,$C1]) + #10 +
      ByteText([$D4,$D2,$C9]) + #13#10;
    Fresh(Start);
    for Steps := 1 to 60 do
    begin
      EditMoveTo(B, EditPos(Random(EditLineCount(B)), Random(20)), False);
      if Random(3) = 0 then
        EditMoveTo(B, EditPos(Random(EditLineCount(B)), Random(20)), True);
      case Random(4) of
        0: EditBackspace(B);
        1: EditDelete(B);
      else
        EditInsert(B, Fragment(Random(8)));
      end;
    end;
    FinalText := EditGetText(B);
    while EditUndo(B) do ;
    Check(EditGetText(B) = Start,
      'випадкові правки: скасування всього, раунд ' + IntToStr(Round));
    while EditRedo(B) do ;
    Check(EditGetText(B) = FinalText,
      'випадкові правки: повторення всього, раунд ' + IntToStr(Round));
    N := 0;
    for I := 0 to EditLineCount(B) - 1 do
      if Pos(#10, EditLineText(B, I)) > 0 then
        Inc(N);
    Check(N = 0, 'у рядку немає перенесення, раунд ' + IntToStr(Round));
  end;
end;

var
  I: LongInt;
  T0: QWord;
  Big, Path: string;
  S: TKoi8UString;
  L: TStringList;
  F: TFileStream;
  HighText: TKoi8UString;

begin
  Checks := 0;
  Fails := 0;
  EditSetFoldHandler(@FoldKoi8U);

  Roundtrip('', 'порожній');
  Roundtrip('a'#10'b'#10, 'LF з кінцевим перенесенням');
  Roundtrip('a'#13#10'b', 'CRLF без кінцевого перенесення');
  Roundtrip('a'#13#10'b'#10'c'#13'd'#13#10, 'змішані кінці й самотній CR');
  Roundtrip(ByteText([$EF,$BB,$BF]) + 'program x;'#10,
    'байти на зразок UTF-8 BOM лишаються звичайними даними');
  Roundtrip(ByteText([$C3,$80,$FF]) + #10,
    'усі значення старшої половини лишаються незмінними');
  Roundtrip(AllBytes, 'усі 256 байтів без перекодування');
  Check(not EditHasBadUtf8(B), 'KOI8-U не має поняття зіпсованого UTF-8 байта');

  { У KOI8-U 128 старших байтів — 128 позицій, без меж UTF-8. }
  HighText := HighBytes;
  Fresh(HighText);
  Check((EditColumn(B, EditPos(0, 128)) = 128) and (Length(EditLineText(B, 0)) = 128),
    'усі старші байти рахуються окремими позиціями');
  At(0, 0);
  for I := 1 to 128 do
    EditRight(B, False);
  Check(B.Cursor.Col = 128, '128 кроків праворуч проходять 128 байтів');
  EditBackspace(B);
  Check(EditGetText(B) = Copy(HighText, 1, 127),
    'Backspace вилучає рівно один старший байт');

  { Українські літери — однобайтові; каретка працює з кожною позицією окремо. }
  Fresh(ByteText([$A7,$D6,$C1,$CB])); { їжак }
  EditEnd(B, False);
  Check((B.Cursor.Col = 4) and (EditColumn(B, B.Cursor) = 4),
    'колонка відповідає кількості KOI8-U байтів');
  EditBackspace(B);
  Check(EditGetText(B) = ByteText([$A7,$D6,$C1]),
    'Backspace вилучає один KOI8-U байт');
  At(0, 0);
  EditDelete(B);
  Check(EditGetText(B) = ByteText([$D6,$C1]), 'Delete вилучає один байт');
  At(0, 1);
  Check(B.Cursor.Col = 1, 'позиція не пересувається до межі UTF-8');
  EditRight(B, False);
  Check(B.Cursor.Col = 2, 'Right переходить на один байт');

  { Рядки та збереження LF/CRLF. }
  Fresh(ByteText([$C1,$C2]) + #10 + ByteText([$D7,$C7]));
  At(1, 0);
  EditBackspace(B);
  Check((EditGetText(B) = ByteText([$C1,$C2,$D7,$C7])) and
    (B.Cursor.Col = 2), 'Backspace зшиває рядки за байтовою позицією');
  EditInsert(B, #10);
  Check(EditGetText(B) = ByteText([$C1,$C2]) + #10 + ByteText([$D7,$C7]),
    'Enter розрізає рядок');
  Fresh('a'#13#10'b');
  EditDocEnd(B, False);
  EditInsert(B, #10'c');
  Check(EditGetText(B) = 'a'#13#10'b'#13#10'c',
    'новий рядок бере кінець файла');

  { Виділення, вирізання, вставка. }
  Fresh(ByteText([$CF,$C4,$C9,$CE]) + ' ' + ByteText([$C4,$D7,$C1]) +
    #10 + ByteText([$D4,$D2,$C9]));
  At(0, 5);
  EditMoveTo(B, EditPos(1, 2), True);
  Check(EditSelectedText(B) = ByteText([$C4,$D7,$C1]) + #10 + ByteText([$D4,$D2]),
    'виділення через рядки має байтові межі');
  S := EditSelectedText(B);
  EditBackspace(B);
  Check(EditGetText(B) = ByteText([$CF,$C4,$C9,$CE]) + ' ' + ByteText([$C9]),
    'виділене стерто');
  EditInsert(B, S);
  Check(EditGetText(B) = ByteText([$CF,$C4,$C9,$CE]) + ' ' +
    ByteText([$C4,$D7,$C1]) + #10 + ByteText([$D4,$D2,$C9]),
    'виділення вставлено без зміни байтів');
  EditSelectAll(B);
  EditType(B, 'x');
  Check(EditGetText(B) = 'x', 'Ctrl+A та набір замінюють документ');
  Check(EditUndo(B) and
    (EditGetText(B) = ByteText([$CF,$C4,$C9,$CE]) + ' ' +
     ByteText([$C4,$D7,$C1]) + #10 + ByteText([$D4,$D2,$C9])) and
    EditHasSelection(B), 'скасування повертає й виділення');

  { Набір з клавіатури скасовується за словами, а не за кожним байтом. }
  Fresh('');
  Typing(ByteText([$D0,$D2,$C9,$D7,$A6,$D4]) + ' ' +
    ByteText([$D3,$D7,$A6,$D4,$C5]));
  Check(EditUndo(B) and
    (EditGetText(B) = ByteText([$D0,$D2,$C9,$D7,$A6,$D4]) + ' '),
    'спершу скасовується друге слово');
  Check(EditUndo(B) and (EditGetText(B) = ''), 'потім перше слово');
  Check(not EditUndo(B), 'далі нема чого скасовувати');
  Check(EditRedo(B) and EditRedo(B) and
    (EditGetText(B) = ByteText([$D0,$D2,$C9,$D7,$A6,$D4]) + ' ' +
     ByteText([$D3,$D7,$A6,$D4,$C5])), 'повторення обох слів');
  EditUndo(B);
  Typing('!');
  Check(not EditRedo(B), 'нова правка стирає повторення');
  Fresh('');
  Typing('ab');
  At(0, 0);
  At(0, 2);
  Typing('cd');
  Check(EditUndo(B) and (EditGetText(B) = 'ab'),
    'рух каретки розділяє набір');

  { Позначка «змінено». }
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
  Check((not EditModified(B)) and (EditGetText(B) = 'ba'),
    'назад до збереженого');

  { Межа історії: найстаріше забувається. }
  Fresh('');
  for I := 1 to UndoMax + 5 do
    EditInsert(B, 'x');
  I := 0;
  while EditUndo(B) do
    Inc(I);
  Check((I = UndoMax) and (EditGetText(B) = 'xxxxx') and EditModified(B),
    'межа історії');

  { Вгору й вниз пам'ятають бажану байтову колонку. }
  Fresh('abcdefghi'#10'xy'#10'more long');
  At(0, 0);
  for I := 1 to 6 do
    EditRight(B, False);
  EditDown(B, False, 1);
  Check(EditColumn(B, B.Cursor) = 2, 'короткий рядок: у кінець');
  EditDown(B, False, 1);
  Check(EditColumn(B, B.Cursor) = 6, 'далі відновлюється шоста позиція');
  EditUp(B, False, 100);
  Check(B.Cursor.Line = 0, 'вгору за край: перший рядок');

  { Слова: усі байти KOI8-U зі старшим бітом належать до слова. }
  Fresh('  if ' + ByteText([$A7,$D6,$C1,$CB]) + '_1 then');
  EditEnd(B, False);
  EditWordLeft(B, False);
  Check(EditColumn(B, B.Cursor) = 12, 'слово ліворуч');
  EditWordLeft(B, False);
  Check(EditColumn(B, B.Cursor) = 5, 'KOI8-U літера з підкресленням це одне слово');
  EditHome(B, False);
  Check(B.Cursor.Col = 2, 'Home: до тексту');
  EditHome(B, False);
  Check(B.Cursor.Col = 0, 'Home удруге: на початок');
  EditWordRight(B, False);
  Check(B.Cursor.Col = 2, 'слово праворуч');

  { Пошук без регістру через Unicode manager штатного FPC RTL. }
  Fresh(ByteText([$F7,$C9,$DB,$CE,$D1]) + ' ' +
    ByteText([$C3,$D7,$A6,$D4,$C5]) + #10 +
    ByteText([$D7,$C9,$DB,$CE,$D1]) + ' ' +
    ByteText([$DA,$D2,$A6,$A4]) + #10 + 'END');
  Check(EditFind(B, ByteText([$D7,$C9,$DB,$CE,$D1]), False, False) and
    (B.Anchor.Line = 0) and
    (EditSelectedText(B) = ByteText([$F7,$C9,$DB,$CE,$D1])),
    'пошук KOI8-U без регістру кирилиці');
  Check(EditFind(B, ByteText([$D7,$C9,$DB,$CE,$D1]), False, False) and
    (B.Cursor.Line = 1), 'наступне входження');
  Check(EditFind(B, ByteText([$D7,$C9,$DB,$CE,$D1]), False, False) and
    (B.Cursor.Line = 0), 'пошук по колу');
  Check(EditFind(B, ByteText([$D7,$C9,$DB,$CE,$D1]), False, True) and
    (B.Cursor.Line = 1), 'пошук назад по колу');
  Check(EditFind(B, ByteText([$D7,$C9,$DB,$CE,$D1]), True, False) and
    (B.Cursor.Line = 1), 'пошук з урахуванням регістру');
  Check(EditFind(B, 'end', False, False) and (B.Cursor.Line = 2), 'латиниця');
  Check(not EditFind(B, ByteText([$C7,$D2,$D5,$DB,$C1]), False, False) and
    not EditFind(B, '', False, False), 'відсутній або порожній пошук');

  Fresh(ByteText([$B4,$B6,$B7,$BD]));
  Check(EditFind(B, ByteText([$A4,$A6,$A7,$AD]), False, False) and
    (EditSelectedText(B) = ByteText([$B4,$B6,$B7,$BD])),
    'FPC Unicode manager зводить усі чотири українські пари KOI8-U');
  Fresh('aa bb aa');
  Check(EditFind(B, 'aa', True, False) and (B.Anchor.Col = 0) and
    EditFind(B, 'aa', True, False) and (B.Anchor.Col = 6) and
    EditFind(B, 'aa', True, False) and (B.Anchor.Col = 0),
    'два входження в рядку по колу');

  Fuzz;

  { Великий текст: 100 тисяч рядків і 400 змін/скасувань. }
  L := TStringList.Create;
  for I := 1 to 100000 do
    L.Add('  Writeln(''line ' + IntToStr(I) + ''');');
  Big := L.Text;
  L.Free;
  T0 := GetTickCount64;
  Fresh(TKoi8UString(Big));
  At(50000, 0);
  for I := 1 to 200 do
  begin
    EditType(B, ByteText([$A4]));
    EditInsert(B, #10);
  end;
  for I := 1 to 400 do
    EditUndo(B);
  Check(EditGetText(B) = TKoi8UString(Big),
    'великий файл: цілий після 400 правок і скасувань');
  WriteLn('100 тисяч рядків, 400 правок: ', GetTickCount64 - T0, ' мс');
  Check(GetTickCount64 - T0 < 20000, 'великий файл: без помітних затримок');

  { Файловий інтерфейс читає та записує KOI8-U байти без перекодування. }
  Path := IncludeTrailingPathDelimiter(GetTempDir) + 'vy-edit-' +
    IntToStr(GetProcessID) + '.pas';
  F := TFileStream.Create(Path, fmCreate);
  S := 'program x;'#13#10'begin end.'#13#10;
  F.WriteBuffer(S[1], Length(S));
  F.Free;
  EditInit(B);
  Check((EditLoadFile(Path, B) = '') and (EditLineCount(B) = 3),
    'файл прочитано');
  EditDocEnd(B, False);
  EditInsert(B, '{ end }');
  Check((EditSaveFile(Path, B) = '') and not EditModified(B),
    'файл записано атомарно');
  Check((EditLoadFile(Path, B) = '') and
    (EditGetText(B) = S + '{ end }'), 'KOI8-U байти читаються назад');
  Check(not FileExists(Path + '.vy-tmp'), 'тимчасового файла не лишилось');
  Check((EditLoadFile(Path + '.немає', B) <> '') and
    (EditGetText(B) = S + '{ end }'), 'відсутній файл: буфер цілий');
  Check(EditSaveFile(Path + '.немає' + PathDelim + 'x', B) <> '',
    'запис у нікуди: помилка');
  DeleteFile(Path);

  if Fails = 0 then
    WriteLn('vy_editbuf: усі ', Checks, ' перевірок пройшли')
  else
  begin
    WriteLn('vy_editbuf: не пройшло ', Fails, ' з ', Checks);
    Halt(1);
  end;
end.
