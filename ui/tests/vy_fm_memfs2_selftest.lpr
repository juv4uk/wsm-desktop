{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест TMemFs, друга частина: ReadHead ╕ Move.

  Перший тест TMemFs покрив додавання, коп╕ювання, видалення й
  перел╕к. Тут - читання вм╕сту з обмеженням довжини й
  перейменування з ус╕ма в╕дмовами.

  Запуск: vy_fm_memfs2_selftest --selftest }

program vy_fm_memfs2_selftest;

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
  Text, Err: string;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_fm_memfs2_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== ReadHead ==');

  Fs := TMemFs.Create;
  Fs.AddFile('/a.txt', 100);
  Fs.AddDir('/d');

  Err := Fs.ReadHead('/a.txt', 1000, Text);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$C6#$C1#$CA#$CC#$C1' '#$C2#$C5#$DA' '#$D0#$CF#$CD#$C9#$CC#$CB#$C9'', Err = '', Err);
  Check(#$D7#$CD#$A6#$D3#$D4' '#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'', Text <> '');
  Check(#$D7#$CD#$A6#$D3#$D4' '#$DA#$C7#$C1#$C4#$D5#$A4' '#$A6#$CD''''#$D1'', Pos('/a.txt', Text) > 0);

  Err := Fs.ReadHead('/a.txt', 5, Text);
  Check(#$CF#$C2#$CD#$C5#$D6#$C5#$CE#$CE#$D1' '#$C4#$CF#$D7#$D6#$C9#$CE#$C9' '#$C2#$C5#$DA' '#$D0#$CF#$CD#$C9#$CC#$CB#$C9'', Err = '', Err);
  Check(#$D7#$CD#$A6#$D3#$D4' '#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CF' '#$C4#$CF' 5', Length(Text) = 5, Format('%d', [Length(Text)]));

  Err := Fs.ReadHead('/a.txt', 0, Text);
  Check(#$CE#$D5#$CC#$D8#$CF#$D7#$C5' '#$CF#$C2#$CD#$C5#$D6#$C5#$CE#$CE#$D1' '#$C2#$C5#$DA' '#$D0#$CF#$CD#$C9#$CC#$CB#$C9'', Err = '', Err);
  Check(#$CE#$D5#$CC#$D8#$CF#$D7#$C5' '#$CF#$C2#$CD#$C5#$D6#$C5#$CE#$CE#$D1' '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D7#$CD#$A6#$D3#$D4'', Text = '',
    '"' + Text + '"');

  Err := Fs.ReadHead('/d', 100, Text);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$D4#$C5#$CB#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Err <> '', #$D0#$CF#$CD#$C9#$CC#$CB#$C9' '#$CE#$C5' '#$C2#$D5#$CC#$CF'');

  Err := Fs.ReadHead('/'#$CE#$C5#$CD#$C1'', 100, Text);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$CF#$C7#$CF' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Err <> '', #$D0#$CF#$CD#$C9#$CC#$CB#$C9' '#$CE#$C5' '#$C2#$D5#$CC#$CF'');

  WriteLn('== Move ==');

  Fs.Free;
  Fs := TMemFs.Create;
  Fs.AddFile('/a.txt', 10);

  Check(#$D0#$C5#$D2#$C5#$CA#$CD#$C5#$CE#$D5#$D7#$C1#$CE#$CE#$D1' '#$D0#$D2#$C1#$C3#$C0#$A4'', Fs.Move('/a.txt', '/b.txt'));
  Check(#$D3#$D4#$C1#$D2#$CF#$C7#$CF' '#$A6#$CD#$C5#$CE#$A6' '#$CE#$C5#$CD#$C1#$A4'', not Fs.Exists('/a.txt'));
  Check(#$CE#$CF#$D7#$C5' '#$A6#$CD''''#$D1' '#$A6#$D3#$CE#$D5#$A4'', Fs.Exists('/b.txt'));

  Fs.AddFile('/c.txt', 10);
  Check(#$D0#$C5#$D2#$C5#$CA#$CD#$C5#$CE#$D5#$D7#$C1#$CE#$CE#$D1' '#$CE#$C1' '#$DA#$C1#$CA#$CE#$D1#$D4#$C5' '#$A6#$CD''''#$D1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not Fs.Move('/b.txt', '/c.txt'));
  Check(#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CC#$C9#$DB#$C9#$CC#$CF#$D3#$D8'', Fs.Exists('/b.txt'));

  Check(#$D0#$C5#$D2#$C5#$CA#$CD#$C5#$CE#$D5#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$CF#$C7#$CF' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not Fs.Move('/'#$CE#$C5#$CD#$C1'', '/x.txt'));
  Check(#$D0#$C5#$D2#$C5#$CA#$CD#$C5#$CE#$D5#$D7#$C1#$CE#$CE#$D1' '#$D7' '#$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$D5' '#$D4#$C5#$CB#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not Fs.Move('/b.txt', '/'#$CE#$C5#$CD#$C1'/b.txt'));

  WriteLn('== '#$F0#$C5#$D2#$C5#$CA#$CD#$C5#$CE#$D5#$D7#$C1#$CE#$CE#$D1' '#$D4#$C5#$CB#$C9' ==');

  Fs.Free;
  Fs := TMemFs.Create;
  Fs.AddDir('/d');
  Fs.AddFile('/d/f.txt', 10);

  Check(#$D0#$C5#$D2#$C5#$CA#$CD#$C5#$CE#$D5#$D7#$C1#$CE#$CE#$D1' '#$D4#$C5#$CB#$C9' '#$D0#$D2#$C1#$C3#$C0#$A4'', Fs.Move('/d', '/e'));
  Check(#$D4#$C5#$CB#$C1' '#$CE#$C1' '#$CE#$CF#$D7#$CF#$CD#$D5' '#$CD#$A6#$D3#$C3#$A6'', Fs.Exists('/e'));

  Fs.AddDir('/g');
  Check(#$D4#$C5#$CB#$D5' '#$D7' '#$D3#$C1#$CD#$D5' '#$D3#$C5#$C2#$C5' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', not Fs.Move('/g', '/g/g'));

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
