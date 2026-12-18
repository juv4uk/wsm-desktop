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

{$mode objfpc}{$H+}{$codepage UTF8}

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
    Check(#$D3#$C9#$D3#$D4#$C5#$CD#$C1' '#$D0#$CF#$DA#$CE#$C1#$DE#$C5#$CE#$C1' '#$D1#$CB' read-only', Fs.ReadOnly);
    Check('MakeDir '#$D7#$A6#$C4#$CD#$CF#$D7#$CC#$D1#$A4'', not Fs.MakeDir('/newdir'));
    Check('Copy '#$D7#$A6#$C4#$CD#$CF#$D7#$CC#$D1#$A4'', not Fs.Copy('/a.txt', '/b.txt'));
    Check('Move '#$D7#$A6#$C4#$CD#$CF#$D7#$CC#$D1#$A4'', not Fs.Move('/a.txt', '/c.txt'));
    Check('Remove '#$D7#$A6#$C4#$CD#$CF#$D7#$CC#$D1#$A4'', not Fs.Remove('/a.txt'));
    Check(#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7' '#$C6#$C1#$CA#$CC' '#$CE#$C1' '#$CD#$A6#$D3#$C3#$A6'', FileExists(Root + '/a.txt'));
    Check(#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7' '#$D4#$C5#$CB#$C9' '#$CE#$C5#$CD#$C1#$A4'', not DirectoryExists(Root + '/newdir'));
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
    Check(#$DB#$CC#$D1#$C8' '#$DA' .. '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
      Fs.ReadHead('/../etc/passwd', 16, Text) <> '');
    Check(#$DB#$CC#$D1#$C8' '#$DA' .. '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$D7'', Text = '');
    Check('.. '#$D5' '#$D3#$C5#$D2#$C5#$C4#$C9#$CE#$A6' '#$D4#$C5#$D6' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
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
    Check(#$CE#$C1#$D1#$D7#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$A6#$D3#$CE#$D5#$A4'', Fs.Exists('/a.txt'));
    Check(#$CE#$C1#$D1#$D7#$CE#$C1' '#$D4#$C5#$CB#$C1' '#$A6#$D3#$CE#$D5#$A4'', Fs.Exists('/sub'));
    Check(#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A4' '#$CE#$C5' '#$A6#$D3#$CE#$D5#$A4'', not Fs.Exists('/nope.txt'));
    Check(#$D4#$C5#$CB#$C1' - '#$C3#$C5' '#$D4#$C5#$CB#$C1'', Fs.IsDir('/sub'));
    Check(#$C6#$C1#$CA#$CC' - '#$CE#$C5' '#$D4#$C5#$CB#$C1'', not Fs.IsDir('/a.txt'));
    Check(#$CB#$CF#$D2#$A6#$CE#$D8' - '#$C3#$C5' '#$D4#$C5#$CB#$C1'', Fs.IsDir('/'));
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
    Check('List '#$CB#$CF#$D2#$C5#$CE#$D1' '#$D7#$C4#$C1#$A4#$D4#$D8#$D3#$D1'', Fs.List('/', E), IntToStr(Length(E)));
    Check(#$D5' '#$CB#$CF#$D2#$C5#$CE#$A6' '#$A4' a.txt', HasEntry(E, 'a.txt') >= 0);
    Check(#$D5' '#$CB#$CF#$D2#$C5#$CE#$A6' '#$A4' '#$D4#$C5#$CB#$C1' sub', HasEntry(E, 'sub') >= 0);

    Idx := HasEntry(E, 'a.txt');
    if Idx >= 0 then
      Check('a.txt '#$CE#$C5' '#$D0#$CF#$DA#$CE#$C1#$DE#$C5#$CE#$C9#$CA' '#$D4#$C5#$CB#$CF#$C0'', not E[Idx].IsDir);
    Idx := HasEntry(E, 'sub');
    if Idx >= 0 then
      Check('sub '#$D0#$CF#$DA#$CE#$C1#$DE#$C5#$CE#$C9#$CA' '#$D4#$C5#$CB#$CF#$C0'', E[Idx].IsDir);

    Check('List '#$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$CF#$A7' '#$D4#$C5#$CB#$C9' '#$CE#$C5' '#$D7#$C4#$C1#$A4#$D4#$D8#$D3#$D1'', not Fs.List('/nope', E));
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
    Check('ReadHead '#$C2#$C5#$DA' '#$D0#$CF#$CD#$C9#$CC#$CB#$C9'', Err = '', Err);
    Check('ReadHead '#$D7#$A6#$C4#$C4#$C1#$D7' '#$CE#$C5' '#$C2#$A6#$CC#$D8#$DB#$C5' Max', Length(Text) <= 5, IntToStr(Length(Text)));
    Check('ReadHead '#$D7#$A6#$C4#$C4#$C1#$D7' '#$D0#$CF#$DE#$C1#$D4#$CF#$CB'', Copy(Text, 1, 5) = 'abcde', '"' + Text + '"');

    Err := Fs.ReadHead('/nope.txt', 5, Text);
    Check('ReadHead '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$D8#$CF#$C7#$CF' - '#$D0#$CF#$CD#$C9#$CC#$CB#$C1'', Err <> '');
    Check('ReadHead '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$D8#$CF#$C7#$CF' - '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF'', Text = '');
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
  WriteLn('vy_realfs: '#$D3#$C1#$CD#$CF#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1'');
  Setup;
  TestReadOnly;
  TestTraversal;
  TestKinds;
  TestList;
  TestReadHead;
  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$CE#$C5#$D7#$C4#$C1#$DE': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$B4' '#$CE#$C5#$D7#$C4#$C1#$DE#$A6'');
    Halt(1);
  end;
  WriteLn('WSM_REALFS_SELFTEST_OK');
  Halt(0);
end.
