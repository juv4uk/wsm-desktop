{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперев╕рка справжньо╖ файлово╖ системи (ui/src/vy_realfs.pas).

  TRealFs показу╓ каталоги й файли п╕д заданим коренем ╕ Н╤ЧОГО не
  зм╕ню╓: MakeDir, Copy, Move, Remove завжди в╕дмовляють. Це не
  зручн╕сть, а межа безпеки - Командер не ма╓ права писати.

  Перев╕ря╓мо саме межу, а не косметику:

    - ReadOnly ╕стинний, а вс╕ чотири зм╕нювальн╕ операц╕╖ - False;
    - '..' у шляху в╕дхиля╓ться;
    - Exists/IsDir розр╕зняють файл, теку й в╕дсутн╓;
    - List поверта╓ те, що ми створили;
    - ReadHead чита╓ початок ╕ поважа╓ Max.

  Тека для тесту створю╓ться в тимчасовому каталоз╕ й прибира╓ться.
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
    Check('MakeDir в╕дмовля╓', not Fs.MakeDir('/newdir'));
    Check('Copy в╕дмовля╓', not Fs.Copy('/a.txt', '/b.txt'));
    Check('Move в╕дмовля╓', not Fs.Move('/a.txt', '/c.txt'));
    Check('Remove в╕дмовля╓', not Fs.Remove('/a.txt'));
    Check('п╕сля в╕дмов файл на м╕сц╕', FileExists(Root + '/a.txt'));
    Check('п╕сля в╕дмов теки нема╓', not DirectoryExists(Root + '/newdir'));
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
    Check('шлях з .. в╕дхиля╓ться',
      Fs.ReadHead('/../etc/passwd', 16, Text) <> '');
    Check('шлях з .. н╕чого не прочитав', Text = '');
    Check('.. у середин╕ теж в╕дхиля╓ться',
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
    Check('наявний файл ╕сну╓', Fs.Exists('/a.txt'));
    Check('наявна тека ╕сну╓', Fs.Exists('/sub'));
    Check('в╕дсутн╓ не ╕сну╓', not Fs.Exists('/nope.txt'));
    Check('тека - це тека', Fs.IsDir('/sub'));
    Check('файл - не тека', not Fs.IsDir('/a.txt'));
    Check('кор╕нь - це тека', Fs.IsDir('/'));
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
    Check('List кореня вда╓ться', Fs.List('/', E), IntToStr(Length(E)));
    Check('у корен╕ ╓ a.txt', HasEntry(E, 'a.txt') >= 0);
    Check('у корен╕ ╓ тека sub', HasEntry(E, 'sub') >= 0);

    Idx := HasEntry(E, 'a.txt');
    if Idx >= 0 then
      Check('a.txt не позначений текою', not E[Idx].IsDir);
    Idx := HasEntry(E, 'sub');
    if Idx >= 0 then
      Check('sub позначений текою', E[Idx].IsDir);

    Check('List не╕снуючо╖ теки не вда╓ться', not Fs.List('/nope', E));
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
    Check('ReadHead в╕ддав не б╕льше Max', Length(Text) <= 5, IntToStr(Length(Text)));
    Check('ReadHead в╕ддав початок', Copy(Text, 1, 5) = 'abcde', '"' + Text + '"');

    Err := Fs.ReadHead('/nope.txt', 5, Text);
    Check('ReadHead в╕дсутнього - помилка', Err <> '');
    Check('ReadHead в╕дсутнього - порожньо', Text = '');
  finally
    Fs.Free;
  end;
end;

{ Сво╓ рекурсивне прибирання: FileUtil це Lazarus, а нам досить SysUtils. }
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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  WriteLn('vy_realfs: самоперев╕рка');
  Setup;
  TestReadOnly;
  TestTraversal;
  TestKinds;
  TestList;
  TestReadHead;
  WriteLn;
  WriteLn(Format('Перев╕рок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('╢ невдач╕');
    Halt(1);
  end;
  WriteLn('WSM_REALFS_SELFTEST_OK');
  Halt(0);
end.
