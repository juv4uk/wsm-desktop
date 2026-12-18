{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Диференц╕йний самотест KOI8-U проти еталонно╖ таблиц╕ CP21866 (RFC 2319).

  Перев╕ря╓: (1) кожен ╕з 256 байт╕в проти окремо вписано╖ еталонно╖ таблиц╕,
  (2) б╕╓ктивн╕сть кодування, (3) якор╕ RFC 2319 для укра╖нських л╕тер,
  (4) строг╕ перетворення KOI8-U <-> UTF-8, включно з в╕дмовами на
  некоректному UTF-8 ╕ на символах поза KOI8-U. }
program koi8u_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, koi8u;

const
  { Еталон незалежно в╕д таблиц╕ в unit-╕: якщо в koi8u.pas з╕псовано число,
    тест це побачить. Джерело - кодек CP21866 (Python) ╕ RFC 2319. }
  Expected: array[0..255] of LongWord = (
    $0000, $0001, $0002, $0003, $0004, $0005, $0006, $0007,
    $0008, $0009, $000A, $000B, $000C, $000D, $000E, $000F,
    $0010, $0011, $0012, $0013, $0014, $0015, $0016, $0017,
    $0018, $0019, $001A, $001B, $001C, $001D, $001E, $001F,
    $0020, $0021, $0022, $0023, $0024, $0025, $0026, $0027,
    $0028, $0029, $002A, $002B, $002C, $002D, $002E, $002F,
    $0030, $0031, $0032, $0033, $0034, $0035, $0036, $0037,
    $0038, $0039, $003A, $003B, $003C, $003D, $003E, $003F,
    $0040, $0041, $0042, $0043, $0044, $0045, $0046, $0047,
    $0048, $0049, $004A, $004B, $004C, $004D, $004E, $004F,
    $0050, $0051, $0052, $0053, $0054, $0055, $0056, $0057,
    $0058, $0059, $005A, $005B, $005C, $005D, $005E, $005F,
    $0060, $0061, $0062, $0063, $0064, $0065, $0066, $0067,
    $0068, $0069, $006A, $006B, $006C, $006D, $006E, $006F,
    $0070, $0071, $0072, $0073, $0074, $0075, $0076, $0077,
    $0078, $0079, $007A, $007B, $007C, $007D, $007E, $007F,
    $2500, $2502, $250C, $2510, $2514, $2518, $251C, $2524,
    $252C, $2534, $253C, $2580, $2584, $2588, $258C, $2590,
    $2591, $2592, $2593, $2320, $25A0, $2219, $221A, $2248,
    $2264, $2265, $00A0, $2321, $00B0, $00B2, $00B7, $00F7,
    $2550, $2551, $2552, $0451, $0454, $2554, $0456, $0457,
    $2557, $2558, $2559, $255A, $255B, $0491, $255D, $255E,
    $255F, $2560, $2561, $0401, $0404, $2563, $0406, $0407,
    $2566, $2567, $2568, $2569, $256A, $0490, $256C, $00A9,
    $044E, $0430, $0431, $0446, $0434, $0435, $0444, $0433,
    $0445, $0438, $0439, $043A, $043B, $043C, $043D, $043E,
    $043F, $044F, $0440, $0441, $0442, $0443, $0436, $0432,
    $044C, $044B, $0437, $0448, $044D, $0449, $0447, $044A,
    $042E, $0410, $0411, $0426, $0414, $0415, $0424, $0413,
    $0425, $0418, $0419, $041A, $041B, $041C, $041D, $041E,
    $041F, $042F, $0420, $0421, $0422, $0423, $0416, $0412,
    $042C, $042B, $0417, $0428, $042D, $0429, $0427, $042A
  );

var
  Failures: LongInt;
  Checks: LongInt;

procedure Check(const What: ShortString; Ok: Boolean);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Failures);
    WriteLn(StdErr, 'FAIL: ', What);
  end;
end;

var
  I: LongInt;
  B: Byte;
  Cp: LongWord;
  Src: array[0..255] of Byte;
  Utf: array[0..1023] of Byte;
  Back: array[0..1023] of Byte;
  Written, BackWritten: LongInt;
  Text: ShortString;

