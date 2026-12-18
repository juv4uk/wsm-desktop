{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест тексту про диск для в╕кна "Система" (K6). Без зал╕за. }
program wsm_block_info_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, wsm_block_info;

var
  Checks, Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

function LineOf(const Info: TWsmKernelBlockInfo): string;
begin
  if not WsmBlockInfoLine(Info, Result) then
    Result := '<'#$CE#$C5#$CD#$C1#$A4'>';
end;

var
  I: TWsmKernelBlockInfo;
  A: TWsmAhciInfo;
  N: TWsmNvmeInfo;
  L: string;
  S: TWsmBlockProbeState;
begin
  FillChar(I, SizeOf(I), 0);
  I.Bus := 0; I.Dev := 3; I.Func := 0;

  WsmBlockInfoReset;
  Check(#$C4#$CF' '#$D0#$D2#$CF#$C2#$C9' '#$D7#$A6#$CB#$CE#$CF' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4'', not WsmBlockInfoStorageLine(L) and (L = ''));

  I.State := bpsAbsent;
  Check(#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$C0' '#$CE#$C5#$CD#$C1#$A4'', LineOf(I) = #$E4#$C9#$D3#$CB': VirtIO '#$CE#$C5#$CD#$C1#$A4'');
  I.State := bpsSkipped;
  Check(#$D0#$D2#$CF#$D0#$D5#$DD#$C5#$CE#$CF'', LineOf(I) = #$E4#$C9#$D3#$CB': '#$D0#$D2#$CF#$D0#$D5#$DD#$C5#$CE#$CF'');
  I.State := bpsFailed;
  Check(#$DA#$C2#$A6#$CA' '#$CE#$C1#$DA#$C9#$D7#$C1#$A4' '#$C1#$C4#$D2#$C5#$D3#$D5'', LineOf(I) = #$E4#$C9#$D3#$CB' 00:03.0: '#$DA#$C2#$A6#$CA'');

  I.State := bpsReady;
  Check(#$C7#$CF#$D4#$CF#$D7#$C9#$CA', '#$C1#$CC#$C5' '#$CE#$C5' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1': '#$CE#$C5' '#$CF#$C2#$A6#$C3#$D1#$A4' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'', LineOf(I) = #$E4#$C9#$D3#$CB' 00:03.0: '#$CE#$C5' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'');
  I.ReadOk := True;
  Check(#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$CB#$C1#$C4#$D2#$D5' WSMB', LineOf(I) = #$E4#$C9#$D3#$CB' 00:03.0: '#$C2#$C5#$DA' '#$CB#$C1#$C4#$D2#$D5' WSMB');
  I.FrameOk := True;
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$DA' '#$CB#$C1#$C4#$D2#$CF#$CD'', LineOf(I) = #$E4#$C9#$D3#$CB' 00:03.0: '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'');
  Check(#$D3#$CC#$CF#$D7#$CF' "'#$DA#$C1#$D0#$C9#$D3'" '#$CE#$C5' '#$DA'`'#$D1#$D7#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$C4#$CF#$CB#$C1#$DA#$C1#$CE#$CF#$C7#$CF' '#$DA#$C1#$D0#$C9#$D3#$D5'', Pos(#$DA#$C1#$D0#$C9#$D3'', LineOf(I)) = 0);
  I.WriteTested := True;
  Check(#$DA#$C1#$D0#$C9#$D3' '#$C4#$CF#$D7#$C5#$C4#$C5#$CE#$C9#$CA'', LineOf(I) = #$E4#$C9#$D3#$CB' 00:03.0: '#$DE#$C9#$D4#$C1#$CE#$CE#$D1', '#$DA#$C1#$D0#$C9#$D3'');

  { Адреса: ш╕стнадцяткова, з нулями, функц╕я одна цифра. }
  I.Bus := $1F; I.Dev := $0A; I.Func := 5;
  Check(#$C1#$C4#$D2#$C5#$D3#$C1' '#$D0#$C9#$DB#$C5#$D4#$D8#$D3#$D1' '#$DB#$A6#$D3#$D4#$CE#$C1#$C4#$C3#$D1#$D4#$CB#$CF#$D7#$CF'', LineOf(I) = #$E4#$C9#$D3#$CB' 1f:0a.5: '#$DE#$C9#$D4#$C1#$CE#$CE#$D1', '#$DA#$C1#$D0#$C9#$D3'');
  I.Func := 15;
  Check(#$C6#$D5#$CE#$CB#$C3#$A6#$D1' PCI '#$CE#$C5' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$C1' 0..7', Pos('.7:', LineOf(I)) > 0);

  { Жоден стан не да╓ рядка, довшого за межу в╕кна. }
  I.Bus := $FF; I.Dev := $1F; I.Func := 7;
  for S := Low(S) to High(S) do
  begin
    I.State := S;
    if WsmBlockInfoLine(I, L) then
      Check(#$C4#$CF#$D7#$D6#$C9#$CE#$C1' '#$D2#$D1#$C4#$CB#$C1' '#$C4#$CC#$D1' '#$D3#$D4#$C1#$CE#$D5' ' + IntToStr(Ord(S)), Length(L) <= WsmBlockLineMax);
  end;

  { Зн╕мок, який чита╓ хук. }
  WsmBlockInfo := I;
  WsmBlockInfo.State := bpsReady;
  Check(#$C8#$D5#$CB' '#$D7#$A6#$C4#$C4#$C1#$A4' '#$D2#$D1#$C4#$CF#$CB' '#$DA#$A6' '#$DA#$CE#$A6#$CD#$CB#$C1'', WsmBlockInfoStorageLine(L) and (Pos(#$E4#$C9#$D3#$CB' ff:1f.7', L) = 1));
  WsmBlockInfoReset;
  Check(#$D3#$CB#$C9#$C4#$C1#$CE#$CE#$D1' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' "'#$CE#$C5' '#$D0#$D2#$CF#$C2#$D5#$D7#$C1#$CC#$C9'"', not WsmBlockInfoStorageLine(L));

  { SATA (K6): рядок не об╕ця╓ б╕льше, н╕ж дов╕в режим. }
  WsmAhciInfoReset;
  Check('SATA: '#$D0#$D2#$CF#$C2#$C9' '#$CE#$C5' '#$C2#$D5#$CC#$CF', '#$D2#$D1#$C4#$CB#$C1' '#$CE#$C5#$CD#$C1'', not WsmAhciInfoLine(WsmAhciInfo, L));
  FillChar(A, SizeOf(A), 0);
  A.Bus := 0; A.Dev := $1F; A.Func := 2;
  A.State := bpsAbsent;
  Check('SATA: '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2#$C1' '#$CE#$C5#$CD#$C1#$A4'', WsmAhciInfoLine(A, L) and (L = 'SATA: '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2#$C1' '#$CE#$C5#$CD#$C1#$A4''));
  A.State := bpsSkipped;
  Check('SATA: '#$D0#$D2#$CF#$D0#$D5#$DD#$C5#$CE#$CF'', WsmAhciInfoLine(A, L) and (L = 'SATA: '#$D0#$D2#$CF#$D0#$D5#$DD#$C5#$CE#$CF''));
  A.State := bpsFailed;
  Check('SATA: '#$DA#$C2#$A6#$CA' '#$CE#$C1#$DA#$C9#$D7#$C1#$A4' '#$C1#$C4#$D2#$C5#$D3#$D5'', WsmAhciInfoLine(A, L) and (L = 'SATA 00:1f.2: '#$DA#$C2#$A6#$CA''));
  A.State := bpsReady;
  A.Inventory := True;
  A.SataDisks := 0;
  Check('SATA: '#$CF#$C7#$CC#$D1#$C4' '#$C2#$C5#$DA' '#$C4#$C9#$D3#$CB#$A6#$D7'', WsmAhciInfoLine(A, L) and (L = 'SATA 00:1f.2: '#$C4#$C9#$D3#$CB#$A6#$D7' '#$CE#$C5#$CD#$C1' ('#$CF#$C7#$CC#$D1#$C4')'));
  A.SataDisks := 3;
  Check('SATA: '#$CF#$C7#$CC#$D1#$C4' '#$CE#$C5' '#$CF#$C2#$A6#$C3#$D1#$A4' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'', WsmAhciInfoLine(A, L) and (L = 'SATA 00:1f.2: '#$C4#$C9#$D3#$CB#$A6#$D7' 3 ('#$CF#$C7#$CC#$D1#$C4')') and
    (Pos(#$DE#$C9#$D4#$C1#$CE#$CE#$D1'', L) = 0));
  A.SataDisks := 12;
  Check('SATA: '#$C4#$D7#$CF#$DA#$CE#$C1#$DE#$CE#$C5' '#$DE#$C9#$D3#$CC#$CF' '#$C4#$C9#$D3#$CB#$A6#$D7'', WsmAhciInfoLine(A, L) and (L = 'SATA 00:1f.2: '#$C4#$C9#$D3#$CB#$A6#$D7' 12 ('#$CF#$C7#$CC#$D1#$C4')'));
  A.Inventory := False;
  A.SataDisks := 2;
  A.ReadOk := 0;
  Check('SATA: '#$C1#$CB#$D4#$C9#$D7#$CE#$C9#$CA' '#$D2#$C5#$D6#$C9#$CD' '#$C2#$C5#$DA' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$CF#$C7#$CF' '#$C4#$C9#$D3#$CB#$C1' '#$CE#$C5' '#$CF#$C2#$A6#$C3#$D1#$A4' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'',
    WsmAhciInfoLine(A, L) and (L = 'SATA 00:1f.2: '#$CE#$C5' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1''));
  A.ReadOk := 2;
  Check('SATA: '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$CF' '#$C4#$D7#$C1' '#$C4#$C9#$D3#$CB#$C9'', WsmAhciInfoLine(A, L) and (L = 'SATA 00:1f.2: '#$C4#$C9#$D3#$CB' 2, '#$DE#$C9#$D4#$C1#$CE#$CE#$D1''));
  A.Bus := $FF; A.Dev := $1F; A.Func := 7;
  Check('SATA: '#$CE#$C1#$CA#$C4#$CF#$D7#$DB#$C1' '#$C1#$C4#$D2#$C5#$D3#$C1' '#$D7#$CD#$A6#$DD#$D5#$A4#$D4#$D8#$D3#$D1'', WsmAhciInfoLine(A, L) and (Length(L) <= WsmBlockLineMax));
  A.State := bpsNotProbed;
  Check('SATA: '#$D3#$D4#$C1#$CE' "'#$CE#$C5' '#$D0#$D2#$CF#$C2#$D5#$D7#$C1#$CC#$C9'" '#$CD#$CF#$D7#$DE#$C9#$D4#$D8'', not WsmAhciInfoLine(A, L));

  { ╤ндексований хук для в╕кна "Система". }
  WsmBlockInfoReset;
  WsmAhciInfoReset;
  WsmAhciInfo := A;
  WsmAhciInfo.State := bpsReady;
  WsmAhciInfo.Inventory := True;
  Check(#$C8#$D5#$CB': '#$A6#$CE#$C4#$C5#$CB#$D3' 0 '#$CD#$CF#$D7#$DE#$C9#$D4#$D8' '#$C2#$C5#$DA' '#$D0#$D2#$CF#$C2#$C9' VirtIO', not WsmStorageLine(0, L));
  Check(#$C8#$D5#$CB': '#$A6#$CE#$C4#$C5#$CB#$D3' 1 '#$D7#$A6#$C4#$C4#$C1#$A4' SATA', WsmStorageLine(1, L) and (Pos('SATA ', L) = 1));
  Check(#$C8#$D5#$CB': '#$A6#$CE#$C4#$C5#$CB#$D3' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$CD#$CF#$D7#$DE#$C9#$D4#$D8'', (not WsmStorageLine(3, L)) and (not WsmStorageLine(-1, L)) and
    (L = ''));
  WsmAhciInfoReset;

  { NVMe (K6): рядок не об╕ця╓ б╕льше, н╕ж дов╕в режим. }
  WsmNvmeInfoReset;
  Check('NVMe: '#$D0#$D2#$CF#$C2#$C9' '#$CE#$C5' '#$C2#$D5#$CC#$CF', '#$D2#$D1#$C4#$CB#$C1' '#$CE#$C5#$CD#$C1'', not WsmNvmeInfoLine(WsmNvmeInfo, L));
  FillChar(N, SizeOf(N), 0);
  N.Bus := 3; N.Dev := 0; N.Func := 0;
  N.State := bpsAbsent;
  Check('NVMe: '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2#$C1' '#$CE#$C5#$CD#$C1#$A4'', WsmNvmeInfoLine(N, L) and (L = 'NVMe: '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2#$C1' '#$CE#$C5#$CD#$C1#$A4''));
  N.State := bpsSkipped;
  Check('NVMe: '#$D0#$D2#$CF#$D0#$D5#$DD#$C5#$CE#$CF'', WsmNvmeInfoLine(N, L) and (L = 'NVMe: '#$D0#$D2#$CF#$D0#$D5#$DD#$C5#$CE#$CF''));
  N.State := bpsFailed;
  Check('NVMe: '#$DA#$C2#$A6#$CA' '#$CE#$C1#$DA#$C9#$D7#$C1#$A4' '#$C1#$C4#$D2#$C5#$D3#$D5'', WsmNvmeInfoLine(N, L) and (L = 'NVMe 03:00.0: '#$DA#$C2#$A6#$CA''));
  N.State := bpsReady;
  N.Inventory := True;
  N.VsMajor := 1; N.VsMinor := 4;
  Check('NVMe: '#$CF#$C7#$CC#$D1#$C4' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$D7#$C5#$D2#$D3#$A6#$C0' '#$CA' '#$CE#$C5' '#$CF#$C2#$A6#$C3#$D1#$A4' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'', WsmNvmeInfoLine(N, L) and
    (L = 'NVMe 03:00.0: v1.4 ('#$CF#$C7#$CC#$D1#$C4')') and (Pos(#$DE#$C9#$D4#$C1#$CE#$CE#$D1'', L) = 0) and (Pos(#$C4#$C9#$D3#$CB'', L) = 0));
  N.VsMajor := 2; N.VsMinor := 0;
  Check('NVMe: '#$D7#$C5#$D2#$D3#$A6#$D1' 2.0', WsmNvmeInfoLine(N, L) and (L = 'NVMe 03:00.0: v2.0 ('#$CF#$C7#$CC#$D1#$C4')'));
  N.Inventory := False;
  N.ReadOk := False;
  Check('NVMe: '#$C1#$CB#$D4#$C9#$D7#$CE#$C9#$CA' '#$D2#$C5#$D6#$C9#$CD' '#$C2#$C5#$DA' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$CF#$C7#$CF' '#$D3#$C5#$CB#$D4#$CF#$D2#$C1' '#$CE#$C5' '#$CF#$C2#$A6#$C3#$D1#$A4' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'',
    WsmNvmeInfoLine(N, L) and (L = 'NVMe 03:00.0: '#$CE#$C5' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1''));
  N.ReadOk := True;
  Check('NVMe: '#$D3#$C5#$CB#$D4#$CF#$D2' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$CF'', WsmNvmeInfoLine(N, L) and (L = 'NVMe 03:00.0: '#$C4#$C9#$D3#$CB', '#$DE#$C9#$D4#$C1#$CE#$CE#$D1''));
  N.Bus := $FF; N.Dev := $1F; N.Func := 7;
  N.Inventory := True; N.VsMajor := 255; N.VsMinor := 255;
  Check('NVMe: '#$CE#$C1#$CA#$C4#$CF#$D7#$DB#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D7#$CD#$A6#$DD#$D5#$A4#$D4#$D8#$D3#$D1'', WsmNvmeInfoLine(N, L) and (Length(L) <= WsmBlockLineMax));
  N.State := bpsNotProbed;
  Check('NVMe: '#$D3#$D4#$C1#$CE' "'#$CE#$C5' '#$D0#$D2#$CF#$C2#$D5#$D7#$C1#$CC#$C9'" '#$CD#$CF#$D7#$DE#$C9#$D4#$D8'', not WsmNvmeInfoLine(N, L));

  WsmNvmeInfoReset;
  WsmNvmeInfo := N;
  WsmNvmeInfo.State := bpsReady;
  WsmNvmeInfo.Inventory := False; WsmNvmeInfo.ReadOk := True;
  Check(#$C8#$D5#$CB': '#$A6#$CE#$C4#$C5#$CB#$D3' 2 '#$D7#$A6#$C4#$C4#$C1#$A4' NVMe', WsmStorageLine(2, L) and (Pos('NVMe ', L) = 1));
  Check(#$C8#$D5#$CB': '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$D2#$D1#$C4#$CB#$A6#$D7' 3', WsmStorageLines = 3);
  WsmNvmeInfoReset;

  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures = 0 then
    WriteLn('WSM_BLOCK_INFO_SELFTEST_OK')
  else
    Halt(1);
end.
