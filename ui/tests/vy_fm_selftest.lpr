{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_fm: розбір шляхів - JoinPath, ParentPath, BaseName.

  Модуль (1038 рядків) не мав перевірок. Тест покриває три чисті
  функції шляхів і межує з хибними входами.

  Запуск: vy_fm_selftest --selftest }

program vy_fm_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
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
  Check(Name, Got = Want, '"' + Got + '" замість "' + Want + '"');
end;

var
  P: TPanel;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_fm_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== JoinPath ==');
  CheckEq('корінь і ім''я', JoinPath('/', 'x'), '/x');
  CheckEq('тека й ім''я', JoinPath('/a', 'x'), '/a/x');
  CheckEq('порожня тека', JoinPath('', 'x'), '/x');
  CheckEq('порожнє ім''я', JoinPath('/a', ''), '/a/');
  Check('подвійного слеша немає на простому вході',
    Pos('//', JoinPath('/a', 'x')) = 0);

  WriteLn('== ParentPath ==');
  CheckEq('батько глибокого шляху', ParentPath('/a/b'), '/a');
  CheckEq('батько однорівневого', ParentPath('/a'), '/');
  CheckEq('батько кореня', ParentPath('/'), '/');
  CheckEq('батько порожнього', ParentPath(''), '/');
  Check('батько завжди починається з слеша',
    (ParentPath('/a/b') = '/a') and (ParentPath('/x/y/z') = '/x/y'));

  WriteLn('== BaseName ==');
  CheckEq('ім''я з глибокого шляху', BaseName('/a/b'), 'b');
  CheckEq('ім''я однорівневого', BaseName('/a'), 'a');
  CheckEq('корінь без імені', BaseName('/'), '');
  CheckEq('порожній шлях', BaseName(''), '');
  CheckEq('відносне ім''я', BaseName('a'), 'a');
  CheckEq('хвостовий слеш не робить ім''я порожнім', BaseName('a/b/'), 'b');
  CheckEq('два хвостові слеші', BaseName('a/b//'), 'b');
  CheckEq('корінь із слешами', BaseName('//'), '');
  CheckEq('глибокий шлях зі слешем', BaseName('/x/y/z/'), 'z');

  WriteLn('== Узгодженість ==');
  CheckEq('JoinPath і BaseName узгоджені',
    BaseName(JoinPath('/a', 'b')), 'b');
  CheckEq('ParentPath від JoinPath повертає теку',
    ParentPath(JoinPath('/a', 'b')), '/a');

  WriteLn('== Хвостовий слеш теки ==');

  CheckEq('тека з хвостовим слешем', JoinPath('a/', 'x'), 'a/x');
  CheckEq('тека з двома слешами', JoinPath('a//', 'x'), 'a/x');
  CheckEq('корінь зі слешем', JoinPath('//', 'x'), '/x');
  Check('подвійного слеша немає', Pos('//', JoinPath('a/', 'x')) = 0);

  { Підсумок останньої дії: раніше його не було зовсім, і невдача
    виглядала як "нічого не сталося". }
  Check('порожній підсумок, коли дій не було',
    FmStatusLineOf('', 0, 0) = '');
  Check('успіх без пропусків',
    FmStatusLineOf('', 3, 0) = 'виконано 3');
  Check('успіх із пропусками',
    FmStatusLineOf('', 2, 1) = 'виконано 2, пропущено 1');
  Check('лише пропуски',
    FmStatusLineOf('', 0, 4) = 'виконано 0, пропущено 4');
  Check('повідомлення перемагає лічильники',
    FmStatusLineOf('не вдалося: бракує місця', 5, 2) = 'не вдалося: бракує місця');
  Check('нейтральне повідомлення показується як є',
    FmStatusLineOf('немає що скасовувати', 0, 0) = 'немає що скасовувати');

  { Порожня тека має казати "порожня", а не "0 ел.". ".." - це запис
    батьківської теки, а не вміст, тож тека з самим лише ".." порожня. }
  P.Count := 0;
  Check('порожня тека: нуль записів', PanelIsEmpty(P));
  SetLength(P.E, 2);
  P.Count := 1;
  P.E[0].Name := '..';
  Check('тека з самим лише ".." порожня', PanelIsEmpty(P));
  P.E[0].Name := 'лист.txt';
  Check('тека з файлом не порожня', not PanelIsEmpty(P));
  P.Count := 2;
  Check('тека з двома записами не порожня', not PanelIsEmpty(P));
  CheckEq('порожнє ім''я з хвостовим слешем', JoinPath('a/', ''), 'a/');

  WriteLn('== Межові випадки (інфо, без провалу) ==');
  WriteLn('  (інфо) ParentPath(''a/b'')     = "', ParentPath('a/b'), '"');
  WriteLn('  (інфо) JoinPath(''/'', '''')    = "', JoinPath('/', ''), '"');

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
