{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ FitTextCells: обр╕зання в СИМВОЛАХ, а не в п╕кселях.

  Дефект: редактор да╓ FitText бюджет Cols*CellW п╕ксел╕в, а кладе
  результат у с╕тку кл╕тинок. У вузькому текст╕ туди вл╕за╓ б╕льше
  символ╕в, н╕ж трима╓ с╕тка, ╕ GridPut в╕дкида╓ хв╕ст без трикрапки. }
program vy_fittext_cells_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Fails := 0; Checks := 0;
  WriteLn('== FitTextCells ==');

  S := 'short';
  Check('коротший за межу не зм╕ню╓ться', FitTextCells(S, 20) = S);
  Check('р╕вно по меж╕ не зм╕ню╓ться', FitTextCells(S, 5) = S);

  S := 'Збережено  /home/wsm/projects/vyshnia/hello.pas  12:34  *  UTF-8';
  R := FitTextCells(S, 20);
  Check('довший обр╕зано до 20 символ╕в', Cells(R) = 20);
  Check('обр╕зано з трикрапкою', Copy(R, Length(R) - 2, 3) = '...');
  Check('початок ц╕лий', Copy(R, 1, Length('Збережено')) = 'Збережено');

  Check('межа 3 - не довше трьох', Cells(FitTextCells(S, 3)) <= 3);
  Check('межа 1 - не довше одного', Cells(FitTextCells(S, 1)) <= 1);
  Check('межа 0 - порожньо', FitTextCells(S, 0) = '');

  S := '╖╖╖╖╖╖╖╖╖╖';
  Check('кирилиця: межа 10 - без зм╕н', FitTextCells(S, 10) = S);
  Check('кирилиця: межа 6 да╓ 6 символ╕в', Cells(FitTextCells(S, 6)) = 6);

  WriteLn;
  WriteLn('Перев╕рок: ', Checks, ', провал╕в: ', Fails);
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
