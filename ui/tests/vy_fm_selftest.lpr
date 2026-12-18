{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_fm: розб╕р шлях╕в - JoinPath, ParentPath, BaseName.

  Модуль (1038 рядк╕в) не мав перев╕рок. Тест покрива╓ три чист╕
  функц╕╖ шлях╕в ╕ межу╓ з хибними входами.

  Запуск: vy_fm_selftest --selftest }

program vy_fm_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_fm;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

procedure CheckEq(const Name, Got, Want: string);
begin
  Check(Name, Got = Want, '"' + Got + '" '#$DA#$C1#$CD#$A6#$D3#$D4#$D8' "' + Want + '"');
end;

var
  P: TPanel;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_fm_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== JoinPath ==');
  CheckEq(#$CB#$CF#$D2#$A6#$CE#$D8' '#$A6' '#$A6#$CD''''#$D1'', JoinPath('/', 'x'), '/x');
  CheckEq(#$D4#$C5#$CB#$C1' '#$CA' '#$A6#$CD''''#$D1'', JoinPath('/a', 'x'), '/a/x');
  CheckEq(#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$D4#$C5#$CB#$C1'', JoinPath('', 'x'), '/x');
  CheckEq(#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$A6#$CD''''#$D1'', JoinPath('/a', ''), '/a/');
  Check(#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$CF#$C7#$CF' '#$D3#$CC#$C5#$DB#$C1' '#$CE#$C5#$CD#$C1#$A4' '#$CE#$C1' '#$D0#$D2#$CF#$D3#$D4#$CF#$CD#$D5' '#$D7#$C8#$CF#$C4#$A6'',
    Pos('//', JoinPath('/a', 'x')) = 0);

  WriteLn('== ParentPath ==');
  CheckEq(#$C2#$C1#$D4#$D8#$CB#$CF' '#$C7#$CC#$C9#$C2#$CF#$CB#$CF#$C7#$CF' '#$DB#$CC#$D1#$C8#$D5'', ParentPath('/a/b'), '/a');
  CheckEq(#$C2#$C1#$D4#$D8#$CB#$CF' '#$CF#$C4#$CE#$CF#$D2#$A6#$D7#$CE#$C5#$D7#$CF#$C7#$CF'', ParentPath('/a'), '/');
  CheckEq(#$C2#$C1#$D4#$D8#$CB#$CF' '#$CB#$CF#$D2#$C5#$CE#$D1'', ParentPath('/'), '/');
  CheckEq(#$C2#$C1#$D4#$D8#$CB#$CF' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$C7#$CF'', ParentPath(''), '/');
  Check(#$C2#$C1#$D4#$D8#$CB#$CF' '#$DA#$C1#$D7#$D6#$C4#$C9' '#$D0#$CF#$DE#$C9#$CE#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D3#$CC#$C5#$DB#$C1'',
    (ParentPath('/a/b') = '/a') and (ParentPath('/x/y/z') = '/x/y'));

  WriteLn('== BaseName ==');
  CheckEq(#$A6#$CD''''#$D1' '#$DA' '#$C7#$CC#$C9#$C2#$CF#$CB#$CF#$C7#$CF' '#$DB#$CC#$D1#$C8#$D5'', BaseName('/a/b'), 'b');
  CheckEq(#$A6#$CD''''#$D1' '#$CF#$C4#$CE#$CF#$D2#$A6#$D7#$CE#$C5#$D7#$CF#$C7#$CF'', BaseName('/a'), 'a');
  CheckEq(#$CB#$CF#$D2#$A6#$CE#$D8' '#$C2#$C5#$DA' '#$A6#$CD#$C5#$CE#$A6'', BaseName('/'), '');
  CheckEq(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DB#$CC#$D1#$C8'', BaseName(''), '');
  CheckEq(#$D7#$A6#$C4#$CE#$CF#$D3#$CE#$C5' '#$A6#$CD''''#$D1'', BaseName('a'), 'a');
  CheckEq(#$C8#$D7#$CF#$D3#$D4#$CF#$D7#$C9#$CA' '#$D3#$CC#$C5#$DB' '#$CE#$C5' '#$D2#$CF#$C2#$C9#$D4#$D8' '#$A6#$CD''''#$D1' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CD'', BaseName('a/b/'), 'b');
  CheckEq(#$C4#$D7#$C1' '#$C8#$D7#$CF#$D3#$D4#$CF#$D7#$A6' '#$D3#$CC#$C5#$DB#$A6'', BaseName('a/b//'), 'b');
  CheckEq(#$CB#$CF#$D2#$A6#$CE#$D8' '#$A6#$DA' '#$D3#$CC#$C5#$DB#$C1#$CD#$C9'', BaseName('//'), '');
  CheckEq(#$C7#$CC#$C9#$C2#$CF#$CB#$C9#$CA' '#$DB#$CC#$D1#$C8' '#$DA#$A6' '#$D3#$CC#$C5#$DB#$C5#$CD'', BaseName('/x/y/z/'), 'z');

  WriteLn('== '#$F5#$DA#$C7#$CF#$C4#$D6#$C5#$CE#$A6#$D3#$D4#$D8' ==');
  CheckEq('JoinPath '#$A6' BaseName '#$D5#$DA#$C7#$CF#$C4#$D6#$C5#$CE#$A6'',
    BaseName(JoinPath('/a', 'b')), 'b');
  CheckEq('ParentPath '#$D7#$A6#$C4' JoinPath '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D4#$C5#$CB#$D5'',
    ParentPath(JoinPath('/a', 'b')), '/a');

  WriteLn('== '#$E8#$D7#$CF#$D3#$D4#$CF#$D7#$C9#$CA' '#$D3#$CC#$C5#$DB' '#$D4#$C5#$CB#$C9' ==');

  CheckEq(#$D4#$C5#$CB#$C1' '#$DA' '#$C8#$D7#$CF#$D3#$D4#$CF#$D7#$C9#$CD' '#$D3#$CC#$C5#$DB#$C5#$CD'', JoinPath('a/', 'x'), 'a/x');
  CheckEq(#$D4#$C5#$CB#$C1' '#$DA' '#$C4#$D7#$CF#$CD#$C1' '#$D3#$CC#$C5#$DB#$C1#$CD#$C9'', JoinPath('a//', 'x'), 'a/x');
  CheckEq(#$CB#$CF#$D2#$A6#$CE#$D8' '#$DA#$A6' '#$D3#$CC#$C5#$DB#$C5#$CD'', JoinPath('//', 'x'), '/x');
  Check(#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$CF#$C7#$CF' '#$D3#$CC#$C5#$DB#$C1' '#$CE#$C5#$CD#$C1#$A4'', Pos('//', JoinPath('a/', 'x')) = 0);

  { П╕дсумок останньо╖ д╕╖: ран╕ше його не було зовс╕м, ╕ невдача
    виглядала як "н╕чого не сталося". }
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D0#$A6#$C4#$D3#$D5#$CD#$CF#$CB', '#$CB#$CF#$CC#$C9' '#$C4#$A6#$CA' '#$CE#$C5' '#$C2#$D5#$CC#$CF'',
    FmStatusLineOf('', 0, 0) = '');
  Check(#$D5#$D3#$D0#$A6#$C8' '#$C2#$C5#$DA' '#$D0#$D2#$CF#$D0#$D5#$D3#$CB#$A6#$D7'',
    FmStatusLineOf('', 3, 0) = #$D7#$C9#$CB#$CF#$CE#$C1#$CE#$CF' 3');
  Check(#$D5#$D3#$D0#$A6#$C8' '#$A6#$DA' '#$D0#$D2#$CF#$D0#$D5#$D3#$CB#$C1#$CD#$C9'',
    FmStatusLineOf('', 2, 1) = #$D7#$C9#$CB#$CF#$CE#$C1#$CE#$CF' 2, '#$D0#$D2#$CF#$D0#$D5#$DD#$C5#$CE#$CF' 1');
  Check(#$CC#$C9#$DB#$C5' '#$D0#$D2#$CF#$D0#$D5#$D3#$CB#$C9'',
    FmStatusLineOf('', 0, 4) = #$D7#$C9#$CB#$CF#$CE#$C1#$CE#$CF' 0, '#$D0#$D2#$CF#$D0#$D5#$DD#$C5#$CE#$CF' 4');
  Check(#$D0#$CF#$D7#$A6#$C4#$CF#$CD#$CC#$C5#$CE#$CE#$D1' '#$D0#$C5#$D2#$C5#$CD#$C1#$C7#$C1#$A4' '#$CC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB#$C9'',
    FmStatusLineOf(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1': '#$C2#$D2#$C1#$CB#$D5#$A4' '#$CD#$A6#$D3#$C3#$D1'', 5, 2) = #$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1': '#$C2#$D2#$C1#$CB#$D5#$A4' '#$CD#$A6#$D3#$C3#$D1'');
  Check(#$CE#$C5#$CA#$D4#$D2#$C1#$CC#$D8#$CE#$C5' '#$D0#$CF#$D7#$A6#$C4#$CF#$CD#$CC#$C5#$CE#$CE#$D1' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4#$D4#$D8#$D3#$D1' '#$D1#$CB' '#$A4'',
    FmStatusLineOf(#$CE#$C5#$CD#$C1#$A4' '#$DD#$CF' '#$D3#$CB#$C1#$D3#$CF#$D7#$D5#$D7#$C1#$D4#$C9'', 0, 0) = #$CE#$C5#$CD#$C1#$A4' '#$DD#$CF' '#$D3#$CB#$C1#$D3#$CF#$D7#$D5#$D7#$C1#$D4#$C9'');

  { Порожня тека ма╓ казати "порожня", а не "0 ел.". ".." - це запис
    батьк╕всько╖ теки, а не вм╕ст, тож тека з самим лише ".." порожня. }
  P.Count := 0;
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$D4#$C5#$CB#$C1': '#$CE#$D5#$CC#$D8' '#$DA#$C1#$D0#$C9#$D3#$A6#$D7'', PanelIsEmpty(P));
  SetLength(P.E, 2);
  P.Count := 1;
  P.E[0].Name := '..';
  Check(#$D4#$C5#$CB#$C1' '#$DA' '#$D3#$C1#$CD#$C9#$CD' '#$CC#$C9#$DB#$C5' ".." '#$D0#$CF#$D2#$CF#$D6#$CE#$D1'', PanelIsEmpty(P));
  P.E[0].Name := #$CC#$C9#$D3#$D4'.txt';
  Check(#$D4#$C5#$CB#$C1' '#$DA' '#$C6#$C1#$CA#$CC#$CF#$CD' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1'', not PanelIsEmpty(P));
  P.Count := 2;
  Check(#$D4#$C5#$CB#$C1' '#$DA' '#$C4#$D7#$CF#$CD#$C1' '#$DA#$C1#$D0#$C9#$D3#$C1#$CD#$C9' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1'', not PanelIsEmpty(P));
  CheckEq(#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$A6#$CD''''#$D1' '#$DA' '#$C8#$D7#$CF#$D3#$D4#$CF#$D7#$C9#$CD' '#$D3#$CC#$C5#$DB#$C5#$CD'', JoinPath('a/', ''), 'a/');

  WriteLn('== '#$ED#$C5#$D6#$CF#$D7#$A6' '#$D7#$C9#$D0#$C1#$C4#$CB#$C9' ('#$A6#$CE#$C6#$CF', '#$C2#$C5#$DA' '#$D0#$D2#$CF#$D7#$C1#$CC#$D5') ==');
  WriteLn('  ('#$A6#$CE#$C6#$CF') ParentPath(''a/b'')     = "', ParentPath('a/b'), '"');
  WriteLn('  ('#$A6#$CE#$C6#$CF') JoinPath(''/'', '''')    = "', JoinPath('/', ''), '"');

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
