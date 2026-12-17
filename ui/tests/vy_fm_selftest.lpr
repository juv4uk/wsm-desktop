{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_fm: розбір шляхів — JoinPath, ParentPath, BaseName.

  Модуль (1038 рядків) не мав перевірок. Тест покриває три чисті
  функції шляхів і межує з хибними входами.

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
  Check(Name, Got = Want, '"' + Got + '" замість "' + Want + '"');
end;


procedure TestUndoValidation;
var
  Fs: TMemFs;
  C: TCommander;

  procedure RejectKind(Kind: TOpKind; const Name: string);
  begin
    Fs := TMemFs.Create;
    Fs.AddFile('/dst', 1);
    C := TCommander.Create(Fs);
    try
      C.UndoN := 1;
      C.UndoStack[0].N := 2;
      { Цей запис спрацював би, якби Undo не перевіряв увесь batch наперед. }
      C.UndoStack[0].Item[0].Kind := opMove;
      C.UndoStack[0].Item[0].A := '/src';
      C.UndoStack[0].Item[0].B := '/dst';
      C.UndoStack[0].Item[1].Kind := Kind;
      Check('Undo відхиляє ' + Name, not C.Undo);
      Check('непідтриманий batch залишається у стеку', C.UndoN = 1);
      Check('відмова атомарна: файл не переміщено',
        Fs.Exists('/dst') and (not Fs.Exists('/src')));
    finally
      C.Free;
      Fs.Free;
    end;
  end;

begin
  RejectKind(opDelete, 'opDelete у записі Undo');
  RejectKind(opNone, 'opNone у записі Undo');

  Fs := TMemFs.Create;
  Fs.AddFile('/dst', 1);
  C := TCommander.Create(Fs);
  try
    C.UndoN := 1;
    C.UndoStack[0].N := UndoItems + 1;
    Check('Undo відхиляє завелику кількість записів', not C.Undo);
    Check('завеликий batch залишається у стеку', C.UndoN = 1);
    Check('завеликий batch не змінює файлову систему',
      Fs.Exists('/dst') and (not Fs.Exists('/src')));
    C.UndoStack[0].N := 1;
    C.UndoStack[0].Item[0].Kind := opMove;
    C.UndoStack[0].Item[0].A := '/src';
    C.UndoStack[0].Item[0].B := '/dst';
    Check('коректний batch Undo виконується', C.Undo);
    Check('коректний Undo переносить файл і спорожнює стек',
      Fs.Exists('/src') and (not Fs.Exists('/dst')) and (C.UndoN = 0));
  finally
    C.Free;
    Fs.Free;
  end;
end;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_fm_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== JoinPath ==');
  CheckEq('корінь і імʼя', JoinPath('/', 'x'), '/x');
  CheckEq('тека й імʼя', JoinPath('/a', 'x'), '/a/x');
  CheckEq('порожня тека', JoinPath('', 'x'), '/x');
  CheckEq('порожнє імʼя', JoinPath('/a', ''), '/a/');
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
  CheckEq('імʼя з глибокого шляху', BaseName('/a/b'), 'b');
  CheckEq('імʼя однорівневого', BaseName('/a'), 'a');
  CheckEq('корінь без імені', BaseName('/'), '');
  CheckEq('порожній шлях', BaseName(''), '');
  CheckEq('відносне імʼя', BaseName('a'), 'a');
  CheckEq('хвостовий слеш не робить імʼя порожнім', BaseName('a/b/'), 'b');
  CheckEq('два хвостові слеші', BaseName('a/b//'), 'b');
  CheckEq('корінь із слешами', BaseName('//'), '');
  CheckEq('глибокий шлях зі слешем', BaseName('/x/y/z/'), 'z');

  WriteLn('== Узгодженість ==');
  CheckEq('JoinPath і BaseName узгоджені',
    BaseName(JoinPath('/a', 'b')), 'b');
  CheckEq('ParentPath від JoinPath повертає теку',
    ParentPath(JoinPath('/a', 'b')), '/a');

  WriteLn('== Перевірка Undo batch ==');
  TestUndoValidation;

  WriteLn('== Хвостовий слеш теки ==');

  CheckEq('тека з хвостовим слешем', JoinPath('a/', 'x'), 'a/x');
  CheckEq('тека з двома слешами', JoinPath('a//', 'x'), 'a/x');
  CheckEq('корінь зі слешем', JoinPath('//', 'x'), '/x');
  Check('подвійного слеша немає', Pos('//', JoinPath('a/', 'x')) = 0);
  CheckEq('порожнє імʼя з хвостовим слешем', JoinPath('a/', ''), 'a/');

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
