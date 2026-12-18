{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ K6: ре╓стр диск╕в для в╕кна "Диски": меж╕, помилки, нул╕ зам╕сть чужих байт╕в. }
program wsm_disk_list_selftest;

{$mode objfpc}{$J-}

uses
  wsm_block, wsm_disk_list;

var
  Checks, Fails: LongInt;
  Calls: LongInt;
  Reply: Boolean = True;

procedure Check(const Name: string; Cond: Boolean);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Fails);
    WriteLn('FAIL ', Name);
  end;
end;

function Reader(Context: PtrUInt; Lba: QWord; var Buffer: TBlockBuffer): Boolean;
begin
  Inc(Calls);
  Buffer[0] := Byte(Context);
  Buffer[1] := Byte(Lba);
  Buffer[511] := $EE;
  Result := Reply;
end;

var
  B: TBlockBuffer;
  Name: ShortString;
  N: QWord;
  I: LongInt;
begin
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$C5#$A4#$D3#$D4#$D2'', (WsmDiskCount = 0) and (not WsmDiskInfo(0, Name, N)));
  FillChar(B, SizeOf(B), $77);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$DA' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$C7#$CF': '#$CE#$C5#$CD#$C1' '#$C4#$C9#$D3#$CB#$C1', '#$CE#$D5#$CC#$A6'', (WsmDiskRead(0, 0, B) = wdrNone) and (B[0] = 0));

  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$CE#$C1#$DA#$D7#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not WsmDiskAdd('', 5, @Reader, 0));
  Check(#$CE#$D5#$CC#$D8' '#$D3#$C5#$CB#$D4#$CF#$D2#$A6#$D7' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not WsmDiskAdd('A', 0, @Reader, 0));
  Check(#$C2#$C5#$DA' '#$D0#$D2#$CF#$C3#$C5#$C4#$D5#$D2#$C9' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not WsmDiskAdd('A', 5, nil, 0));
  Check(#$CE#$A6#$DE#$CF#$C7#$CF' '#$DA' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF#$C7#$CF' '#$CE#$C5' '#$C4#$CF#$C4#$C1#$CC#$CF#$D3#$D8'', WsmDiskCount = 0);

  Check(#$C4#$CF#$C4#$C1#$CE#$CF' '#$C4#$C9#$D3#$CB'', WsmDiskAdd('SATA 00:1f.2 '#$D0#$CF#$D2#$D4' 2', 5, @Reader, 42));
  Check(#$A6#$CE#$C6#$CF#$D2#$CD#$C1#$C3#$A6#$D1'', WsmDiskInfo(0, Name, N) and (Name = 'SATA 00:1f.2 '#$D0#$CF#$D2#$D4' 2') and (N = 5));
  Check(#$D0#$CF#$DA#$C1' '#$A6#$CE#$C4#$C5#$CB#$D3#$C1#$CD#$C9' '#$A6#$CE#$C6#$CF#$D2#$CD#$C1#$C3#$A6#$A7' '#$CE#$C5#$CD#$C1'', (not WsmDiskInfo(1, Name, N)) and (N = 0) and (Name = '') and
    (not WsmDiskInfo(-1, Name, N)));

  Calls := 0;
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$D0#$D2#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$A6#$DA' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4#$CF#$CD' '#$A6' LBA',
    (WsmDiskRead(0, 3, B) = wdrOk) and (Calls = 1) and (B[0] = 42) and (B[1] = 3) and (B[511] = $EE));
  Check(#$D3#$C5#$CB#$D4#$CF#$D2' '#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$CE#$C5' '#$C4#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$C4#$CF' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1'',
    (WsmDiskRead(0, 5, B) = wdrRange) and (Calls = 1) and (B[0] = 0) and (B[511] = 0));
  Check(#$CE#$C1#$CA#$C2#$A6#$CC#$D8#$DB#$C9#$CA' LBA '#$D4#$C5#$D6' '#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9'', (WsmDiskRead(0, QWord(-1), B) = wdrRange) and (Calls = 1));
  Check(#$CE#$C5#$D7#$A6#$D2#$CE#$A6' '#$A6#$CE#$C4#$C5#$CB#$D3#$C9'', (WsmDiskRead(1, 0, B) = wdrNone) and (WsmDiskRead(-1, 0, B) = wdrNone) and
    (Calls = 1));
  Reply := False;
  Check(#$DA#$C2#$A6#$CA' '#$C4#$D2#$C1#$CA#$D7#$C5#$D2#$C1': '#$CB#$CF#$C4' '#$A6' '#$CE#$D5#$CC#$A6' '#$DA#$C1#$CD#$A6#$D3#$D4#$D8' '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$C9#$C8' '#$C2#$C1#$CA#$D4#$A6#$D7'',
    (WsmDiskRead(0, 1, B) = wdrFail) and (B[0] = 0) and (B[511] = 0) and (Calls = 2));
  Reply := True;

  for I := 2 to WSM_DISK_MAX do
    Check(#$C4#$CF#$C4#$C1#$CE#$CF' '#$C4#$C9#$D3#$CB' ' + Chr(Ord('0') + I), WsmDiskAdd('D', 1, @Reader, I));
  Check(#$D2#$C5#$A4#$D3#$D4#$D2' '#$D0#$CF#$D7#$CE#$C9#$CA'', (WsmDiskCount = WSM_DISK_MAX) and (not WsmDiskAdd('X', 1, @Reader, 0)));
  Check(#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$C4#$C9#$D3#$CB' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'', WsmDiskRead(WSM_DISK_MAX - 1, 0, B) = wdrOk);

  WsmDiskClear;
  Check(#$CF#$DE#$C9#$DD#$C5#$CE#$CE#$D1'', (WsmDiskCount = 0) and (WsmDiskRead(0, 0, B) = wdrNone));

  if Fails = 0 then
  begin
    WriteLn('checks=', Checks, ' failures=0');
    WriteLn('WSM_DISK_LIST_SELFTEST_OK');
  end
  else
  begin
    WriteLn('checks=', Checks, ' failures=', Fails);
    Halt(1);
  end;
end.
