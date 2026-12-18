{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест розкладки: скан-код клав╕ш╕ мусить давати р╕вно той байт, який
  стандартна таблиця KOI8-U (RFC 2319) признача╓ в╕дпов╕дн╕й л╕тер╕. }
program vy_koi8u_keys_selftest;

{$mode objfpc}{$H+}
{$codepage UTF8}

uses
  vy_koi8u_keys;

var
  Failures: LongInt;

procedure Expect(Code: LongInt; Shift: Boolean; Want: Byte; const Letter: ShortString);
var
  Got: Byte;
begin
  Got := Koi8uLetter(Code, Shift);
  if Got <> Want then
  begin
    WriteLn('FAIL: '#$D3#$CB#$C1#$CE'-'#$CB#$CF#$C4' ', Code, ' (', Letter, ') - '#$DE#$C5#$CB#$C1#$CC#$C9' $',
      HexStr(Want, 2), ', '#$CF#$D4#$D2#$C9#$CD#$C1#$CC#$C9' $', HexStr(Got, 2));
    Inc(Failures);
  end;
end;

{ Л╕тери укра╖нсько╖ абетки: позиц╕╖ клав╕ш з xkb ua(legacy), байти з KOI8-U. }
procedure CheckLayout;
begin
  Expect(16, False, $CA, #$CA''); Expect(16, True, $EA, #$EA'');
  Expect(17, False, $C3, #$C3''); Expect(17, True, $E3, #$E3'');
  Expect(18, False, $D5, #$D5''); Expect(18, True, $F5, #$F5'');
  Expect(19, False, $CB, #$CB''); Expect(19, True, $EB, #$EB'');
  Expect(20, False, $C5, #$C5''); Expect(20, True, $E5, #$E5'');
  Expect(21, False, $CE, #$CE''); Expect(21, True, $EE, #$EE'');
  Expect(22, False, $C7, #$C7''); Expect(22, True, $E7, #$E7'');
  Expect(23, False, $DB, #$DB''); Expect(23, True, $FB, #$FB'');
  Expect(24, False, $DD, #$DD''); Expect(24, True, $FD, #$FD'');
  Expect(25, False, $DA, #$DA''); Expect(25, True, $FA, #$FA'');
  Expect(26, False, $C8, #$C8''); Expect(26, True, $E8, #$E8'');
  Expect(27, False, $A7, #$A7''); Expect(27, True, $B7, #$B7'');

  Expect(30, False, $C6, #$C6''); Expect(30, True, $E6, #$E6'');
  Expect(31, False, $A6, #$A6''); Expect(31, True, $B6, #$B6'');
  Expect(32, False, $D7, #$D7''); Expect(32, True, $F7, #$F7'');
  Expect(33, False, $C1, #$C1''); Expect(33, True, $E1, #$E1'');
  Expect(34, False, $D0, #$D0''); Expect(34, True, $F0, #$F0'');
  Expect(35, False, $D2, #$D2''); Expect(35, True, $F2, #$F2'');
  Expect(36, False, $CF, #$CF''); Expect(36, True, $EF, #$EF'');
  Expect(37, False, $CC, #$CC''); Expect(37, True, $EC, #$EC'');
  Expect(38, False, $C4, #$C4''); Expect(38, True, $E4, #$E4'');
  Expect(39, False, $D6, #$D6''); Expect(39, True, $F6, #$F6'');
  Expect(40, False, $A4, #$A4''); Expect(40, True, $B4, #$B4'');

  Expect(44, False, $D1, #$D1''); Expect(44, True, $F1, #$F1'');
  Expect(45, False, $DE, #$DE''); Expect(45, True, $FE, #$FE'');
  Expect(46, False, $D3, #$D3''); Expect(46, True, $F3, #$F3'');
  Expect(47, False, $CD, #$CD''); Expect(47, True, $ED, #$ED'');
  Expect(48, False, $C9, #$C9''); Expect(48, True, $E9, #$E9'');
  Expect(49, False, $D4, #$D4''); Expect(49, True, $F4, #$F4'');
  Expect(50, False, $D8, #$D8''); Expect(50, True, $F8, #$F8'');
  Expect(51, False, $C2, #$C2''); Expect(51, True, $E2, #$E2'');
  Expect(52, False, $C0, #$C0''); Expect(52, True, $E0, #$E0'');
  Expect(43, False, $AD, #$AD''); Expect(43, True, $BD, #$BD'');
end;

{ Властивост╕ само╖ таблиц╕ KOI8-U, а не конкретних клав╕ш. }
procedure CheckTableProperties;
var
  Code, Other: LongInt;
  Lo, Up: Byte;
  Seen: LongInt;
begin
  { Поза д╕апазоном ╕ на небуквених клав╕шах - 0, а не випадковий байт. }
  if Koi8uLetter(-1, False) <> 0 then
  begin WriteLn('FAIL: '#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$D3#$CB#$C1#$CE'-'#$CB#$CF#$C4' '#$C4#$C1#$D7' '#$C2#$C1#$CA#$D4''); Inc(Failures); end;
  if Koi8uLetter(Koi8uKeyMax + 1, False) <> 0 then
  begin WriteLn('FAIL: '#$D3#$CB#$C1#$CE'-'#$CB#$CF#$C4' '#$D0#$CF#$DA#$C1' '#$D4#$C1#$C2#$CC#$C9#$C3#$C5#$C0' '#$C4#$C1#$D7' '#$C2#$C1#$CA#$D4''); Inc(Failures); end;
  if Koi8uLetter(1, False) <> 0 then
  begin WriteLn('FAIL: Esc '#$C4#$C1#$D7' '#$CC#$A6#$D4#$C5#$D2#$D5''); Inc(Failures); end;

  Seen := 0;
  for Code := 0 to Koi8uKeyMax do
  begin
    Lo := Koi8uLetter(Code, False);
    Up := Koi8uLetter(Code, True);
    if Lo = 0 then
    begin
      if Up <> 0 then
      begin WriteLn('FAIL: '#$D3#$CB#$C1#$CE'-'#$CB#$CF#$C4' ', Code, ' '#$CD#$C1#$A4' Shift-'#$CC#$A6#$D4#$C5#$D2#$D5' '#$C2#$C5#$DA' '#$CD#$C1#$CC#$CF#$A7''); Inc(Failures); end;
      Continue;
    end;
    Inc(Seen);
    { KOI8-U: нижн╕ 128 - ASCII identity, кирилиця лише у верхн╕й половин╕. }
    if (Lo < $80) or (Up < $80) then
    begin WriteLn('FAIL: '#$D3#$CB#$C1#$CE'-'#$CB#$CF#$C4' ', Code, ' '#$C4#$C1#$A4' ASCII-'#$C2#$C1#$CA#$D4''); Inc(Failures); end;
    { Велика л╕тера в╕др╕зня╓ться р╕вно на $20, кр╕м чотирьох укра╖нських,
      як╕ стандарт ставить у $A4/$A6/$A7/$AD ╕ $B4/$B6/$B7/$BD. }
    if (Up - Lo <> $20) and (Up - Lo <> $10) then
    begin WriteLn('FAIL: '#$D3#$CB#$C1#$CE'-'#$CB#$CF#$C4' ', Code, ' - '#$D2#$A6#$DA#$CE#$C9#$C3#$D1' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$A6#$D7' $',
      HexStr(Up - Lo, 2)); Inc(Failures); end;
    if not Koi8uIsLetterByte(Lo) or not Koi8uIsLetterByte(Up) then
    begin WriteLn('FAIL: '#$C2#$C1#$CA#$D4' '#$D3#$CB#$C1#$CE'-'#$CB#$CF#$C4#$D5' ', Code, ' '#$CE#$C5' '#$D2#$CF#$DA#$D0#$A6#$DA#$CE#$C1#$CE#$CF' '#$D1#$CB' '#$CC#$A6#$D4#$C5#$D2#$D5''); Inc(Failures); end;
    for Other := Code + 1 to Koi8uKeyMax do
      if Koi8uLetter(Other, False) = Lo then
      begin WriteLn('FAIL: '#$C2#$C1#$CA#$D4' $', HexStr(Lo, 2), ' '#$D7#$C9#$C4#$C1#$C0#$D4#$D8' '#$C4#$D7#$C1' '#$D3#$CB#$C1#$CE'-'#$CB#$CF#$C4#$C9''); Inc(Failures); end;
  end;

  { Укра╖нська абетка - 33 л╕тери, ╕ кожна ма╓ свою клав╕шу. }
  if Seen <> 33 then
  begin WriteLn('FAIL: '#$CC#$A6#$D4#$C5#$D2' '#$D5' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$C3#$A6' ', Seen, ', '#$DE#$C5#$CB#$C1#$CC#$C9' 33'); Inc(Failures); end;

  if Koi8uIsLetterByte(Ord('A')) then
  begin WriteLn('FAIL: ASCII-'#$C2#$C1#$CA#$D4' '#$D7#$C9#$DA#$CE#$C1#$CE#$CF' '#$CC#$A6#$D4#$C5#$D2#$CF#$C0' KOI8-U'); Inc(Failures); end;
  if Koi8uIsLetterByte(0) then
  begin WriteLn('FAIL: '#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' '#$C2#$C1#$CA#$D4' '#$D7#$C9#$DA#$CE#$C1#$CE#$CF' '#$CC#$A6#$D4#$C5#$D2#$CF#$C0''); Inc(Failures); end;
end;

begin
  Failures := 0;
  CheckLayout;
  CheckTableProperties;
  if Failures > 0 then
  begin
    WriteLn('vy_koi8u_keys_selftest: FAIL ', Failures);
    Halt(1);
  end;
  WriteLn('vy_koi8u_keys_selftest: PASS 33 '#$CC#$A6#$D4#$C5#$D2#$C9', '#$D4#$C1#$C2#$CC#$C9#$C3#$D1' KOI8-U');
end.
