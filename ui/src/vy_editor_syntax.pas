{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Листочок і Кісточка: перевірка синтаксису прямо в буфері редактора, без файла
  й без дочірнього процесу. Редактор про компілятор не знає: він отримує лише
  функцію перевірки, яку ставить EditorSyntaxInstall. Кісточка розуміє
  підмножину Pascal, тому відмова означає «Кісточка цього не бере», а не
  обов'язково помилку для FPC. }
unit vy_editor_syntax;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

procedure EditorSyntaxInstall;

implementation

uses
  vy_editor, kistochka_parser;

function ErrorName(Code: TParseErrorCode): string;
begin
  case Code of
    peNone: ErrorName := 'невідома відмова';
    peLexical: ErrorName := 'незрозумілий символ або незакритий рядок';
    peForbiddenConstruct: ErrorName := 'заборонена конструкція';
    peUnexpectedToken: ErrorName := 'неочікуваний елемент';
    peExpectedIdentifier: ErrorName := 'очікувалося ім''я';
    peExpectedType: ErrorName := 'очікувався тип';
    peExpectedStatement: ErrorName := 'очікувався оператор';
    peTrailingInput: ErrorName := 'зайвий текст після кінця';
    peAstFailure: ErrorName := 'завелика програма для дерева';
    peNestingLimit: ErrorName := 'забагато вкладень';
  end;
end;

function Check(const Source: string; var Line, Column: LongInt;
  var Message: string): Boolean;
var
  Error: TParseError;
begin
  Line := 0;
  Column := 0;
  Message := '';
  Check := ParseSource(PChar(Source), Length(Source), Error);
  if Check then
    Exit;
  Line := Error.Line;
  Column := Error.Column;
  Message := ErrorName(Error.Code);
end;

procedure EditorSyntaxInstall;
begin
  EditorSetSyntaxCheck(@Check);
end;

end.