begin
  Failures := 0;
  Checks := 0;

  { 1. Повна таблиця. }
  for I := 0 to 255 do
  begin
    B := Byte(I);
    Check(#$D4#$C1#$C2#$CC#$C9#$C3#$D1' '#$C2#$C1#$CA#$D4#$C1' ' + ShortString(IntToStr(I)),
      Koi8uToCodepoint(B) = Expected[I]);
  end;

  { 2. Б╕╓ктивн╕сть. }
  for I := 0 to 255 do
  begin
    B := Byte(I);
    Cp := Koi8uToCodepoint(B);
    Check(#$DA#$D7#$CF#$D2#$CF#$D4#$CE#$C5' '#$D7#$A6#$C4#$CF#$C2#$D2#$C1#$D6#$C5#$CE#$CE#$D1' ' + ShortString(IntToStr(I)),
      CodepointToKoi8u(Cp, B) and (B = Byte(I)));
  end;

  { 3. Контрольн╕ значення укра╖нських л╕тер за RFC 2319. }
  Check('0xA4 = U+0454', Koi8uToCodepoint($A4) = $0454);
  Check('0xA6 = U+0456', Koi8uToCodepoint($A6) = $0456);
  Check('0xA7 = U+0457', Koi8uToCodepoint($A7) = $0457);
  Check('0xAD = U+0491', Koi8uToCodepoint($AD) = $0491);
  Check('0xB4 = U+0404', Koi8uToCodepoint($B4) = $0404);
  Check('0xB6 = U+0406', Koi8uToCodepoint($B6) = $0406);
  Check('0xB7 = U+0407', Koi8uToCodepoint($B7) = $0407);
  Check('0xBD = U+0490', Koi8uToCodepoint($BD) = $0490);
  Check('0xAE = U+255D ('#$D2#$C1#$CD#$CB#$C1')', Koi8uToCodepoint($AE) = $255D);
  Check('0xBE = U+256C ('#$D2#$C1#$CD#$CB#$C1')', Koi8uToCodepoint($BE) = $256C);
  Check('0xA5 = U+2554', Koi8uToCodepoint($A5) = $2554);
  Check('0xC1 = U+0430 ('#$C1')', Koi8uToCodepoint($C1) = $0430);
  Check('0xE1 = U+0410 ('#$E1')', Koi8uToCodepoint($E1) = $0410);

  { 4. Повний круг: ус╕ 256 байт╕в -> UTF-8 -> назад. }
  for I := 0 to 255 do
    Src[I] := Byte(I);
  Check('KOI8-U -> UTF-8 ('#$D5#$D3#$A6' 256)',
    Koi8uToUtf8(@Src[0], 256, @Utf[0], SizeOf(Utf), Written));
  Check('UTF-8 -> KOI8-U ('#$D5#$D3#$A6' 256)',
    Utf8ToKoi8u(@Utf[0], Written, @Back[0], SizeOf(Back), BackWritten));
  Check(#$CB#$D2#$D5#$C7' '#$C4#$C1#$A4' '#$D4#$A6' '#$D3#$C1#$CD#$A6' 256 '#$C2#$C1#$CA#$D4#$A6#$D7'', BackWritten = 256);
  if BackWritten = 256 then
    for I := 0 to 255 do
      Check(#$CB#$D2#$D5#$C7' '#$C2#$C1#$CA#$D4#$C1' ' + ShortString(IntToStr(I)), Back[I] = Byte(I));

  { 5. Укра╖нське слово через обидва боки. }
  Text := #$BD#$C1#$CE#$CF#$CB' '#$A7#$D6#$C1' '#$B4#$D7#$D2#$CF#$D0#$C1'';
  Written := 0;
  for I := 1 to Length(Text) do
    Src[I - 1] := Byte(Text[I]);
  Check('UTF-8 -> KOI8-U ('#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1')',
    Utf8ToKoi8u(@Src[0], Length(Text), @Back[0], SizeOf(Back), BackWritten));
  Check('KOI8-U -> UTF-8 ('#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1')',
    Koi8uToUtf8(@Back[0], BackWritten, @Utf[0], SizeOf(Utf), Written));
  Check(#$D4#$C5#$CB#$D3#$D4' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$D0#$A6#$D3#$CC#$D1' '#$CB#$D2#$D5#$C7#$C1'', Written = Length(Text));
  if Written = Length(Text) then
    for I := 0 to Written - 1 do
      Check(#$C2#$C1#$CA#$D4' '#$D4#$C5#$CB#$D3#$D4#$D5' ' + ShortString(IntToStr(I)), Utf[I] = Byte(Text[I + 1]));

  { 6. В╕дмови. }
  Src[0] := $C3; Src[1] := $28; { некоректне продовження }
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$CE#$C1' '#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$CF#$CD#$D5' UTF-8',
    not Utf8ToKoi8u(@Src[0], 2, @Back[0], SizeOf(Back), BackWritten));
  Check('Written = 0 '#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9'', BackWritten = 0);

  Src[0] := $E2; Src[1] := $82; Src[2] := $AC; { U+20AC, ╓вро - поза KOI8-U }
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$CE#$C1' '#$D3#$C9#$CD#$D7#$CF#$CC#$A6' '#$D0#$CF#$DA#$C1' KOI8-U',
    not Utf8ToKoi8u(@Src[0], 3, @Back[0], SizeOf(Back), BackWritten));

  Src[0] := $C0; Src[1] := $80; { overlong-форма NUL }
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$CE#$C1' overlong UTF-8',
    not Utf8ToKoi8u(@Src[0], 2, @Back[0], SizeOf(Back), BackWritten));

  Src[0] := Ord('A');
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1', '#$CB#$CF#$CC#$C9' '#$C2#$D5#$C6#$C5#$D2' '#$DA#$C1#$CD#$C1#$CC#$C9#$CA'',
    not Koi8uToUtf8(@Src[0], 1, @Utf[0], 0, Written));

  WriteLn('KOI8U_SELFTEST checks=', Checks, ' failures=', Failures);
  if Failures > 0 then
    Halt(1);
end.
