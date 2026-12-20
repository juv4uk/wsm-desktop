{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_fm: розб╕р шлях╕в - JoinPath, ParentPath, BaseName.

  Модуль (1038 рядк╕в) не мав перев╕рок. Тест покрива╓ три чист╕
  функц╕╖ шлях╕в ╕ межу╓ з хибними входами.

  Запуск: vy_fm_selftest --selftest }

program vy_fm_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  Check(Name, Got = Want, '"' + Got + '" зам╕сть "' + Want + '"');
end;

var
  P: TPanel;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_fm_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== JoinPath ==');
  CheckEq('кор╕нь ╕ ╕м''я', JoinPath('/', 'x'), '/x');
  CheckEq('тека й ╕м''я', JoinPath('/a', 'x'), '/a/x');
  CheckEq('порожня тека', JoinPath('', 'x'), '/x');
  CheckEq('порожн╓ ╕м''я', JoinPath('/a', ''), '/a/');
  Check('подв╕йного слеша нема╓ на простому вход╕',
    Pos('//', JoinPath('/a', 'x')) = 0);

  WriteLn('== ParentPath ==');
  CheckEq('батько глибокого шляху', ParentPath('/a/b'), '/a');
  CheckEq('батько однор╕вневого', ParentPath('/a'), '/');
  CheckEq('батько кореня', ParentPath('/'), '/');
  CheckEq('батько порожнього', ParentPath(''), '/');
  Check('батько завжди почина╓ться з слеша',
    (ParentPath('/a/b') = '/a') and (ParentPath('/x/y/z') = '/x/y'));

  WriteLn('== BaseName ==');
  CheckEq('╕м''я з глибокого шляху', BaseName('/a/b'), 'b');
  CheckEq('╕м''я однор╕вневого', BaseName('/a'), 'a');
  CheckEq('кор╕нь без ╕мен╕', BaseName('/'), '');
  CheckEq('порожн╕й шлях', BaseName(''), '');
  CheckEq('в╕дносне ╕м''я', BaseName('a'), 'a');
  CheckEq('хвостовий слеш не робить ╕м''я порожн╕м', BaseName('a/b/'), 'b');
  CheckEq('два хвостов╕ слеш╕', BaseName('a/b//'), 'b');
  CheckEq('кор╕нь ╕з слешами', BaseName('//'), '');
  CheckEq('глибокий шлях з╕ слешем', BaseName('/x/y/z/'), 'z');

  WriteLn('== Узгоджен╕сть ==');
  CheckEq('JoinPath ╕ BaseName узгоджен╕',
    BaseName(JoinPath('/a', 'b')), 'b');
  CheckEq('ParentPath в╕д JoinPath поверта╓ теку',
    ParentPath(JoinPath('/a', 'b')), '/a');

  WriteLn('== Хвостовий слеш теки ==');

  CheckEq('тека з хвостовим слешем', JoinPath('a/', 'x'), 'a/x');
  CheckEq('тека з двома слешами', JoinPath('a//', 'x'), 'a/x');
  CheckEq('кор╕нь з╕ слешем', JoinPath('//', 'x'), '/x');
  Check('подв╕йного слеша нема╓', Pos('//', JoinPath('a/', 'x')) = 0);

  { П╕дсумок останньо╖ д╕╖: ран╕ше його не було зовс╕м, ╕ невдача
    виглядала як "н╕чого не сталося". }
  Check('порожн╕й п╕дсумок, коли д╕й не було',
    FmStatusLineOf('', 0, 0) = '');
  Check('усп╕х без пропуск╕в',
    FmStatusLineOf('', 3, 0) = 'виконано 3');
  Check('усп╕х ╕з пропусками',
    FmStatusLineOf('', 2, 1) = 'виконано 2, пропущено 1');
  Check('лише пропуски',
    FmStatusLineOf('', 0, 4) = 'виконано 0, пропущено 4');
  Check('пов╕домлення перемага╓ л╕чильники',
    FmStatusLineOf('не вдалося: браку╓ м╕сця', 5, 2) = 'не вдалося: браку╓ м╕сця');
  Check('нейтральне пов╕домлення показу╓ться як ╓',
    FmStatusLineOf('нема╓ що скасовувати', 0, 0) = 'нема╓ що скасовувати');

  { Порожня тека ма╓ казати "порожня", а не "0 ел.". ".." - це запис
    батьк╕всько╖ теки, а не вм╕ст, тож тека з самим лише ".." порожня. }
  P.Count := 0;
  Check('порожня тека: нуль запис╕в', PanelIsEmpty(P));
  SetLength(P.E, 2);
  P.Count := 1;
  P.E[0].Name := '..';
  Check('тека з самим лише ".." порожня', PanelIsEmpty(P));
  P.E[0].Name := 'лист.txt';
  Check('тека з файлом не порожня', not PanelIsEmpty(P));
  P.Count := 2;
  Check('тека з двома записами не порожня', not PanelIsEmpty(P));
  CheckEq('порожн╓ ╕м''я з хвостовим слешем', JoinPath('a/', ''), 'a/');

  WriteLn('== Межов╕ випадки (╕нфо, без провалу) ==');
  WriteLn('  (╕нфо) ParentPath(''a/b'')     = "', ParentPath('a/b'), '"');
  WriteLn('  (╕нфо) JoinPath(''/'', '''')    = "', JoinPath('/', ''), '"');

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
