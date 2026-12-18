{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест Utf8SafeTruncate - сп╕льного обр╕зання рядк╕в.

  В╕д ц╕╓╖ функц╕╖ залежать vy_wm, vy_proto, vy_ctrl ╕
  vy_shepherd: ус╕ вони кладуть текст у ShortString. Тест
  перев╕ря╓, що межа завжди припада╓ на межу символа.

  Запуск: vy_text_utf8_selftest --selftest }

program vy_text_utf8_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_text, vy_koi8u_text;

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

{ Чи зак╕нчу╓ться рядок на меж╕ UTF-8 символа. }
function ValidEnd(const S: string): Boolean;
var
  N, i: LongInt;
begin
  Result := True;
  N := Length(S);
  if N = 0 then
    Exit;
  if (Ord(S[N]) and $C0) <> $80 then
    Exit;
  i := N;
  while (i > 0) and ((Ord(S[i]) and $C0) = $80) do
    Dec(i);
  Result := i > 0;
end;

var
  S: string;
  TextValue, Suffix, ExpectedText: TKoi8UText;
  Buffer, SuffixBuffer, ExpectedBuffer: array[0..511] of Byte;
  ByteValue: Byte;
  AllBytesOk, InitOk: Boolean;
  i, N: LongInt;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_text_utf8_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== '#$EB#$CF#$D2#$CF#$D4#$CB#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$DE#$A6#$D0#$C1#$A4#$D4#$D8#$D3#$D1' ==');

  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'', Utf8SafeTruncate('', 10) = '');
  Check(#$CB#$CF#$D2#$CF#$D4#$DB#$C9#$CA' '#$DA#$C1' '#$CD#$C5#$D6#$D5'', Utf8SafeTruncate(#$C1#$C2'', 10) = #$C1#$C2'');
  Check(#$D2#$A6#$D7#$CE#$CF' '#$D0#$CF' '#$CD#$C5#$D6#$A6'', Utf8SafeTruncate(#$C1#$C2'', 4) = #$C1#$C2'');

  WriteLn('== '#$EB#$C9#$D2#$C9#$CC#$C9#$C3#$D1' (2 '#$C2#$C1#$CA#$D4#$C9') ==');

  S := #$C1#$C2#$D7#$C7#$C4'';  { 10 байт╕в }
  Check(#$CD#$C5#$D6#$C1' 10 - '#$D5#$D3#$C5'', Utf8SafeTruncate(S, 10) = S);
  Check(#$CD#$C5#$D6#$C1' 9 - '#$DE#$CF#$D4#$C9#$D2#$C9' '#$CC#$A6#$D4#$C5#$D2#$C9'', Utf8SafeTruncate(S, 9) = #$C1#$C2#$D7#$C7'',
    Utf8SafeTruncate(S, 9));
  Check(#$CD#$C5#$D6#$C1' 8 - '#$DE#$CF#$D4#$C9#$D2#$C9' '#$CC#$A6#$D4#$C5#$D2#$C9'', Utf8SafeTruncate(S, 8) = #$C1#$C2#$D7#$C7'');
  Check(#$CD#$C5#$D6#$C1' 7 - '#$D4#$D2#$C9' '#$CC#$A6#$D4#$C5#$D2#$C9'', Utf8SafeTruncate(S, 7) = #$C1#$C2#$D7'',
    Utf8SafeTruncate(S, 7));
  Check(#$CD#$C5#$D6#$C1' 1 - '#$CE#$A6#$DE#$CF#$C7#$CF'', Utf8SafeTruncate(S, 1) = '',
    '"' + Utf8SafeTruncate(S, 1) + '"');
  Check(#$CD#$C5#$D6#$C1' 0 - '#$CE#$A6#$DE#$CF#$C7#$CF'', Utf8SafeTruncate(S, 0) = '');

  WriteLn('== '#$ED#$C5#$D6#$C1' '#$DA#$C1#$D7#$D6#$C4#$C9' '#$CE#$C1' '#$CD#$C5#$D6#$A6' '#$D3#$C9#$CD#$D7#$CF#$CC#$C1' ==');

  S := '';
  for i := 1 to 40 do
    S := S + #$F1'';
  Check(#$D5#$D3#$A6' '#$CD#$C5#$D6#$A6' '#$D7#$A6#$C4' 0 '#$C4#$CF' 80 '#$C4#$C1#$C0#$D4#$D8' '#$D7#$C1#$CC#$A6#$C4#$CE#$C9#$CA' '#$CB#$A6#$CE#$C5#$C3#$D8'', True);
  for N := 0 to Length(S) do
    if not ValidEnd(Utf8SafeTruncate(S, N)) then
    begin
      Check(Format(#$CD#$C5#$D6#$C1' %d '#$D2#$D7#$C5' '#$D3#$C9#$CD#$D7#$CF#$CC'', [N]), False,
        #$CF#$C2#$A6#$D2#$D7#$C1#$CE#$CF' '#$D0#$CF#$D3#$C5#$D2#$C5#$C4' '#$D3#$C9#$CD#$D7#$CF#$CC#$C1'');
      Break;
    end;

  WriteLn('== '#$FE#$CF#$D4#$C9#$D2#$C9#$C2#$C1#$CA#$D4#$CF#$D7#$A6' '#$D3#$C9#$CD#$D7#$CF#$CC#$C9' ==');

  { Емукодз╕ збира╓мо з байт╕в, щоб не залежати в╕д кодування джерела:
    U+1F600 = F0 9F 98 80. }
  S := #$F0#$9F#$98#$80 + #$F0#$9F#$98#$81;
  Check(#$C4#$D7#$C1' '#$DE#$CF#$D4#$C9#$D2#$C9#$C2#$C1#$CA#$D4#$CF#$D7#$A6' '#$D3#$C9#$CD#$D7#$CF#$CC#$C9', '#$CD#$C5#$D6#$C1' 8 - '#$D5#$D3#$C5'', Utf8SafeTruncate(S, 8) = S);
  Check(#$CD#$C5#$D6#$C1' 7 - '#$CF#$C4#$C9#$CE' '#$D3#$C9#$CD#$D7#$CF#$CC'', Utf8SafeTruncate(S, 7) = Copy(S, 1, 4),
    Format('%d '#$C2#$C1#$CA#$D4#$A6#$D7'', [Length(Utf8SafeTruncate(S, 7))]));
  Check(#$CD#$C5#$D6#$C1' 5 - '#$CF#$C4#$C9#$CE' '#$D3#$C9#$CD#$D7#$CF#$CC'', Utf8SafeTruncate(S, 5) = Copy(S, 1, 4));
  Check(#$CD#$C5#$D6#$C1' 3 - '#$CE#$A6#$DE#$CF#$C7#$CF'', Utf8SafeTruncate(S, 3) = '',
    Format('%d '#$C2#$C1#$CA#$D4#$A6#$D7'', [Length(Utf8SafeTruncate(S, 3))]));
  Check(#$CD#$C5#$D6#$C1' 1 - '#$CE#$A6#$DE#$CF#$C7#$CF'', Utf8SafeTruncate(S, 1) = '');

  Check(#$D5#$D3#$A6' '#$CD#$C5#$D6#$A6' 0..8 '#$C4#$C1#$C0#$D4#$D8' '#$D7#$C1#$CC#$A6#$C4#$CE#$C9#$CA' '#$CB#$A6#$CE#$C5#$C3#$D8'', True);
  for N := 0 to Length(S) do
    if not ValidEnd(Utf8SafeTruncate(S, N)) then
    begin
      Check(Format(#$DE#$CF#$D4#$C9#$D2#$C9#$C2#$C1#$CA#$D4#$CF#$D7#$C9#$CA', '#$CD#$C5#$D6#$C1' %d '#$D2#$D7#$C5' '#$D3#$C9#$CD#$D7#$CF#$CC'', [N]), False, #$CF#$C2#$A6#$D2#$D7#$C1#$CE#$CF'');
      Break;
    end;

  WriteLn('== '#$FA#$A6#$D0#$D3#$CF#$D7#$C1#$CE#$C9#$CA' '#$D7#$C8#$A6#$C4' ==');

  { Об╕рвана посл╕довн╕сть: стартовий байт двобaйтового символа
    без продовження. }
  S := #$D0;
  Check(#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C9#$CA' '#$D3#$D4#$C1#$D2#$D4#$CF#$D7#$C9#$CA' '#$C2#$C1#$CA#$D4' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8'', True);
  Check(#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C9#$CA' '#$CE#$C5' '#$C4#$CF#$D7#$DB#$C9#$CA' '#$DA#$C1' '#$CD#$C5#$D6#$D5'', Length(Utf8SafeTruncate(S, 1)) <= 1);
  Check(#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C9#$CA' '#$DA' '#$CD#$C5#$D6#$C5#$C0' 5 '#$CE#$C5' '#$C4#$CF#$D7#$DB#$C9#$CA' '#$DA#$C1' '#$D2#$D1#$C4#$CF#$CB'',
    Length(Utf8SafeTruncate(S, 5)) = 1,
    Format('%d', [Length(Utf8SafeTruncate(S, 5))]));

  { Самотн╕й байт-продовження без старту. }
  S := #$80#$80#$80;
  Check(#$D3#$C1#$CD#$CF#$D4#$CE#$A6' '#$D0#$D2#$CF#$C4#$CF#$D7#$D6#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$D7#$C1#$CC#$D1#$D4#$D8'', True);
  Check(#$D3#$C1#$CD#$CF#$D4#$CE#$A6' '#$D0#$D2#$CF#$C4#$CF#$D7#$D6#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$C4#$CF#$D7#$DB#$A6' '#$DA#$C1' '#$CD#$C5#$D6#$D5'',
    Length(Utf8SafeTruncate(S, 2)) <= 2);

  { Порожн╕й стартовий байт 4-байтово╖ посл╕довност╕. }
  S := #$F0 + 'ab';
  Check(#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C9#$CA' 4-'#$C2#$C1#$CA#$D4#$CF#$D7#$C9#$CA' '#$D3#$D4#$C1#$D2#$D4' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8'', True);
  Check(#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C9#$CA' 4-'#$C2#$C1#$CA#$D4#$CF#$D7#$C9#$CA' '#$CE#$C5' '#$C4#$CF#$D7#$DB#$C9#$CA' '#$DA#$C1' '#$D2#$D1#$C4#$CF#$CB'',
    Length(Utf8SafeTruncate(S, 10)) = 3);

  WriteLn('== '#$ED#$A6#$DB#$C1#$CE#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4' ==');

  S := 'a'#$F1'b'#$E0'c'#$B4'';
  for N := 0 to Length(S) do
    if not ValidEnd(Utf8SafeTruncate(S, N)) then
    begin
      Check(Format(#$CD#$A6#$DB#$C1#$CE#$C9#$CA', '#$CD#$C5#$D6#$C1' %d', [N]), False, #$CF#$C2#$A6#$D2#$D7#$C1#$CE#$CF'');
      Break;
    end;
  Check(#$CD#$A6#$DB#$C1#$CE#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4' '#$CF#$C2#$D2#$A6#$DA#$C1#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA#$D0#$C5#$DE#$CE#$CF'', True);

  WriteLn('== '#$FA#$D2#$A6#$DA' '#$D7#$CE#$D5#$D4#$D2#$A6#$DB#$CE#$D8#$CF#$C7#$CF' '#$D4#$C5#$CB#$D3#$D4#$D5' KOI8-U ==');

  { Зр╕з не волод╕╓ буфером ╕ не перекодову╓ його. Кожне значення
    00..FF ма╓ лишитися точним байтом ╕ одн╕╓ю текстовою позиц╕╓ю. }
  for i := 0 to 255 do
    Buffer[i] := i;
  InitOk := Koi8UTextInit(TextValue, @Buffer[0], 256, 512);
  Check(#$A6#$CE#$A6#$C3#$A6#$C1#$CC#$A6#$DA#$C1#$C3#$A6#$D1' '#$DA#$D2#$A6#$DA#$D5' '#$CE#$C1#$C4' '#$C7#$CF#$D4#$CF#$D7#$C9#$CD' KOI8-U '#$C2#$D5#$C6#$C5#$D2#$CF#$CD'', InitOk);
  Check(#$C4#$CF#$D7#$D6#$C9#$CE#$C1' '#$DA#$D2#$A6#$DA#$D5' '#$C4#$CF#$D2#$A6#$D7#$CE#$C0#$A4' '#$CB#$A6#$CC#$D8#$CB#$CF#$D3#$D4#$A6' '#$C2#$C1#$CA#$D4#$A6#$D7'',
    TextValue.ByteLength = 256);
  AllBytesOk := InitOk;
  if InitOk then
    for i := 0 to 255 do
      if (not Koi8UTextByteAt(TextValue, i, ByteValue)) or
         (ByteValue <> i) or (TextValue.Data[i] <> i) then
        AllBytesOk := False;
  Check(#$D5#$D3#$A6' '#$C2#$C1#$CA#$D4#$C9' 00..FF '#$DE#$C9#$D4#$C1#$C0#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$DA#$CD#$A6#$CE'', AllBytesOk);

  ByteValue := $FF;
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$DA#$C1' '#$CB#$A6#$CE#$C3#$C5#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$CA' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$CE#$D5#$CC#$D8'',
    (not Koi8UTextByteAt(TextValue, 256, ByteValue)) and
    (ByteValue = 0));
  Check(#$CE#$C5#$C7#$C1#$D4#$C9#$D7#$CE#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not Koi8UTextByteAt(TextValue, -1, ByteValue));

  { Контрольн╕ байти, NUL та append. }
  Buffer[0] := $00;
  Buffer[1] := $A4;
  Buffer[2] := $B4;
  Check(#$D0#$C5#$D2#$C5#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1' '#$C4#$CF#$D7#$D6#$C9#$CE#$C9' '#$CC#$C9#$DB#$C1#$A4' NUL/A4/B4',
    Koi8UTextInit(TextValue, @Buffer[0], 3, 5));
  Check(#$C4#$CF#$C4#$C1#$D7#$C1#$CE#$CE#$D1' $FF '#$CD#$C1#$A4' '#$D5#$D3#$D0#$A6#$C8'',
    Koi8UTextAppendByte(TextValue, $FF));
  SuffixBuffer[0] := $A6;
  Check(#$A6#$CE#$A6#$C3#$A6#$C1#$CC#$A6#$DA#$C1#$C3#$A6#$D1' '#$D3#$D5#$C6#$A6#$CB#$D3#$C1'', Koi8UTextInit(Suffix, @SuffixBuffer[0], 1, 1));
  Check(#$C4#$CF#$C4#$C1#$D7#$C1#$CE#$CE#$D1' '#$D3#$D5#$C6#$A6#$CB#$D3#$C1' '#$CD#$C1#$A4' '#$D5#$D3#$D0#$A6#$C8'', Koi8UTextAppend(TextValue, Suffix));

  ExpectedBuffer[0] := $00;
  ExpectedBuffer[1] := $A4;
  ExpectedBuffer[2] := $B4;
  ExpectedBuffer[3] := $FF;
  ExpectedBuffer[4] := $A6;
  Check(#$CF#$DE#$A6#$CB#$D5#$D7#$C1#$CE#$C9#$CA' '#$DA#$D2#$A6#$DA' '#$A6#$CE#$A6#$C3#$A6#$C1#$CC#$A6#$DA#$CF#$D7#$C1#$CE#$CF'',
    Koi8UTextInit(ExpectedText, @ExpectedBuffer[0], 5, 5));
  Check('append '#$DA#$C2#$C5#$D2#$A6#$C7' '#$D4#$CF#$DE#$CE#$A6' '#$C2#$C1#$CA#$D4#$C9' '#$D4#$C1' '#$A7#$C8#$CE#$A6#$CA' '#$D0#$CF#$D2#$D1#$C4#$CF#$CB'',
    Koi8UTextEqual(TextValue, ExpectedText));

  { Переповнення ма╓ бути атомарним: ан╕ довжина, ан╕ байти не зм╕нюються. }
  Check(#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1' append '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not Koi8UTextAppendByte(TextValue, $55));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9' '#$C2#$D5#$C6#$C5#$D2' '#$A6' '#$C4#$CF#$D7#$D6#$C9#$CE#$C1' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$CC#$C9#$D3#$D1'',
    Koi8UTextEqual(TextValue, ExpectedText) and (TextValue.ByteLength = 5));
  Check(#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' '#$C2#$D5#$C6#$C5#$D2' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not Koi8UTextInit(Suffix, nil, 1, 1));
  Koi8UTextClear(TextValue);
  Check(#$CF#$DE#$C9#$DD#$C5#$CE#$CE#$D1' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$C2#$D5#$C6#$C5#$D2' '#$A6' '#$D3#$CB#$C9#$C4#$C1#$A4' '#$C4#$CF#$D7#$D6#$C9#$CE#$D5'',
    (TextValue.Data = @Buffer[0]) and (TextValue.ByteLength = 0));
  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
