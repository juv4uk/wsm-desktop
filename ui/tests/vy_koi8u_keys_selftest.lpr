{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест розкладки: скан-код клав╕ш╕ мусить давати р╕вно той байт, який
  стандартна таблиця KOI8-U (RFC 2319) признача╓ в╕дпов╕дн╕й л╕тер╕. }
program vy_koi8u_keys_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}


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
    WriteLn('FAIL: скан-код ', Code, ' (', Letter, ') - чекали $',
      HexStr(Want, 2), ', отримали $', HexStr(Got, 2));
    Inc(Failures);
  end;
end;

{ Л╕тери укра╖нсько╖ абетки: позиц╕╖ клав╕ш з xkb ua(legacy), байти з KOI8-U. }
procedure CheckLayout;
begin
  Expect(16, False, $CA, 'й'); Expect(16, True, $EA, 'Й');
  Expect(17, False, $C3, 'ц'); Expect(17, True, $E3, 'Ц');
  Expect(18, False, $D5, 'у'); Expect(18, True, $F5, 'У');
  Expect(19, False, $CB, 'к'); Expect(19, True, $EB, 'К');
  Expect(20, False, $C5, 'е'); Expect(20, True, $E5, 'Е');
  Expect(21, False, $CE, 'н'); Expect(21, True, $EE, 'Н');
  Expect(22, False, $C7, 'г'); Expect(22, True, $E7, 'Г');
  Expect(23, False, $DB, 'ш'); Expect(23, True, $FB, 'Ш');
  Expect(24, False, $DD, 'щ'); Expect(24, True, $FD, 'Щ');
  Expect(25, False, $DA, 'з'); Expect(25, True, $FA, 'З');
  Expect(26, False, $C8, 'х'); Expect(26, True, $E8, 'Х');
  Expect(27, False, $A7, '╖'); Expect(27, True, $B7, '╥');

  Expect(30, False, $C6, 'ф'); Expect(30, True, $E6, 'Ф');
  Expect(31, False, $A6, '╕'); Expect(31, True, $B6, '╤');
  Expect(32, False, $D7, 'в'); Expect(32, True, $F7, 'В');
  Expect(33, False, $C1, 'а'); Expect(33, True, $E1, 'А');
  Expect(34, False, $D0, 'п'); Expect(34, True, $F0, 'П');
  Expect(35, False, $D2, 'р'); Expect(35, True, $F2, 'Р');
  Expect(36, False, $CF, 'о'); Expect(36, True, $EF, 'О');
  Expect(37, False, $CC, 'л'); Expect(37, True, $EC, 'Л');
  Expect(38, False, $C4, 'д'); Expect(38, True, $E4, 'Д');
  Expect(39, False, $D6, 'ж'); Expect(39, True, $F6, 'Ж');
  Expect(40, False, $A4, '╓'); Expect(40, True, $B4, '╢');

  Expect(44, False, $D1, 'я'); Expect(44, True, $F1, 'Я');
  Expect(45, False, $DE, 'ч'); Expect(45, True, $FE, 'Ч');
  Expect(46, False, $D3, 'с'); Expect(46, True, $F3, 'С');
  Expect(47, False, $CD, 'м'); Expect(47, True, $ED, 'М');
  Expect(48, False, $C9, 'и'); Expect(48, True, $E9, 'И');
  Expect(49, False, $D4, 'т'); Expect(49, True, $F4, 'Т');
  Expect(50, False, $D8, 'ь'); Expect(50, True, $F8, 'Ь');
  Expect(51, False, $C2, 'б'); Expect(51, True, $E2, 'Б');
  Expect(52, False, $C0, 'ю'); Expect(52, True, $E0, 'Ю');
  Expect(43, False, $AD, '╜'); Expect(43, True, $BD, '╫');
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
  begin WriteLn('FAIL: в╕д''╓мний скан-код дав байт'); Inc(Failures); end;
  if Koi8uLetter(Koi8uKeyMax + 1, False) <> 0 then
  begin WriteLn('FAIL: скан-код поза таблицею дав байт'); Inc(Failures); end;
  if Koi8uLetter(1, False) <> 0 then
  begin WriteLn('FAIL: Esc дав л╕теру'); Inc(Failures); end;

  Seen := 0;
  for Code := 0 to Koi8uKeyMax do
  begin
    Lo := Koi8uLetter(Code, False);
    Up := Koi8uLetter(Code, True);
    if Lo = 0 then
    begin
      if Up <> 0 then
      begin WriteLn('FAIL: скан-код ', Code, ' ма╓ Shift-л╕теру без мало╖'); Inc(Failures); end;
      Continue;
    end;
    Inc(Seen);
    { KOI8-U: нижн╕ 128 - ASCII identity, кирилиця лише у верхн╕й половин╕. }
    if (Lo < $80) or (Up < $80) then
    begin WriteLn('FAIL: скан-код ', Code, ' да╓ ASCII-байт'); Inc(Failures); end;
    { Велика л╕тера в╕др╕зня╓ться р╕вно на $20, кр╕м чотирьох укра╖нських,
      як╕ стандарт ставить у $A4/$A6/$A7/$AD ╕ $B4/$B6/$B7/$BD. }
    if (Up - Lo <> $20) and (Up - Lo <> $10) then
    begin WriteLn('FAIL: скан-код ', Code, ' - р╕зниця рег╕стр╕в $',
      HexStr(Up - Lo, 2)); Inc(Failures); end;
    if not Koi8uIsLetterByte(Lo) or not Koi8uIsLetterByte(Up) then
    begin WriteLn('FAIL: байт скан-коду ', Code, ' не розп╕знано як л╕теру'); Inc(Failures); end;
    for Other := Code + 1 to Koi8uKeyMax do
      if Koi8uLetter(Other, False) = Lo then
      begin WriteLn('FAIL: байт $', HexStr(Lo, 2), ' видають два скан-коди'); Inc(Failures); end;
  end;

  { Укра╖нська абетка - 33 л╕тери, ╕ кожна ма╓ свою клав╕шу. }
  if Seen <> 33 then
  begin WriteLn('FAIL: л╕тер у розкладц╕ ', Seen, ', чекали 33'); Inc(Failures); end;

  if Koi8uIsLetterByte(Ord('A')) then
  begin WriteLn('FAIL: ASCII-байт визнано л╕терою KOI8-U'); Inc(Failures); end;
  if Koi8uIsLetterByte(0) then
  begin WriteLn('FAIL: нульовий байт визнано л╕терою'); Inc(Failures); end;
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Failures := 0;
  CheckLayout;
  CheckTableProperties;
  if Failures > 0 then
  begin
    WriteLn('vy_koi8u_keys_selftest: FAIL ', Failures);
    Halt(1);
  end;
  WriteLn('vy_koi8u_keys_selftest: PASS 33 л╕тери, таблиця KOI8-U');
end.
