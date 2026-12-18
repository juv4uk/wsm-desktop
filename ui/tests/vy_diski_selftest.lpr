{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ В╕кно "Диски": перегляд сектора на п╕дставних дисках. Перев╕ря╓ лог╕ку (vy_disk_view), шар ОС
  (vy_os) ╕ саму програму каркаса (vy_diski): меню, клав╕ш╕, малювання. Чита╓ лише п╕дставн╕
  хуки, а не справжн╕ диски. }
program vy_diski_selftest;

{$mode objfpc}{$H+}
{$codepage UTF8}

uses
  cwstring, SysUtils, Classes, vy_region, vy_frame, vy_cells, vy_events, vy_cmd, vy_core,
  vy_wm, vy_scene, vy_app, vy_actions, vy_os, vy_os_types, vy_disk_view,
  vy_diski, vy_out;

const
  Sectors0 = 3;
  Sectors1 = 40;

var
  Wm: TWm;
  F: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  Checks, Fails: LongInt;
  Calls: LongInt;
  LastIndex: LongInt;
  LastLba: QWord;
  FailLba: QWord = QWord(-1);   { сектор диска 1, на якому драйвер "збо╖ть" }
  HookCount: LongInt = 2;

procedure Check(const Name: string; Cond: Boolean);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Fails);
    WriteLn('FAIL ', Name);
  end;
end;

function Info(Index: LongInt; out Name: string; out Sectors: QWord): Boolean;
begin
  Name := '';
  Sectors := 0;
  Result := (Index >= 0) and (Index < HookCount);
  if not Result then
    Exit;
  if Index = 0 then
  begin
    Name := 'VirtIO 00:03.0';
    Sectors := Sectors0;
  end
  else
  begin
    Name := 'NVMe 00:04.0';
    Sectors := Sectors1;
  end;
end;

function ReadHook(Index: LongInt; Lba: QWord; var Data: TOsSector): LongInt;
var
  I: LongInt;
begin
  Inc(Calls);
  LastIndex := Index;
  LastLba := Lba;
  if (Index = 1) and (Lba = FailLba) then
    Exit(OsDiskFail);
  for I := 0 to 511 do
    Data[I] := Byte((Lba * 7 + QWord(I) + QWord(Index) * 100) and $FF);
  { П╕дпис, щоб було що читати: ASCII у перших байтах. }
  if Lba = 0 then
  begin
    Data[0] := Ord('W'); Data[1] := Ord('S'); Data[2] := Ord('M'); Data[3] := Ord('B');
  end;
  Result := OsDiskOk;
end;

procedure Send(const E: TEvent);
begin
  CoreHandle(Wm, Reg, E, Dmg);
end;

function MenuCmd(const Text: string): LongInt;
var
  M, I, A: LongInt;
begin
  Result := -100;
  A := ActiveApp(Wm);
  for M := 0 to 9 do
    for I := 0 to Wm.Apps[A].MenuCount[M] - 1 do
      if Wm.Apps[A].MenuItems[M, I].Text = Text then
        Exit(Wm.Apps[A].MenuItems[M, I].Cmd);
end;

{ Чи зб╕гаються два файли побайтово. }
function SameFile(const A, B: string): Boolean;
var
  FA, FB: TFileStream;
  BufA, BufB: array[0..4095] of Byte;
  NA, NB: LongInt;
begin
  Result := False;
  if (not FileExists(A)) or (not FileExists(B)) then
    Exit;
  FA := TFileStream.Create(A, fmOpenRead or fmShareDenyNone);
  FB := TFileStream.Create(B, fmOpenRead or fmShareDenyNone);
  try
    if FA.Size <> FB.Size then
      Exit;
    repeat
      NA := FA.Read(BufA, SizeOf(BufA));
      NB := FB.Read(BufB, SizeOf(BufB));
      if (NA <> NB) or ((NA > 0) and (not CompareMem(@BufA, @BufB, NA))) then
        Exit;
    until NA = 0;
    Result := True;
  finally
    FA.Free;
    FB.Free;
  end;
end;

procedure Dump;
var
  R: LongInt;
begin
  for R := 0 to DiskViewRows - 1 do
    WriteLn('  ', R:2, ' ', DiskViewLine(R));
end;

var
  Data: TOsSector;
  P, I: LongInt;
  Action: TActionSpec;
  Name: string;
  N: QWord;
  Line: string;
