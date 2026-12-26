{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест: Листочок показує, де Кісточка спіткнулася, під час набору. }
program vy_editor_syntax_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  vy_editor, vy_editor_syntax, vy_editbuf;

var
  Failures: LongInt = 0;
  Line, Column: LongInt;
  Message: string;

procedure Check(Cond: Boolean; const What: string);
begin
  if Cond then
    Exit;
  Inc(Failures);
  WriteLn('FAIL ', What);
end;

procedure Put(const Text: string);
begin
  EditSetText(EditorBuffer^, Text);
end;

begin
  EditInit(EditorBuffer^);
  Put('program p;' + LineEnding + 'begin' + LineEnding + 'end.');
  Check(not EditorSyntaxProblem(Line, Column, Message), 'без встановлення мовчить');
  EditorSyntaxInstall;
  Check(not EditorSyntaxProblem(Line, Column, Message), 'правильна програма без зауважень');

  Put('program p;' + LineEnding + 'begin' + LineEnding + '  x := ;' + LineEnding + 'end.');
  Check(EditorSyntaxProblem(Line, Column, Message), 'пропущений вираз видно');
  Check(Line = 3, 'рядок помилки');
  Check((Column > 0) and (Message <> ''), 'стовпець і пояснення');

  Put('program p;' + LineEnding + 'begin' + LineEnding + 'end.');
  Check(not EditorSyntaxProblem(Line, Column, Message), 'виправлене зникає');
  Put('');
  Check(not EditorSyntaxProblem(Line, Column, Message), 'порожній буфер без зауважень');

  WriteLn('VY_EDITOR_SYNTAX_SELFTEST failures=', Failures);
  if Failures <> 0 then
    Halt(1);
end.
