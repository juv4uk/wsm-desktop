{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_wm: заголовок в╕кна не рветься посеред UTF-8 символа.

  Title - string[127]. Пряме присво╓ння р╕же на 127-му байт╕, а
  кирилична л╕тера займа╓ два. У результат╕ останн╕й байт ста╓
  продовженням без старту - той самий дефект, що його знайшов
  тест vy_star з╕ string[24].

  Запуск: vy_wm_title_selftest --selftest }

program vy_wm_title_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_wm;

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

{ Чи ╓ останн╕й байт продовженням UTF-8 без старту. }
function EndsMidChar(const S: string): Boolean;
var
  N, i: LongInt;
begin
  Result := False;
  N := Length(S);
  if N = 0 then
    Exit;
  if (Ord(S[N]) and $C0) <> $80 then
    Exit;
  { Останн╕й байт - продовження. Шука╓мо його стартовий байт. }
  i := N;
  while (i > 0) and ((Ord(S[i]) and $C0) = $80) do
    Dec(i);
  Result := i = 0;
end;

var
  Wm: TWm;
  Long: string;
  i: LongInt;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_wm_title_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== '#$EB#$CF#$D2#$CF#$D4#$CB#$C9#$CA' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$CE#$C5' '#$DE#$A6#$D0#$C1#$A4#$D4#$D8#$D3#$D1' ==');

  WmInit(Wm, 80, 30);
  WmAdd(Wm, 0, 0, 10, 5, 0, #$F3#$D4#$A6#$CC'');
  Check(#$CB#$CF#$D2#$CF#$D4#$CB#$C9#$CA' '#$CB#$C9#$D2#$C9#$CC#$C9#$DE#$CE#$C9#$CA' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$C3#$A6#$CC#$C9#$CA'',
    Wm.Win[Wm.Count - 1].Title = #$F3#$D4#$A6#$CC'', Wm.Win[Wm.Count - 1].Title);

  WriteLn('== '#$E4#$CF#$D7#$C7#$C9#$CA' '#$CB#$C9#$D2#$C9#$CC#$C9#$DE#$CE#$C9#$CA' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' ==');

  WmInit(Wm, 80, 30);
  Long := '';
  for i := 1 to 100 do
    Long := Long + #$F1'';
  WmAdd(Wm, 0, 0, 10, 5, 0, Long);
  Check(#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CF' '#$C4#$CF' 127 '#$C2#$C1#$CA#$D4#$A6#$D7'',
    Length(Wm.Win[Wm.Count - 1].Title) <= 127,
    Format('%d', [Length(Wm.Win[Wm.Count - 1].Title)]));
  Check(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CF' '#$CE#$C5' '#$D0#$CF#$D3#$C5#$D2#$C5#$C4' '#$D3#$C9#$CD#$D7#$CF#$CC#$C1'',
    not EndsMidChar(Wm.Win[Wm.Count - 1].Title),
    Format(#$C4#$CF#$D7#$D6#$C9#$CE#$C1' %d', [Length(Wm.Win[Wm.Count - 1].Title)]));
  Check(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CF' '#$C4#$CF' '#$D0#$C1#$D2#$CE#$CF#$A7' '#$CB#$A6#$CC#$D8#$CB#$CF#$D3#$D4#$A6' '#$C2#$C1#$CA#$D4#$A6#$D7'',
    (Length(Wm.Win[Wm.Count - 1].Title) mod 2) = 0,
    Format('%d', [Length(Wm.Win[Wm.Count - 1].Title)]));

  WriteLn('== '#$ED#$A6#$DB#$C1#$CE#$C9#$CA' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' ==');

  WmInit(Wm, 80, 30);
  Long := '';
  for i := 1 to 60 do
    Long := Long + 'a'#$F1'';
  WmAdd(Wm, 0, 0, 10, 5, 0, Long);
  Check(#$CD#$A6#$DB#$C1#$CE#$C9#$CA' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$CE#$C5' '#$D2#$D7#$C5#$D4#$D8#$D3#$D1' '#$D0#$CF#$D3#$C5#$D2#$C5#$C4' '#$D3#$C9#$CD#$D7#$CF#$CC#$C1'',
    not EndsMidChar(Wm.Win[Wm.Count - 1].Title));

  WriteLn('== '#$F0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' ==');

  WmInit(Wm, 80, 30);
  WmAdd(Wm, 0, 0, 10, 5, 0, '');
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CD'',
    Wm.Win[Wm.Count - 1].Title = '');

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
