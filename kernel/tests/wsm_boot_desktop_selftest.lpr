{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.boot_desktop: коди повернення при малюванн╕ столу з BootInfo.
  Кадровий буфер - масив у пам'ят╕, в╕деокарти не торка╓мось. }
program wsm_boot_desktop_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, wsm.gop_surface, wsm.bootinfo, wsm.boot_desktop;

const
  InfoSize = 256;
  FbSize = 200 * 100 * 4;

var
  Failures: LongInt;
  Info: array[0..InfoSize - 1] of Byte;
  Fb: array[0..FbSize - 1] of Byte;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

procedure PutU64(At: LongInt; V: QWord);
var
  I: LongInt;
begin
  for I := 0 to 7 do
    Info[At + I] := Byte(V shr (I * 8));
end;

procedure PutByte(At: LongInt; B: Byte);
begin
  Info[At] := B;
end;

{ М╕н╕мальний BootInfo з кадровим буфером 200x100, 4 байти на п╕ксель. }
procedure BuildGood;
begin
  FillChar(Info, SizeOf(Info), 0);
  PutByte($18, 0);                      { тег присутн╕й }
  PutU64($20, QWord(PtrUInt(@Fb[0])));  { адреса буфера }
  PutU64($28, FbSize);                  { довжина }
  PutU64($30, 200);                     { ширина }
  PutU64($38, 100);                     { висота }
  PutByte($40, WSM_GOP_PIXEL_RGB);      { формат }
  PutByte($48, 4);                      { байт╕в на п╕ксель }
  PutU64($50, 200);                     { крок }
end;

var
  Ink, Paper: TWsmGopColor;
  R: LongInt;
begin
  Failures := 0;
  Ink.Red := 0; Ink.Green := 0; Ink.Blue := 0;
  Paper.Red := 255; Paper.Green := 255; Paper.Blue := 255;

  { 1. Нема╓ BootInfo - код 1. }
  Check(WsmDrawDesktopFromBootInfo(nil, Ink, Paper) = 1, 'nil BootInfo '#$2D#$3E' 1');

  { 2. BootInfo без кадрового буфера - код 1. }
  FillChar(Info, SizeOf(Info), 0);
  Check(WsmDrawDesktopFromBootInfo(@Info[0], Ink, Paper) = 1, #$C2#$C5#$DA' '#$CB#$C1#$C4#$D2#$CF#$D7#$CF#$C7#$CF' '#$C2#$D5#$C6#$C5#$D2#$C1' '#$2D#$3E' 1');

  { 3. Правильний BootInfo - ст╕л намальовано, код 0, буфер не порожн╕й. }
  BuildGood;
  FillChar(Fb, SizeOf(Fb), 0);
  R := WsmDrawDesktopFromBootInfo(@Info[0], Ink, Paper);
  Check(R = 0, #$D0#$D2#$C1#$D7#$C9#$CC#$D8#$CE#$C9#$CA' BootInfo '#$2D#$3E' 0');
  Check(Fb[0] <> 0, #$CB#$C1#$C4#$D2#$CF#$D7#$C9#$CA' '#$C2#$D5#$C6#$C5#$D2' '#$DA#$C1#$D0#$CF#$D7#$CE#$C5#$CE#$CF);

  { 4. Закороткий буфер в╕дс╕ка╓ вже читання BootInfo, тож код 1, а не 2:
    WsmBootInfoReadFramebuffer перев╕ря╓ геометр╕ю ран╕ше за поверхню. }
  BuildGood;
  PutU64($28, 16);
  Check(WsmDrawDesktopFromBootInfo(@Info[0], Ink, Paper) = 1, #$DA#$C1#$CB#$CF#$D2#$CF#$D4#$CB#$C9#$CA' '#$C2#$D5#$C6#$C5#$D2' '#$2D#$3E' 1');

  { 5. Нев╕домий формат п╕кселя теж в╕дс╕ка╓ читання BootInfo - код 1. }
  BuildGood;
  PutByte($40, 9);
  Check(WsmDrawDesktopFromBootInfo(@Info[0], Ink, Paper) = 1, #$DE#$D5#$D6#$C9#$CA' '#$C6#$CF#$D2#$CD#$C1#$D4' '#$2D#$3E' 1');

  WriteLn('wsm.boot_desktop selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7);
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF);
  Halt(Failures);
end.