begin
  { --- без хук╕в: н╕чого не вигаду╓ться --- }
  Check(#$C2#$C5#$DA' '#$C8#$D5#$CB#$A6#$D7' '#$C4#$C9#$D3#$CB#$A6#$D7' '#$CE#$C5#$CD#$C1'', (OsDiskCount = 0) and (not OsDiskInfo(0, Name, N)));
  FillChar(Data, SizeOf(Data), $AA);
  Check(#$C2#$C5#$DA' '#$C8#$D5#$CB#$A6#$D7' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$CC#$D1#$A4' '#$CB#$CF#$C4#$CF#$CD' "'#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF'"', OsDiskRead(0, 0, Data) = OsDiskOff);
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$CE#$C5' '#$CC#$C9#$DB#$C1#$A4' '#$DE#$D5#$D6#$C9#$C8' '#$C2#$C1#$CA#$D4#$A6#$D7'', Data[0] = 0);
  DiskViewReset;
  Check(#$C2#$C5#$DA' '#$C4#$C9#$D3#$CB#$A6#$D7' '#$D7#$A6#$CB#$CE#$CF' '#$D0#$CF#$D1#$D3#$CE#$C0#$A4' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5'',
    (DiskViewLine(0) = #$E4#$C9#$D3#$CB#$A6#$D7' '#$C4#$CC#$D1' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$CE#$C5#$CD#$C1'') and (not DiskViewHasDisk));
  Check(#$C2#$C5#$DA' '#$C4#$C9#$D3#$CB#$A6#$D7' '#$CE#$C5#$CD#$C1#$A4' '#$D2#$D1#$C4#$CB#$A6#$D7' '#$C2#$C1#$CA#$D4#$A6#$D7'', DiskViewLine(DiskViewFirstByteRow) = '');
  DiskViewNextDisk;
  DiskViewMoveSector(5);
  DiskViewLast;
  Check(#$C2#$C5#$DA' '#$C4#$C9#$D3#$CB#$A6#$D7' '#$C4#$A6#$A7' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$CC#$C1#$CD#$C1#$C0#$D4#$D8'', DiskViewSectorNumber = 0);

  { --- шар ОС з хуками --- }
  OsSetDiskHooks(@Info, @ReadHook);
  Check(#$A4' '#$C4#$D7#$C1' '#$C4#$C9#$D3#$CB#$C9'', OsDiskCount = 2);
  Check(#$CD#$C5#$D6#$C1' '#$CB#$A6#$CC#$D8#$CB#$CF#$D3#$D4#$A6': 9-'#$CA' '#$C4#$C9#$D3#$CB' '#$CE#$C5' '#$D0#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'', not OsDiskInfo(OsDiskMax, Name, N));
  Calls := 0;
  Check(#$D3#$C5#$CB#$D4#$CF#$D2' '#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$CE#$C5' '#$C4#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$C4#$CF' '#$C8#$D5#$CB#$C1'',
    (OsDiskRead(0, Sectors0, Data) = OsDiskRange) and (Calls = 0));
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$A6' '#$DA#$C1#$CA#$D7#$C9#$CA' '#$C4#$C9#$D3#$CB'', (OsDiskRead(-1, 0, Data) = OsDiskNone) and
    (OsDiskRead(2, 0, Data) = OsDiskNone) and (Calls = 0));
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$D0#$D2#$CF#$C8#$CF#$C4#$C9#$D4#$D8'', (OsDiskRead(1, 2, Data) = OsDiskOk) and (Calls = 1) and
    (LastIndex = 1) and (LastLba = 2) and (Data[0] = Byte((2 * 7 + 100) and $FF)));
  FailLba := 5;
  Check(#$DA#$C2#$A6#$CA' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1': '#$CB#$CF#$C4' '#$A6' '#$CE#$D5#$CC#$D8#$CF#$D7#$A6' '#$C2#$C1#$CA#$D4#$C9'',
    (OsDiskRead(1, 5, Data) = OsDiskFail) and (Data[0] = 0) and (Data[511] = 0));
  FailLba := QWord(-1);

  { --- перегляд --- }
  DiskViewReset;
  Check(#$D0#$C5#$D2#$DB#$C9#$CA' '#$C4#$C9#$D3#$CB', '#$D3#$C5#$CB#$D4#$CF#$D2' 0', (DiskViewDiskIndex = 0) and (DiskViewSectorNumber = 0) and
    (DiskViewHalfIndex = 0) and DiskViewIsFirst);
  Check(#$DB#$C1#$D0#$CB#$C1'', DiskViewLine(0) = #$E4#$C9#$D3#$CB' 1 '#$DA' 2: VirtIO 00:03.0');
  Check(#$D3#$C5#$CB#$D4#$CF#$D2' '#$A6' '#$CD#$C5#$D6#$A6' '#$C2#$C1#$CA#$D4#$A6#$D7'', DiskViewLine(1) = #$F3#$C5#$CB#$D4#$CF#$D2' 0 '#$DA' 3, '#$C2#$C1#$CA#$D4#$C9' 0000-00FF');
  Line := DiskViewLine(DiskViewFirstByteRow);
  Check(#$D0#$C5#$D2#$DB#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$C2#$C1#$CA#$D4#$A6#$D7': '#$DA#$D3#$D5#$D7', hex '#$A6' ASCII',
    (Copy(Line, 1, 18) = '0000: 57 53 4D 42 ') and (Copy(Line, 55, 6) = '|WSMB.'));
  Check(#$C4#$CF#$D7#$D6#$C9#$CE#$C1' '#$D2#$D1#$C4#$CB#$C1' '#$C2#$C1#$CA#$D4#$A6#$D7' '#$D5' '#$CD#$C5#$D6#$C1#$C8' '#$D7#$A6#$CB#$CE#$C1'', Length(Line) = 72);
  Check(#$D5#$D3#$A6' '#$D2#$D1#$C4#$CB#$C9' '#$CE#$C5' '#$DB#$C9#$D2#$DB#$A6' '#$DA#$C1' '#$D7#$A6#$CB#$CE#$CF'', True);
  for I := 0 to DiskViewRows - 1 do
    if Length(DiskViewLine(I)) > DiskViewCols * 2 then   { UTF-8: до двох байт╕в на л╕теру }
      Check(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I) + ' '#$D7#$CC#$C1#$DA#$C9#$D4#$D8'', False);
  Check(#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$C2#$C1#$CA#$D4#$A6#$D7' '#$D0#$CF#$DE#$C9#$CE#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA#$A6' '#$DA#$D3#$D5#$D7#$D5' 00F0',
    Copy(DiskViewLine(DiskViewFirstByteRow + 15), 1, 5) = '00F0:');
  DiskViewToggleHalf;
  Check(#$C4#$D2#$D5#$C7#$C1' '#$D0#$CF#$CC#$CF#$D7#$C9#$CE#$C1': '#$DA#$D3#$D5#$D7#$C9' 0100-01FF',
    (DiskViewLine(1) = #$F3#$C5#$CB#$D4#$CF#$D2' 0 '#$DA' 3, '#$C2#$C1#$CA#$D4#$C9' 0100-01FF') and
    (Copy(DiskViewLine(DiskViewFirstByteRow), 1, 5) = '0100:'));
  Calls := 0;
  DiskViewToggleHalf;
  Check(#$D0#$C5#$D2#$C5#$CD#$C9#$CB#$C1#$CE#$CE#$D1' '#$D0#$CF#$CC#$CF#$D7#$C9#$CE#$C9' '#$CE#$C5' '#$DE#$C9#$D4#$C1#$A4' '#$C4#$C9#$D3#$CB'', Calls = 0);

  { --- рух --- }
  DiskViewMoveSector(1);
  Check(#$D3#$C5#$CB#$D4#$CF#$D2' +1', DiskViewSectorNumber = 1);
  DiskViewMoveSector(100);
  Check(#$D0#$CF#$CE#$C1#$C4' '#$CB#$A6#$CE#$C5#$C3#$D8': '#$D3#$D4#$CF#$A7#$D4#$D8' '#$CE#$C1' '#$CF#$D3#$D4#$C1#$CE#$CE#$D8#$CF#$CD#$D5'', DiskViewSectorNumber = Sectors0 - 1);
  DiskViewMoveSector(-100);
  Check(#$D0#$C5#$D2#$C5#$C4' '#$D0#$CF#$DE#$C1#$D4#$CF#$CB': '#$D3#$D4#$CF#$A7#$D4#$D8' '#$CE#$C1' '#$CE#$D5#$CC#$A6'', DiskViewSectorNumber = 0);
  DiskViewLast;
  Check(#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2'', DiskViewSectorNumber = Sectors0 - 1);
  DiskViewFirst;
  Check(#$D3#$C5#$CB#$D4#$CF#$D2' 0', DiskViewSectorNumber = 0);
  DiskViewStepDown;
  Check(#$D7#$CE#$C9#$DA': '#$C4#$D2#$D5#$C7#$C1' '#$D0#$CF#$CC#$CF#$D7#$C9#$CE#$C1' '#$D4#$CF#$C7#$CF' '#$D6' '#$D3#$C5#$CB#$D4#$CF#$D2#$C1'',
    (DiskViewSectorNumber = 0) and (DiskViewHalfIndex = 1));
  DiskViewStepDown;
  Check(#$D7#$CE#$C9#$DA' '#$DD#$C5' '#$D2#$C1#$DA': '#$CE#$C1#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2', '#$D0#$C5#$D2#$DB#$C1' '#$D0#$CF#$CC#$CF#$D7#$C9#$CE#$C1'',
    (DiskViewSectorNumber = 1) and (DiskViewHalfIndex = 0));
  DiskViewStepUp;
  Check(#$D7#$C7#$CF#$D2#$D5': '#$D0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$A6#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2', '#$C4#$D2#$D5#$C7#$C1' '#$D0#$CF#$CC#$CF#$D7#$C9#$CE#$C1'',
    (DiskViewSectorNumber = 0) and (DiskViewHalfIndex = 1));
  DiskViewLast;
  DiskViewStepDown;
  DiskViewStepDown;
  Check(#$D7#$CE#$C9#$DA' '#$CE#$C1' '#$CF#$D3#$D4#$C1#$CE#$CE#$D8#$CF#$CD#$D5' '#$D3#$C5#$CB#$D4#$CF#$D2#$A6' '#$C4#$C1#$CC#$A6' '#$CE#$C5' '#$CA#$C4#$C5'',
    (DiskViewSectorNumber = Sectors0 - 1) and (DiskViewHalfIndex = 1) and DiskViewIsLast);
  DiskViewFirst;
  DiskViewStepUp;
  Check(#$D7#$C7#$CF#$D2#$D5' '#$CE#$C1' '#$CE#$D5#$CC#$A6' '#$C4#$C1#$CC#$A6' '#$CE#$C5' '#$CA#$C4#$C5'', DiskViewIsFirst);

  { --- вв╕д номера --- }
  DiskViewDigit(2);
  Check(#$D2#$D1#$C4#$CF#$CB' '#$D7#$D7#$CF#$C4#$D5'', DiskViewLine(2) = #$F0#$C5#$D2#$C5#$CA#$D4#$C9' '#$C4#$CF' '#$D3#$C5#$CB#$D4#$CF#$D2#$C1': 2_');
  DiskViewEnter;
  Check('Enter '#$D0#$C5#$D2#$C5#$C8#$CF#$C4#$C9#$D4#$D8'', DiskViewSectorNumber = 2);
  DiskViewDigit(9); DiskViewDigit(9);
  DiskViewEnter;
  Check(#$D3#$C5#$CB#$D4#$CF#$D2' '#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9': '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1', '#$A4' '#$D0#$CF#$CD#$C9#$CC#$CB#$C1'',
    (DiskViewSectorNumber = 2) and (DiskViewStatus = OsDiskRange) and
    (DiskViewLine(3) = #$F3#$C5#$CB#$D4#$CF#$D2' '#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$C4#$C9#$D3#$CB#$C1''));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9' '#$D0#$CF#$D4#$CF#$DE#$CE#$A6' '#$C2#$C1#$CA#$D4#$C9' '#$CC#$C9#$DB#$C1#$C0#$D4#$D8#$D3#$D1' '#$CE#$C1' '#$C5#$CB#$D2#$C1#$CE#$A6'',
    Copy(DiskViewLine(DiskViewFirstByteRow), 1, 6) = '0000: ');
  DiskViewToggleHalf;
  Check(#$D0#$D2#$C9#$CD#$A6#$D4#$CB#$C1' '#$DA#$CE#$C9#$CB#$C1#$A4', '#$CB#$CF#$CC#$C9' '#$CC#$C0#$C4#$C9#$CE#$C1' '#$D2#$D5#$C8#$C1#$A4#$D4#$D8#$D3#$D1' '#$C4#$C1#$CC#$A6'', DiskViewLine(3) = '');
  DiskViewToggleHalf;
  DiskViewDigit(1);
  DiskViewBackspace;
  DiskViewBackspace;
  Check('Backspace '#$CE#$C1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$CD#$D5' '#$CE#$C5' '#$CC#$C1#$CD#$C1#$A4'', DiskViewLine(2) = #$E3#$C9#$C6#$D2#$C9' '#$CA' Enter: '#$D0#$C5#$D2#$C5#$CA#$D4#$C9' '#$C4#$CF' '#$D3#$C5#$CB#$D4#$CF#$D2#$C1'');
  DiskViewDigit(1);
  DiskViewClearInput;
  Check('Esc '#$DE#$C9#$D3#$D4#$C9#$D4#$D8' '#$D7#$D7#$A6#$C4'', DiskViewLine(2) = #$E3#$C9#$C6#$D2#$C9' '#$CA' Enter: '#$D0#$C5#$D2#$C5#$CA#$D4#$C9' '#$C4#$CF' '#$D3#$C5#$CB#$D4#$CF#$D2#$C1'');
  for I := 1 to 30 do
    DiskViewDigit(7);
  Line := DiskViewLine(2);
  Check(#$C4#$CF#$D7#$D6#$C9#$CE#$C1' '#$D7#$D7#$CF#$C4#$D5' '#$CF#$C2#$CD#$C5#$D6#$C5#$CE#$C1' 18 '#$C3#$C9#$C6#$D2#$C1#$CD#$C9'', Copy(Line, Length(Line) - 19, 20) = ' 777777777777777777_');
  DiskViewEnter;
  Check(#$D7#$C5#$CC#$C9#$DE#$C5#$DA#$CE#$C9#$CA' '#$CE#$CF#$CD#$C5#$D2' '#$C3#$C5' '#$D0#$CF#$CD#$C9#$CC#$CB#$C1', '#$C1' '#$CE#$C5' '#$CF#$C2#$C7#$CF#$D2#$D4#$C1#$CE#$CE#$D1'', DiskViewStatus = OsDiskRange);
  DiskViewDigit(0); DiskViewDigit(0); DiskViewDigit(1);
  DiskViewEnter;
  Check(#$D7#$C5#$C4#$D5#$DE#$A6' '#$CE#$D5#$CC#$A6'', DiskViewSectorNumber = 1);

  { --- диски --- }
  DiskViewNextDisk;
  Check(#$CE#$C1#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$C4#$C9#$D3#$CB', '#$D3#$C5#$CB#$D4#$CF#$D2' 0', (DiskViewDiskIndex = 1) and (DiskViewSectorNumber = 0) and
    (DiskViewLine(0) = #$E4#$C9#$D3#$CB' 2 '#$DA' 2: NVMe 00:04.0'));
  DiskViewNextDisk;
  Check(#$D0#$A6#$D3#$CC#$D1' '#$CF#$D3#$D4#$C1#$CE#$CE#$D8#$CF#$C7#$CF' '#$C4#$C9#$D3#$CB#$C1' '#$D0#$C5#$D2#$DB#$C9#$CA'', DiskViewDiskIndex = 0);
  DiskViewNextDisk;
  DiskViewMoveSector(1000);
  Check(#$CE#$C1' '#$C4#$C9#$D3#$CB#$D5' 2 '#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2' 39', DiskViewSectorNumber = Sectors1 - 1);

  { --- зб╕й читання: байт╕в нема, ╓ причина --- }
  FailLba := 5;
  DiskViewFirst;
  DiskViewMoveSector(5);
  Check(#$DA#$C2#$A6#$CA': '#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$D7' '#$D2#$D1#$C4#$CB#$D5' 3', DiskViewLine(3) = #$E4#$C9#$D3#$CB' '#$CE#$C5' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$D7#$D3#$D1'; '#$C2#$C1#$CA#$D4#$A6#$D7' '#$CE#$C5#$CD#$C1'');
  Check(#$DA#$C2#$A6#$CA': '#$D2#$D1#$C4#$CB#$A6#$D7' '#$C2#$C1#$CA#$D4#$A6#$D7' '#$CE#$C5#$CD#$C1'', DiskViewLine(DiskViewFirstByteRow) = '');
  FailLba := QWord(-1);
  DiskViewReload;
  Check('"'#$F0#$D2#$CF#$DE#$C9#$D4#$C1#$D4#$C9' '#$DA#$CE#$CF#$D7#$D5'" '#$DA#$CE#$A6#$CD#$C1#$A4' '#$D0#$CF#$CD#$C9#$CC#$CB#$D5'', (DiskViewStatus = OsDiskOk) and
    (DiskViewLine(DiskViewFirstByteRow) <> ''));

  { --- наб╕р диск╕в зм╕нився: стан не лиша╓ться застар╕лим --- }
  OsSetDiskHooks(nil, nil);
  DiskViewRefresh;
  Check(#$C2#$C5#$DA' '#$C8#$D5#$CB#$A6#$D7' '#$D0#$A6#$D3#$CC#$D1' '#$C8#$D5#$CB#$A6#$D7': '#$C4#$C9#$D3#$CB#$A6#$D7' '#$CE#$C5#$CD#$C1'', not DiskViewHasDisk);
  HookCount := 1;
  OsSetDiskHooks(@Info, @ReadHook);
  DiskViewRefresh;
  Check(#$C4#$C9#$D3#$CB#$C9' '#$DA''''#$D1#$D7#$C9#$CC#$C9#$D3#$D8': '#$D3#$D4#$C1#$CE' '#$A6#$DA' '#$CE#$D5#$CC#$D1'',
    DiskViewHasDisk and (DiskViewDiskIndex = 0) and (DiskViewSectorNumber = 0));
  HookCount := 2;

  { --- програма каркаса --- }
  RegInit(Reg);
  RegisterStandard(Reg);
  BuildStartDesktop(Wm, F);
  P := DiskiRegister;
  Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$CF' '#$CF#$C4#$C9#$CE' '#$D2#$C1#$DA'', (P >= AppFirstUser) and (DiskiRegister = P));
  Check(#$D0#$D5#$CE#$CB#$D4' '#$DA#$C1#$D0#$D5#$D3#$CB#$D5' '#$D7' '#$CD#$C5#$CE#$C0' '#$D3#$D4#$CF#$CC#$D5'', MenuCmd(#$E4#$C9#$D3#$CB#$C9'...') = CmdLaunch + (P - AppFirstUser));
  AppOpen(Wm, P, Dmg);
  Check(#$A4' '#$D7#$A6#$CB#$CE#$CF' '#$CA' '#$D7#$CC#$C1#$D3#$CE#$C5' '#$CD#$C5#$CE#$C0'', (WmFindApp(Wm, P) >= 0) and (ActiveApp(Wm) = P) and
    (MenuCmd(#$EE#$C1#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$C4#$C9#$D3#$CB'') <> -100) and (MenuCmd(#$F3#$C5#$CB#$D4#$CF#$D2' 0') <> -100) and
    (MenuCmd(#$F0#$D2#$CF#$DE#$C9#$D4#$C1#$D4#$C9' '#$D3#$C5#$CB#$D4#$CF#$D2' '#$DA#$CE#$CF#$D7#$D5'') <> -100));
  I := AppActionFind(P, 'disk.reload');
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$D3#$C5#$CB#$D4#$CF#$D2#$C1' '#$CE#$C1#$CC#$C5#$D6#$C9#$D4#$D8' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$D5' block.disks',
    (I >= 0) and AppActionAt(P, I, Action) and
    (Action.Source.Kind = askDevice) and
    (Action.Source.Identifier = 'block.disks'));
  Check('"'#$F3#$C5#$CB#$D4#$CF#$D2' 0" '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF' '#$CE#$C1' '#$CE#$D5#$CC#$D8#$CF#$D7#$CF#$CD#$D5' '#$D3#$C5#$CB#$D4#$CF#$D2#$A6'', MenuCmd(#$F3#$C5#$CB#$D4#$CF#$D2' 0') = MiDisabled);
  Check('"'#$F0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$A6#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2'" '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF' '#$CE#$C1' '#$CE#$D5#$CC#$A6'', MenuCmd(#$F0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$A6#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2'') = MiDisabled);
  Send(MakeKey(kRight, 0));
  Send(MakeKey(kRight, 0));
  Check(#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$D7#$D0#$D2#$C1#$D7#$CF' '#$DE#$C9#$D4#$C1#$A4' '#$CE#$C1#$D3#$D4#$D5#$D0#$CE#$A6' '#$D3#$C5#$CB#$D4#$CF#$D2#$C9'', DiskViewSectorNumber = 2);
  Check(#$CD#$C5#$CE#$C0' '#$CF#$CE#$CF#$D7#$CC#$C5#$CE#$CF': "'#$EE#$C1#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2'" '#$DD#$C5' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$CE#$C1' '#$D0#$CF#$CC#$CF#$D7#$C9#$CE#$A6'', MenuCmd(#$EE#$C1#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2'') <> MiDisabled);
  Send(MakeKey(kEnd, 0));
  Check('End: '#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2'', DiskViewSectorNumber = Sectors0 - 1);
  Send(MakeKey(kHome, 0));
  Send(MakeKey(kTab, 0));
  Check('Tab: '#$C4#$D2#$D5#$C7#$C9#$CA' '#$C4#$C9#$D3#$CB'', DiskViewDiskIndex = 1);
  Send(MakeKey(Ord('1'), 0));
  Send(MakeKey(Ord('7'), 0));
  Send(MakeKey(kEnter, 0));
  Check(#$C3#$C9#$C6#$D2#$C9' '#$CA' Enter: '#$D3#$C5#$CB#$D4#$CF#$D2' 17', DiskViewSectorNumber = 17);
  Send(MakeKey(kEsc, 0));
  Send(MakeKey(Ord('x'), 0));
  Check(#$DE#$D5#$D6#$A6' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$C0#$D4#$D8' '#$D3#$D4#$C1#$CE'', DiskViewSectorNumber = 17);
  Send(MakeKey(Ord('5'), modCtrl));
  Check(#$C3#$C9#$C6#$D2#$C1' '#$DA' Ctrl '#$CE#$C5' '#$D7#$D7#$CF#$C4#$C9#$D4#$D8#$D3#$D1'', DiskViewLine(2) = #$E3#$C9#$C6#$D2#$C9' '#$CA' Enter: '#$D0#$C5#$D2#$C5#$CA#$D4#$C9' '#$C4#$CF' '#$D3#$C5#$CB#$D4#$CF#$D2#$C1'');
  WmPostAppCmd(Wm, P, CmdAppBase + 0);
  Send(MakeKey(kLayout, 0));
  Send(MakeMouse(evMouseMove, 5, 200));
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$CD#$C5#$CE#$C0' "'#$EE#$C1#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$C4#$C9#$D3#$CB'" '#$D7#$C9#$CB#$CF#$CE#$D5#$A4#$D4#$D8#$D3#$D1'', DiskViewDiskIndex = 0);
  Calls := 0;
  WmPostAppCmd(Wm, P, CmdAppBase + I);
  Send(MakeKey(kLayout, 0));
  Send(MakeMouse(evMouseMove, 5, 200));
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$CA#$C4#$C5' '#$C4#$CF' '#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1'',
    (Calls = 1) and (LastIndex = DiskViewDiskIndex) and
    (LastLba = DiskViewSectorNumber));
  { --frame ФАЙЛ запису╓ кадр в╕кна; --check ФАЙЛ зв╕ря╓ кадр ╕з записаним (еталон ui/expected/diski-window.pbm). }
  if (ParamCount >= 2) and (ParamStr(1) = '--frame') then
  begin
    WmPaintAll(Wm, F);
    Check(#$DA#$CE#$A6#$CD#$CF#$CB' '#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$CF'', WritePbm(F, ParamStr(2)) = '');
  end;
  if (ParamCount >= 2) and (ParamStr(1) = '--check') then
  begin
    WmPaintAll(Wm, F);
    Check(#$CB#$C1#$C4#$D2' '#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$CF' '#$C4#$CC#$D1' '#$DA#$D7#$A6#$D2#$CB#$C9'', WritePbm(F, ParamStr(2) + '.now') = '');
    Check(#$CB#$C1#$C4#$D2' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$C5#$D4#$C1#$CC#$CF#$CE#$CF#$CD'', SameFile(ParamStr(2), ParamStr(2) + '.now'));
    DeleteFile(ParamStr(2) + '.now');
  end;

  N := DiskViewSectorNumber;
  WmCloseTop(Wm, Dmg);
  Send(MakeKey(kRight, 0));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$CE#$C5' '#$C4#$CF#$C8#$CF#$C4#$D1#$D4#$D8'', DiskViewSectorNumber = N);

  if Fails = 0 then
  begin
    WriteLn('checks=', Checks, ' failures=0');
    WriteLn('VY_DISKI_SELFTEST_OK');
  end
  else
  begin
    WriteLn('checks=', Checks, ' failures=', Fails);
    Halt(1);
  end;
end.
