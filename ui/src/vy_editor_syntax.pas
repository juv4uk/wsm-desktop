{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Листочок і Кісточка: перевірка синтаксису прямо в буфері редактора, без файла
  й без дочірнього процесу. Редактор про компілятор не знає: він отримує лише
  функцію перевірки, яку ставить EditorSyntaxInstall. Кісточка розуміє
  підмножину Pascal, тому відмова означає «Кісточка цього не бере», а не
  обов'язково помилку для FPC. }
unit vy_editor_syntax;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

interface

procedure EditorSyntaxInstall;

implementation

uses
  vy_editor, kistochka_parser;

function ErrorName(Code: TParseErrorCode): string;
begin
  case Code of
    peNone: Result := 'невідома відмова';
    peLexical: Result := 'незрозумілий символ або незакритий рядок';
    peForbiddenConstruct: Result := 'заборонена конструкція';
    peUnexpectedToken: Result := 'неочікуваний елемент';
    peExpectedIdentifier: Result := 'очікувалося ім''я';
    peExpectedType: Result := 'очікувався тип';
    peExpectedStatement: Result := 'очікувався оператор';
    peTrailingInput: Result := 'зайвий текст після кінця';
    peAstFailure: Result := 'завелика програма для дерева';
    peNestingLimit: Result := 'забагато вкладень';
  end;
end;

function Check(const Source: string; out Line, Column: LongInt;
  out Message: string): Boolean;
var
  Error: TParseError;
begin
  Line := 0;
  Column := 0;
  Message := '';
  Result := ParseSource(PChar(Source), Length(Source), Error);
  if Result then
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
