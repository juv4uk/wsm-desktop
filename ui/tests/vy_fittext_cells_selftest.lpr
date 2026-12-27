{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ FitTextCells: обрізання в СИМВОЛАХ, а не в пікселях.

  Дефект: редактор дає FitText бюджет Cols*CellW пікселів, а кладе
  результат у сітку клітинок. У вузькому тексті туди влізає більше
  символів, ніж тримає сітка, і GridPut відкидає хвіст без трикрапки. }
program vy_fittext_cells_selftest;
{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}
uses {$IFDEF UNIX}cwstring,{$ENDIF} vy_text;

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
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Fails := 0; Checks := 0;
  WriteLn('== FitTextCells ==');

  S := 'short';
  Check('коротший за межу не змінюється', FitTextCells(S, 20) = S);
  Check('рівно по межі не змінюється', FitTextCells(S, 5) = S);

  S := 'Збережено  /home/wsm/projects/vyshnia/hello.pas  12:34  *  UTF-8';
  R := FitTextCells(S, 20);
  Check('довший обрізано до 20 символів', Cells(R) = 20);
  Check('обрізано з трикрапкою', Copy(R, Length(R) - 2, 3) = '...');
  { Copy рахує байти, а Length літерала з ⟨\$CODEPAGE UTF8⟩ - символи. }
  Check('початок цілий',
    Copy(R, 1, Length(AnsiString('Збережено'))) = 'Збережено');

  Check('межа 3 - не довше трьох', Cells(FitTextCells(S, 3)) <= 3);
  Check('межа 1 - не довше одного', Cells(FitTextCells(S, 1)) <= 1);
  Check('межа 0 - порожньо', FitTextCells(S, 0) = '');

  S := 'їїїїїїїїїї';
  Check('кирилиця: межа 10 - без змін', FitTextCells(S, 10) = S);
  Check('кирилиця: межа 6 дає 6 символів', Cells(FitTextCells(S, 6)) = 6);

  WriteLn;
  WriteLn('Перевірок: ', Checks, ', провалів: ', Fails);
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
