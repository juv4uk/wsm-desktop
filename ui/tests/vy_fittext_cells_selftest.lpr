{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ FitTextCells: обр╕зання в СИМВОЛАХ, а не в п╕кселях.

  Дефект: редактор да╓ FitText бюджет Cols*CellW п╕ксел╕в, а кладе
  результат у с╕тку кл╕тинок. У вузькому текст╕ туди вл╕за╓ б╕льше
  символ╕в, н╕ж трима╓ с╕тка, ╕ GridPut в╕дкида╓ хв╕ст без трикрапки. }
program vy_fittext_cells_selftest;
{$mode objfpc}{$H+}
uses vy_text;

var Fails, Checks: LongInt;

procedure Check(const N: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

function Cells(const S: string): LongInt;
var P, Cp: LongInt;
begin
  Result := 0; P := 1;
  while P <= Length(S) do
  begin
    Cp := NextCodePoint(S, P);
    if Cp < 0 then Break;
    Inc(Result);
  end;
end;

var S, R: string;
begin
  Fails := 0; Checks := 0;
  WriteLn('== FitTextCells ==');

  S := 'short';
  Check(#$CB#$CF#$D2#$CF#$D4#$DB#$C9#$CA' '#$DA#$C1' '#$CD#$C5#$D6#$D5' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4#$D4#$D8#$D3#$D1'', FitTextCells(S, 20) = S);
  Check(#$D2#$A6#$D7#$CE#$CF' '#$D0#$CF' '#$CD#$C5#$D6#$A6' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4#$D4#$D8#$D3#$D1'', FitTextCells(S, 5) = S);

  S := #$FA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'  /home/wsm/projects/vyshnia/hello.pas  12:34  *  UTF-8';
  R := FitTextCells(S, 20);
  Check(#$C4#$CF#$D7#$DB#$C9#$CA' '#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CF' '#$C4#$CF' 20 '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7'', Cells(R) = 20);
  Check(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CF' '#$DA' '#$D4#$D2#$C9#$CB#$D2#$C1#$D0#$CB#$CF#$C0'', Copy(R, Length(R) - 2, 3) = '...');
  Check(#$D0#$CF#$DE#$C1#$D4#$CF#$CB' '#$C3#$A6#$CC#$C9#$CA'', Copy(R, 1, Length(#$FA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'')) = #$FA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'');

  Check(#$CD#$C5#$D6#$C1' 3 - '#$CE#$C5' '#$C4#$CF#$D7#$DB#$C5' '#$D4#$D2#$D8#$CF#$C8'', Cells(FitTextCells(S, 3)) <= 3);
  Check(#$CD#$C5#$D6#$C1' 1 - '#$CE#$C5' '#$C4#$CF#$D7#$DB#$C5' '#$CF#$C4#$CE#$CF#$C7#$CF'', Cells(FitTextCells(S, 1)) <= 1);
  Check(#$CD#$C5#$D6#$C1' 0 - '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF'', FitTextCells(S, 0) = '');

  S := #$A7#$A7#$A7#$A7#$A7#$A7#$A7#$A7#$A7#$A7'';
  Check(#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1': '#$CD#$C5#$D6#$C1' 10 - '#$C2#$C5#$DA' '#$DA#$CD#$A6#$CE'', FitTextCells(S, 10) = S);
  Check(#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1': '#$CD#$C5#$D6#$C1' 6 '#$C4#$C1#$A4' 6 '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7'', Cells(FitTextCells(S, 6)) = 6);

  WriteLn;
  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, ', '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': ', Fails);
  if Fails > 0 then begin WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL'); Halt(1); end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
