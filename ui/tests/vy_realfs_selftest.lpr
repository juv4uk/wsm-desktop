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

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$ifdef unix}cwstring,{$endif} SysUtils, Classes, vy_fm, vy_fm_fs, vy_realfs;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;
  Root: string;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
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
  S.Text := Data;
  S.SaveToFile(Path);
  S.Free;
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
  FF: TFs;
begin
  RealFsInit(Fs, Root);
  FF := RealFsAsFs(Fs);
  Check('система позначена як read-only', FsReadOnly(FF), '');
  Check('MakeDir відмовляє', not FsMakeDir(FF, '/newdir'), '');
  Check('Copy відмовляє', not FsCopy(FF, '/a.txt', '/b.txt'), '');
  Check('Move відмовляє', not FsMove(FF, '/a.txt', '/c.txt'), '');
  Check('Remove відмовляє', not FsRemove(FF, '/a.txt'), '');
  Check('після відмов файл на місці', FileExists(Root + '/a.txt'), '');
  Check('після відмов теки немає', not DirectoryExists(Root + '/newdir'), '');
end;

procedure TestTraversal;
var
  Fs: TRealFs;
  FF: TFs;
  Text: string;
begin
  RealFsInit(Fs, Root);
  FF := RealFsAsFs(Fs);
  Check('шлях з .. відхиляється',
    FsReadHead(FF, '/../etc/passwd', 16, Text) <> '', '');
  Check('шлях з .. нічого не прочитав', Text = '', '');
  Check('.. у середині теж відхиляється',
    FsReadHead(FF, '/sub/../../a.txt', 16, Text) <> '', '');
end;

procedure TestKinds;
var
  Fs: TRealFs;
  FF: TFs;
begin
  RealFsInit(Fs, Root);
  FF := RealFsAsFs(Fs);
  Check('наявний файл існує', FsExists(FF, '/a.txt'), '');
  Check('наявна тека існує', FsExists(FF, '/sub'), '');
  Check('відсутнє не існує', not FsExists(FF, '/nope.txt'), '');
  Check('тека - це тека', FsIsDir(FF, '/sub'), '');
  Check('файл - не тека', not FsIsDir(FF, '/a.txt'), '');
  Check('корінь - це тека', FsIsDir(FF, '/'), '');
end;

procedure TestList;
var
  Fs: TRealFs;
  FF: TFs;
  E: TEntryArray;
  Idx: LongInt;
begin
  RealFsInit(Fs, Root);
  FF := RealFsAsFs(Fs);
  Check('List кореня вдається', FsList(FF, '/', E), IntToStr(Length(E)));
  Check('у корені є a.txt', HasEntry(E, 'a.txt') >= 0, '');
  Check('у корені є тека sub', HasEntry(E, 'sub') >= 0, '');

  Idx := HasEntry(E, 'a.txt');
  if Idx >= 0 then
    Check('a.txt не позначений текою', not E[Idx].IsDir, '');
  Idx := HasEntry(E, 'sub');
  if Idx >= 0 then
    Check('sub позначений текою', E[Idx].IsDir, '');

  Check('List неіснуючої теки не вдається', not FsList(FF, '/nope', E), '');
end;

procedure TestReadHead;
var
  Fs: TRealFs;
  FF: TFs;
  Text, Err: string;
begin
  RealFsInit(Fs, Root);
  FF := RealFsAsFs(Fs);
  Err := FsReadHead(FF, '/a.txt', 5, Text);
  Check('ReadHead без помилки', Err = '', Err);
  Check('ReadHead віддав не більше Max', Length(Text) <= 5, IntToStr(Length(Text)));
  Check('ReadHead віддав початок', Copy(Text, 1, 5) = 'abcde', '"' + Text + '"');

  Err := FsReadHead(FF, '/nope.txt', 5, Text);
  Check('ReadHead відсутнього - помилка', Err <> '', '');
  Check('ReadHead відсутнього - порожньо', Text = '', '');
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
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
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
