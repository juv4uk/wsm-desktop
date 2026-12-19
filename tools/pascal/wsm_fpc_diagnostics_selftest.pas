{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program wsm_fpc_diagnostics_selftest;
{$mode objfpc}{$H+}{$codepage utf8}
uses SysUtils, wsm_pascal_ua, wsm_fpc_diagnostics;
var
  Fails, Checks: LongInt;
  D: TFpcDiag;
  Src, Gen, Msg: RawByteString;
  Map: TProjectionMap;
  Ids: TIdentifierMap;
  ErrAt: SizeInt;
  SOff, SLine, SCol: LongInt;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

begin
  Fails := 0; Checks := 0;
  WriteLn('== Розб╕р виводу FPC ==');

  Check('звичайна помилка',
    ParseFpcLine('prog.pas(12,34) Error: identifier not found', D) and
    (D.FileName = 'prog.pas') and (D.Line = 12) and (D.Column = 34) and
    (D.Kind = dkError) and (D.Message = 'identifier not found'));

  Check('кириличний шлях',
    ParseFpcLine('програма/вишня.pas(3,7) Fatal: unexpected end', D) and
    (D.FileName = RawByteString('програма/вишня.pas')) and (D.Line = 3) and
    (D.Kind = dkFatal));

  Check('без колонки',
    ParseFpcLine('a.pas(9) Warning: unused variable', D) and
    (D.Line = 9) and (D.Column = 0) and (D.Kind = dkWarning));

  Check('без позиц╕╖',
    ParseFpcLine('Fatal: Can''t find unit system', D) and
    (D.Line = 0) and (D.Kind = dkFatal) and
    (D.Message = 'Can''t find unit system'));

  Check('не д╕агностика - заголовок',
    not ParseFpcLine('Free Pascal Compiler version 3.3.1', D));

  Check('порожн╕й рядок', not ParseFpcLine('', D));

  Check('Note ╕ Hint',
    ParseFpcLine('x.pas(1,1) Note: щось', D) and (D.Kind = dkNote) and
    ParseFpcLine('x.pas(1,1) Hint: щось', D) and (D.Kind = dkHint));

  { СПРАВЖН╤Й вив╕д FPC 3.3.1, знятий ╕з живого прогону:
    згенеровано ProjectPascalUA, з╕брано fpc, ось що в╕н надрукував. }
  Check('справжн╕й FPC: помилка з позиц╕╓ю',
    ParseFpcLine('gen.pas(3,3) Error: Identifier not found "wsmua_x"', D) and
    (D.FileName = 'gen.pas') and (D.Line = 3) and (D.Column = 3) and
    (D.Kind = dkError));
  Check('справжн╕й FPC: Fatal ╕з позиц╕╓ю без колонки',
    ParseFpcLine('gen.pas(5) Fatal: There were 1 errors compiling module, stopping', D) and
    (D.Line = 5) and (D.Column = 0) and (D.Kind = dkFatal));
  Check('справжн╕й FPC: Fatal без позиц╕╖',
    ParseFpcLine('Fatal: Compilation aborted', D) and
    (D.Line = 0) and (D.Kind = dkFatal));

  { ОСТАННЯ ЛАНКА: справжн╕й рядок fpc 'gen.pas(3,3)' -> координати
    у тому укра╖нському джерел╕, з якого в╕н згенерований. }
  Src := 'program Тест;' + #10 + 'begin' + #10 + '  нев╕доме := 1;' + #10 + 'end.' + #10;
  if ProjectPascalUA(Src, Gen, Map, Ids, ErrAt, Msg) then
  begin
    if ParseFpcLine('gen.pas(3,3) Error: Identifier not found "wsmua_x"', D) then
    begin
      SOff := SourceOffsetForGeneratedLineColumn(Gen, Map, D.Line, D.Column, Length(Src));
      OffsetToLineColumn(Src, SOff, SLine, SCol);
      Check('справжня помилка fpc 3:3 -> рядок 3 укра╖нського джерела',
        SLine = 3);
    end
    else
      Check('справжня помилка fpc роз╕брана', False);
  end
  else
    Check('про╓кц╕я для останньо╖ ланки', False);

  { зсув -> рядок ╕ стовпець }
  D.Line := 0;
  OffsetToLineColumn('аб' + #10 + 'вг', 1, D.Line, D.Column);
  Check('зсув 1 -> 1:1', (D.Line = 1) and (D.Column = 1));
  OffsetToLineColumn('аб' + #10 + 'вг', 6, D.Line, D.Column);
  Check('п╕сля переводу рядка -> 2:1', (D.Line = 2) and (D.Column = 1));
  OffsetToLineColumn('abc', 3, D.Line, D.Column);
  Check('трет╕й байт -> 1:3', (D.Line = 1) and (D.Column = 3));

  { Ц╕лий ланцюг: укра╖нське джерело -> про╓кц╕я -> "помилка FPC"
    у згенерованому -> назад у координати укра╖нського файлу. }
  Src := 'якщо ╕стина тод╕ к╕нець' + #10;
  if ProjectPascalUA(Src, Gen, Map, Ids, ErrAt, Msg) then
  begin
    SOff := SourceOffsetForGeneratedLineColumn(Gen, Map, 1, 1, Length(Src));
    OffsetToLineColumn(Src, SOff, SLine, SCol);
    Check('ланцюг: початок згенерованого -> початок джерела',
      (SLine = 1) and (SCol = 1));
  end
  else
    Check('ланцюг: про╓кц╕я укра╖нського джерела', False);

  WriteLn;
  WriteLn('Перев╕рок: ', Checks, ', провал╕в: ', Fails);
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
