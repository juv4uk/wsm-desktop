{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вікно діаграми Вірта для редактора: слово під курсором і його діаграма.
  Виділено з vy_editor, щоб той лишався про текст і вікно. Власна сітка
  діаграми теж тут: панель діагностики типізована під TFpcDiagnostic, і
  діаграму туди не покладеш. Буфер редактора беремо через EditorBuffer -
  це його публічний API, тож циклу юнітів немає: vy_editor тягне цей юніт
  лише в implementation. }
unit vy_editor_diagram;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_region;

{ Слово під курсором: літери, цифри й підкреслення. }
function EditorWordAtCursor: string;

{ Показує діаграму Вірта для слова під курсором в окремому вікні.
  Status - рядок стану редактора: сюди пишемо, що сталося. }
procedure EditorShowDiagram(var Wm: TWm; var Damage: TRegion; var Status: string);

implementation

uses
  vy_text, vy_cells, vy_editbuf, vy_wm_core, vy_editor, vy_wirth;

var
  { Сітка вікна діаграми: поверхня вказує на неї, тому це змінна юніта,
    а не локальна. }
  DiagramGrid: TCellGrid;
  DiagramShown: Boolean = False;

function EditorWordAtCursor: string;
var
  LineText, Word: string;
  LineNo, Col, I, First, Last, Count: LongInt;
begin
  EditorWordAtCursor := '';
  Count := EditLineCount(EditorBuffer^);
  LineNo := EditorBuffer^.Cursor.Line;
  if (Count < 1) or (LineNo < 1) or (LineNo > Count) then
    Exit;
  LineText := EditLineText(EditorBuffer^, LineNo);
  if LineText = '' then
    Exit;
  Col := EditorBuffer^.Cursor.Col;
  if Col < 1 then
    Col := 1;
  if Col > Length(LineText) then
    Col := Length(LineText);
  First := Col;
  while (First > 1) and (LineText[First - 1] > ' ') do
    Dec(First);
  Last := Col;
  while (Last < Length(LineText)) and (LineText[Last + 1] > ' ') do
    Inc(Last);
  Word := '';
  for I := First to Last do
    if (LineText[I] >= 'A') or (LineText[I] = '_') or (LineText[I] >= 'a') then
      Word := Word + LineText[I];
  EditorWordAtCursor := Word;
end;

{ Показує діаграму Вірта для слова під курсором в окремому вікні.
  Панель діагностики не годиться: вона типізована під TFpcDiagnostic. }
procedure EditorShowDiagram(var Wm: TWm; var Damage: TRegion; var Status: string);
var
  Word, Rule, Diagram: string;
  Table: TWirthTable;
  Lines: array[0..2] of string;
  I, Row, Limit: LongInt;
begin
  Word := EditorWordAtCursor;
  if Word = '' then
  begin
    Status := 'Поставте курсор на слово мови';
    Exit;
  end;
  Rule := WirthRuleForKeyword(Word);
  if Rule = '' then
  begin
    Status := '"' + Word + '" не має діаграми';
    Exit;
  end;
  WirthInit(Table);
  Diagram := WirthFind(Table, Rule);
  if Diagram = '' then
  begin
    Status := 'Діаграми для "' + Rule + '" немає';
    Exit;
  end;
  Lines[0] := Word + ' -> ' + Rule;
  Lines[1] := WirthRuleText(Rule, '');
  Lines[2] := Diagram;
  if not DiagramShown then
  begin
    GridInit(DiagramGrid, 78, 12);
    DiagramShown := True;
    WmAddSurface(Wm, 6, 6, @DiagramGrid, 'Діаграма Вірта', AppEditor);
  end;
  GridClear(DiagramGrid);
  Limit := DiagramGrid.Rows;
  if Limit > 3 then
    Limit := 3;
  for I := 0 to Limit - 1 do
  begin
    Row := I;
    if Lines[I] = '' then
      Continue;
    if I = 0 then
      GridText(DiagramGrid, 0, Row, FitTextCells(Lines[I], DiagramGrid.Cols), AttrBold)
    else
      GridText(DiagramGrid, 0, Row, FitTextCells(Lines[I], DiagramGrid.Cols), AttrDim);
  end;
  Status := 'Діаграма: ' + Rule;
end;

end.
