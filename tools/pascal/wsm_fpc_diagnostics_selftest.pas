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
  WriteLn('== '#$F2#$CF#$DA#$C2#$A6#$D2' '#$D7#$C9#$D7#$CF#$C4#$D5' FPC ==');

  Check(#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C1' '#$D0#$CF#$CD#$C9#$CC#$CB#$C1'',
    ParseFpcLine('prog.pas(12,34) Error: identifier not found', D) and
    (D.FileName = 'prog.pas') and (D.Line = 12) and (D.Column = 34) and
    (D.Kind = dkError) and (D.Message = 'identifier not found'));

  Check(#$CB#$C9#$D2#$C9#$CC#$C9#$DE#$CE#$C9#$CA' '#$DB#$CC#$D1#$C8'',
    ParseFpcLine(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1'/'#$D7#$C9#$DB#$CE#$D1'.pas(3,7) Fatal: unexpected end', D) and
    (D.FileName = RawByteString(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1'/'#$D7#$C9#$DB#$CE#$D1'.pas')) and (D.Line = 3) and
    (D.Kind = dkFatal));

  Check(#$C2#$C5#$DA' '#$CB#$CF#$CC#$CF#$CE#$CB#$C9'',
    ParseFpcLine('a.pas(9) Warning: unused variable', D) and
    (D.Line = 9) and (D.Column = 0) and (D.Kind = dkWarning));

  Check(#$C2#$C5#$DA' '#$D0#$CF#$DA#$C9#$C3#$A6#$A7'',
    ParseFpcLine('Fatal: Can''t find unit system', D) and
    (D.Line = 0) and (D.Kind = dkFatal) and
    (D.Message = 'Can''t find unit system'));

  Check(#$CE#$C5' '#$C4#$A6#$C1#$C7#$CE#$CF#$D3#$D4#$C9#$CB#$C1' - '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB'',
    not ParseFpcLine('Free Pascal Compiler version 3.3.1', D));

  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'', not ParseFpcLine('', D));

  Check('Note '#$A6' Hint',
    ParseFpcLine('x.pas(1,1) Note: '#$DD#$CF#$D3#$D8'', D) and (D.Kind = dkNote) and
    ParseFpcLine('x.pas(1,1) Hint: '#$DD#$CF#$D3#$D8'', D) and (D.Kind = dkHint));

  { СПРАВЖН╤Й вив╕д FPC 3.3.1, знятий ╕з живого прогону:
    згенеровано ProjectPascalUA, з╕брано fpc, ось що в╕н надрукував. }
  Check(#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$A6#$CA' FPC: '#$D0#$CF#$CD#$C9#$CC#$CB#$C1' '#$DA' '#$D0#$CF#$DA#$C9#$C3#$A6#$A4#$C0'',
    ParseFpcLine('gen.pas(3,3) Error: Identifier not found "wsmua_x"', D) and
    (D.FileName = 'gen.pas') and (D.Line = 3) and (D.Column = 3) and
    (D.Kind = dkError));
  Check(#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$A6#$CA' FPC: Fatal '#$A6#$DA' '#$D0#$CF#$DA#$C9#$C3#$A6#$A4#$C0' '#$C2#$C5#$DA' '#$CB#$CF#$CC#$CF#$CE#$CB#$C9'',
    ParseFpcLine('gen.pas(5) Fatal: There were 1 errors compiling module, stopping', D) and
    (D.Line = 5) and (D.Column = 0) and (D.Kind = dkFatal));
  Check(#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$A6#$CA' FPC: Fatal '#$C2#$C5#$DA' '#$D0#$CF#$DA#$C9#$C3#$A6#$A7'',
    ParseFpcLine('Fatal: Compilation aborted', D) and
    (D.Line = 0) and (D.Kind = dkFatal));

  { ОСТАННЯ ЛАНКА: справжн╕й рядок fpc 'gen.pas(3,3)' -> координати
    у тому укра╖нському джерел╕, з якого в╕н згенерований. }
  Src := 'program '#$F4#$C5#$D3#$D4';' + #10 + 'begin' + #10 + '  '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C5' := 1;' + #10 + 'end.' + #10;
  if ProjectPascalUA(Src, Gen, Map, Ids, ErrAt, Msg) then
  begin
    if ParseFpcLine('gen.pas(3,3) Error: Identifier not found "wsmua_x"', D) then
    begin
      SOff := SourceOffsetForGeneratedLineColumn(Gen, Map, D.Line, D.Column, Length(Src));
      OffsetToLineColumn(Src, SOff, SLine, SCol);
      Check(#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$D1' '#$D0#$CF#$CD#$C9#$CC#$CB#$C1' fpc 3:3 -> '#$D2#$D1#$C4#$CF#$CB' 3 '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$CF#$C7#$CF' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1'',
        SLine = 3);
    end
    else
      Check(#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$D1' '#$D0#$CF#$CD#$C9#$CC#$CB#$C1' fpc '#$D2#$CF#$DA#$A6#$C2#$D2#$C1#$CE#$C1'', False);
  end
  else
    Check(#$D0#$D2#$CF#$A4#$CB#$C3#$A6#$D1' '#$C4#$CC#$D1' '#$CF#$D3#$D4#$C1#$CE#$CE#$D8#$CF#$A7' '#$CC#$C1#$CE#$CB#$C9'', False);

  { зсув -> рядок ╕ стовпець }
  D.Line := 0;
  OffsetToLineColumn(#$C1#$C2'' + #10 + #$D7#$C7'', 1, D.Line, D.Column);
  Check(#$DA#$D3#$D5#$D7' 1 -> 1:1', (D.Line = 1) and (D.Column = 1));
  OffsetToLineColumn(#$C1#$C2'' + #10 + #$D7#$C7'', 6, D.Line, D.Column);
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D0#$C5#$D2#$C5#$D7#$CF#$C4#$D5' '#$D2#$D1#$C4#$CB#$C1' -> 2:1', (D.Line = 2) and (D.Column = 1));
  OffsetToLineColumn('abc', 3, D.Line, D.Column);
  Check(#$D4#$D2#$C5#$D4#$A6#$CA' '#$C2#$C1#$CA#$D4' -> 1:3', (D.Line = 1) and (D.Column = 3));

  { Ц╕лий ланцюг: укра╖нське джерело -> про╓кц╕я -> "помилка FPC"
    у згенерованому -> назад у координати укра╖нського файлу. }
  Src := #$D1#$CB#$DD#$CF' '#$A6#$D3#$D4#$C9#$CE#$C1' '#$D4#$CF#$C4#$A6' '#$CB#$A6#$CE#$C5#$C3#$D8'' + #10;
  if ProjectPascalUA(Src, Gen, Map, Ids, ErrAt, Msg) then
  begin
    SOff := SourceOffsetForGeneratedLineColumn(Gen, Map, 1, 1, Length(Src));
    OffsetToLineColumn(Src, SOff, SLine, SCol);
    Check(#$CC#$C1#$CE#$C3#$C0#$C7': '#$D0#$CF#$DE#$C1#$D4#$CF#$CB' '#$DA#$C7#$C5#$CE#$C5#$D2#$CF#$D7#$C1#$CE#$CF#$C7#$CF' -> '#$D0#$CF#$DE#$C1#$D4#$CF#$CB' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1'',
      (SLine = 1) and (SCol = 1));
  end
  else
    Check(#$CC#$C1#$CE#$C3#$C0#$C7': '#$D0#$D2#$CF#$A4#$CB#$C3#$A6#$D1' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$CF#$C7#$CF' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1'', False);

  WriteLn;
  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, ', '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': ', Fails);
  if Fails > 0 then begin WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL'); Halt(1); end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
