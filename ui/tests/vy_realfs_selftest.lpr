{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперевірка справжньої файлової системи (ui/src/vy_realfs.pas).

  TRealFs показує каталоги й файли під заданим коренем і НІЧОГО не
  змінює: MakeDir, Copy, Move, Remove завжди відмовляють. Це не
  зручність, а межа безпеки - Командер не має права писати.

  Перевіряємо саме межу, а не косметику:

    - ReadOnly істинний, а всі чотири змінювальні операції - False;
    - '..' у шляху відхиляється;
    - Exists/IsDir розрізняють файл, теку й відсутнє;
    - List повертає те, що ми створили;
    - ReadHead читає початок і поважає Max.

  Тека для тесту створюється в тимчасовому каталозі й прибирається.
}

program vy_realfs_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  {$ifdef unix}cwstring,{$endif} SysUtils, Classes, vy_fm, vy_realfs;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;
  Root: string;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

procedure WriteAll(const Path, Data: string);
var
  S: TStringList;
begin
  S := TStringList.Create;
  try
    S.Text := Data;
    S.SaveToFile(Path);
  finally
    S.Free;
  end;
end;

function HasEntry(const E: TEntryArray; const Name: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to High(E) do
    if E[I].Name = Name then
      Exit(I);
  HasEntry := -1;
end;

procedure TestReadOnly;
var
  Fs: TRealFs;
begin
  Fs := TRealFs.Create(Root);
  try
    Check('система позначена як read-only', Fs.ReadOnly);
    Check('MakeDir відмовляє', not Fs.MakeDir('/newdir'));
    Check('Copy відмовляє', not Fs.Copy('/a.txt', '/b.txt'));
    Check('Move відмовляє', not Fs.Move('/a.txt', '/c.txt'));
    Check('Remove відмовляє', not Fs.Remove('/a.txt'));
    Check('після відмов файл на місці', FileExists(Root + '/a.txt'));
    Check('після відмов теки немає', not DirectoryExists(Root + '/newdir'));
  finally
    Fs.Free;
  end;
end;

procedure TestTraversal;
var
  Fs: TRealFs;
  Text: string;
begin
  Fs := TRealFs.Create(Root);
  try
    Check('шлях з .. відхиляється',
      Fs.ReadHead('/../etc/passwd', 16, Text) <> '');
    Check('шлях з .. нічого не прочитав', Text = '');
    Check('.. у середині теж відхиляється',
      Fs.ReadHead('/sub/../../a.txt', 16, Text) <> '');
  finally
    Fs.Free;
  end;
end;

procedure TestKinds;
var
  Fs: TRealFs;
begin
  Fs := TRealFs.Create(Root);
  try
    Check('наявний файл існує', Fs.Exists('/a.txt'));
    Check('наявна тека існує', Fs.Exists('/sub'));
    Check('відсутнє не існує', not Fs.Exists('/nope.txt'));
    Check('тека - це тека', Fs.IsDir('/sub'));
    Check('файл - не тека', not Fs.IsDir('/a.txt'));
    Check('корінь - це тека', Fs.IsDir('/'));
  finally
    Fs.Free;
  end;
end;

procedure TestList;
var
  Fs: TRealFs;
  E: TEntryArray;
  Idx: LongInt;
begin
  Fs := TRealFs.Create(Root);
  try
    Check('List кореня вдається', Fs.List('/', E), IntToStr(Length(E)));
    Check('у корені є a.txt', HasEntry(E, 'a.txt') >= 0);
    Check('у корені є тека sub', HasEntry(E, 'sub') >= 0);

    Idx := HasEntry(E, 'a.txt');
    if Idx >= 0 then
      Check('a.txt не позначений текою', not E[Idx].IsDir);
    Idx := HasEntry(E, 'sub');
    if Idx >= 0 then
      Check('sub позначений текою', E[Idx].IsDir);

    Check('List неіснуючої теки не вдається', not Fs.List('/nope', E));
  finally
    Fs.Free;
  end;
end;

procedure TestReadHead;
var
  Fs: TRealFs;
  Text, Err: string;
begin
  Fs := TRealFs.Create(Root);
  try
    Err := Fs.ReadHead('/a.txt', 5, Text);
    Check('ReadHead без помилки', Err = '', Err);
    Check('ReadHead віддав не більше Max', Length(Text) <= 5, IntToStr(Length(Text)));
    Check('ReadHead віддав початок', Copy(Text, 1, 5) = 'abcde', '"' + Text + '"');

    Err := Fs.ReadHead('/nope.txt', 5, Text);
    Check('ReadHead відсутнього - помилка', Err <> '');
    Check('ReadHead відсутнього - порожньо', Text = '');
  finally
    Fs.Free;
  end;
end;

{ Своє рекурсивне прибирання: FileUtil це Lazarus, а нам досить SysUtils. }
procedure RemoveTree(const Dir: string);
var
  R: TSearchRec;
  P: string;
begin
  if FindFirst(Dir + '/*', faAnyFile, R) = 0 then
  begin
    repeat
      if (R.Name = '.') or (R.Name = '..') then Continue;
      P := Dir + '/' + R.Name;
      if (R.Attr and faDirectory) <> 0 then RemoveTree(P) else DeleteFile(P);
    until FindNext(R) <> 0;
    FindClose(R);
  end;
  RemoveDir(Dir);
end;

procedure Setup;
begin
  Root := GetTempDir(False) + 'vy_realfs_selftest';
  if Root[Length(Root)] = PathDelim then
    SetLength(Root, Length(Root) - 1);
  if DirectoryExists(Root) then
    RemoveTree(Root);
  ForceDirectories(Root + '/sub');
  WriteAll(Root + '/a.txt', 'abcdefghij');
  WriteAll(Root + '/sub/b.txt', 'b');
end;

begin
  { ÷нутрішній текст - KOI8-U (літерали CP21866); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  WriteLn('vy_realfs: самоперевірка');
  Setup;
  TestReadOnly;
  TestTraversal;
  TestKinds;
  TestList;
  TestReadHead;
  WriteLn;
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('Є невдачі');
    Halt(1);
  end;
  WriteLn('WSM_REALFS_SELFTEST_OK');
  Halt(0);
end.
