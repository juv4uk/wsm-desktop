{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест TMemFs: файлова система в пам'ят╕.

  Модуль vy_fm мав перев╕рки лише для трьох функц╕й шлях╕в.
  TMemFs - це його штатний зас╕б перев╕рок ("Для перев╕рок ╓
  TMemFs у пам'ят╕"), ╕ саме в╕н дос╕ не покривався.

  Запуск: vy_fm_memfs_selftest --selftest }

program vy_fm_memfs_selftest;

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

var
  Fs: TMemFs;
  E: TEntryArray;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_fm_memfs_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== '#$F0#$CF#$D2#$CF#$D6#$CE#$D1' '#$D3#$C9#$D3#$D4#$C5#$CD#$C1' ==');

  Fs := TMemFs.Create;
  Check(#$D3#$D0#$CF#$DE#$C1#$D4#$CB#$D5' '#$CC#$C9#$DB#$C5' '#$CB#$CF#$D2#$A6#$CE#$D8'', Fs.Count = 1, Format('%d', [Fs.Count]));
  Check(#$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$CF#$C7#$CF' '#$CE#$C5#$CD#$C1#$A4'', not Fs.Exists('/'#$CE#$C5#$CD#$C1''));

  WriteLn('== '#$E6#$C1#$CA#$CC#$C9' '#$CA' '#$D4#$C5#$CB#$C9' ==');

  Fs.AddFile('/a.txt', 10);
  Check(#$C6#$C1#$CA#$CC' '#$DA''''#$D1#$D7#$C9#$D7#$D3#$D1'', Fs.Exists('/a.txt'));
  Check(#$C6#$C1#$CA#$CC' '#$CE#$C5' '#$A4' '#$D4#$C5#$CB#$CF#$C0'', not Fs.IsDir('/a.txt'));
  Check(#$CB#$CF#$D2#$A6#$CE#$D8' '#$A6' '#$C6#$C1#$CA#$CC'', Fs.Count = 2, Format('%d', [Fs.Count]));

  Fs.AddDir('/d');
  Check(#$D4#$C5#$CB#$C1' '#$DA''''#$D1#$D7#$C9#$CC#$C1#$D3#$D8'', Fs.Exists('/d'));
  Check(#$D4#$C5#$CB#$C1' '#$A4' '#$D4#$C5#$CB#$CF#$C0'', Fs.IsDir('/d'));
  Check(#$CB#$CF#$D2#$A6#$CE#$D8', '#$C6#$C1#$CA#$CC' '#$A6' '#$D4#$C5#$CB#$C1'', Fs.Count = 3, Format('%d', [Fs.Count]));

  Check(#$CB#$CF#$D2#$A6#$CE#$D8' '#$A6#$D3#$CE#$D5#$A4'', Fs.Exists('/'));

  WriteLn('== '#$F3#$D4#$D7#$CF#$D2#$C5#$CE#$CE#$D1' '#$D4#$C5#$CB#$C9' ==');

  Check(#$CE#$CF#$D7#$C1' '#$D4#$C5#$CB#$C1' '#$D3#$D4#$D7#$CF#$D2#$C0#$A4#$D4#$D8#$D3#$D1'', Fs.MakeDir('/'#$CE#$CF#$D7#$C1''));
  Check(#$CE#$CF#$D7#$C1' '#$D4#$C5#$CB#$C1' '#$A6#$D3#$CE#$D5#$A4'', Fs.Exists('/'#$CE#$CF#$D7#$C1''));
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CE#$D1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not Fs.MakeDir('/'#$CE#$CF#$D7#$C1''));
  Check(#$D4#$C5#$CB#$C1' '#$D0#$CF#$D7#$C5#$D2#$C8' '#$C6#$C1#$CA#$CC#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not Fs.MakeDir('/a.txt'));

  WriteLn('== '#$EB#$CF#$D0#$A6#$C0#$D7#$C1#$CE#$CE#$D1' ==');

  Check(#$CB#$CF#$D0#$A6#$D1' '#$C6#$C1#$CA#$CC#$C1'', Fs.Copy('/a.txt', '/b.txt'));
  Check(#$CB#$CF#$D0#$A6#$D1' '#$A6#$D3#$CE#$D5#$A4'', Fs.Exists('/b.txt'));
  Check(#$CF#$D2#$C9#$C7#$A6#$CE#$C1#$CC' '#$CE#$C1' '#$CD#$A6#$D3#$C3#$A6'', Fs.Exists('/a.txt'));
  Check(#$CB#$CF#$D0#$A6#$D1' '#$DA' '#$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$CF#$C7#$CF' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not Fs.Copy('/'#$CE#$C5#$CD#$C1'', '/c.txt'));

  WriteLn('== '#$F7#$C9#$C4#$C1#$CC#$C5#$CE#$CE#$D1' ==');

  Check(#$C6#$C1#$CA#$CC' '#$D7#$C9#$C4#$C1#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Fs.Remove('/b.txt'));
  Check(#$D7#$C9#$C4#$C1#$CC#$C5#$CE#$CF#$C7#$CF' '#$CE#$C5#$CD#$C1#$A4'', not Fs.Exists('/b.txt'));
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D7#$C9#$C4#$C1#$CC#$C5#$CE#$CE#$D1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not Fs.Remove('/b.txt'));
  Check(#$D7#$C9#$C4#$C1#$CC#$C5#$CE#$CE#$D1' '#$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$CF#$C7#$CF' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not Fs.Remove('/'#$CE#$C5#$CD#$C1''));

  WriteLn('== '#$F0#$C5#$D2#$C5#$CC#$A6#$CB' ==');

  Check(#$D0#$C5#$D2#$C5#$CC#$A6#$CB' '#$CB#$CF#$D2#$C5#$CE#$D1' '#$D0#$D2#$C1#$C3#$C0#$A4'', Fs.List('/', E));
  Check(#$D0#$C5#$D2#$C5#$CC#$A6#$CB' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'', Length(E) > 0, Format('%d', [Length(E)]));

  Check(#$D0#$C5#$D2#$C5#$CC#$A6#$CB' '#$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$CF#$A7' '#$D4#$C5#$CB#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not Fs.List('/'#$CE#$C5#$CD#$C1'', E));

  WriteLn('== '#$ED#$C5#$D6#$A6' ==');

  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DB#$CC#$D1#$C8' '#$CE#$C5' '#$A6#$D3#$CE#$D5#$A4'', not Fs.Exists(''));
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DB#$CC#$D1#$C8' '#$CE#$C5' '#$A4' '#$D4#$C5#$CB#$CF#$C0'', not Fs.IsDir(''));
  Check(#$D7#$C9#$C4#$C1#$CC#$C5#$CE#$CE#$D1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$C7#$CF' '#$DB#$CC#$D1#$C8#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not Fs.Remove(''));

  Fs.Free;

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
