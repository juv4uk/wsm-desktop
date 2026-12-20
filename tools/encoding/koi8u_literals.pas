{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перепису╓ кирилицю всередин╕ рядкових л╕терал╕в Pascal у байтов╕ escapes.

  Нав╕що: FPC не ма╓ кодово╖ таблиц╕ KOI8-U для джерел, тож сирий байт >= 128
  у л╕терал╕ валить зб╕рку ~Malformed UTF-8 string~ (перев╕рено на 3.2.2:
  -FcKOI8-U, -FcKOI8U, -Fc2088, -FcCP21866 - ус╕ ~Unknown codepage~).

  Коментар╕ лишаються в KOI8-U: комп╕лятор ╖х не чита╓. Байти п╕д час
  виконання т╕ сам╕, джерело комп╕лю╓ться будь-яким FPC.

  Використання: koi8u_literals ФАЙЛ  (перепису╓ на м╕сц╕, .bak поруч) }
program koi8u_literals;

{$mode objfpc}{$H-}

var
  Input, Output: Text;
  Line: ShortString;
  Out: ShortString;
  Run: ShortString;
  I, B: LongInt;
  InString, InBrace, InLine, Emitted: Boolean;
  Name: ShortString;

procedure FlushRun;
begin
  if Run <> '' then
  begin
    Out := Out + '''' + Run + '''';
    Run := '';
    Emitted := True;
  end;
end;

begin
  if ParamCount <> 1 then
  begin
    WriteLn(StdErr, 'Використання: koi8u_literals ФАЙЛ');
    Halt(2);
  end;
  Name := ParamStr(1);
  Assign(Input, Name);
  {$I-} Reset(Input); {$I+}
  if IOResult <> 0 then
  begin
    WriteLn(StdErr, 'koi8u_literals: не в╕дкрити ', Name);
    Halt(2);
  end;
  Assign(Output, Name + '.esc');
  {$I-} Rewrite(Output); {$I+}
  if IOResult <> 0 then
  begin
    WriteLn(StdErr, 'koi8u_literals: не створити ', Name, '.esc');
    Halt(2);
  end;
  InString := False;
  InBrace := False;
  InLine := False;
  while not Eof(Input) do
  begin
    ReadLn(Input, Line);
    Out := '';
    Run := '';
    Emitted := False;
    I := 1;
    while I <= Length(Line) do
    begin
      B := Ord(Line[I]);
      if InLine then
      begin
        Out := Out + Line[I];
        Inc(I);
        Continue;
      end;
      if InBrace then
      begin
        Out := Out + Line[I];
        if Line[I] = '}' then
          InBrace := False;
        Inc(I);
        Continue;
      end;
      if not InString then
      begin
        if Line[I] = '{' then
        begin
          InBrace := True;
          Out := Out + Line[I];
        end
        else if (Line[I] = '/') and (I < Length(Line)) and (Line[I + 1] = '/') then
        begin
          InLine := True;
          Out := Out + Line[I];
        end
        else if Line[I] = '''' then
        begin
          InString := True;
          Run := '';
          Emitted := False;
        end
        else
          Out := Out + Line[I];
        Inc(I);
        Continue;
      end;
      if Line[I] = '''' then
      begin
        if (I < Length(Line)) and (Line[I + 1] = '''') then
        begin
          Run := Run + '''''';
          Inc(I, 2);
          Continue;
        end;
        InString := False;
        if Run <> '' then
          FlushRun
        else if not Emitted then
          Out := Out + '''''';
        Inc(I);
        Continue;
      end;
      if B >= 128 then
      begin
        FlushRun;
        Out := Out + '#$' + HexStr(B, 2);
        Emitted := True;
      end
      else
        Run := Run + Line[I];
      Inc(I);
    end;
    if InString then
      Out := Out + '''' + Run;
    WriteLn(Output, Out);
    InLine := False;
  end;
  Close(Input);
  Close(Output);
end.
