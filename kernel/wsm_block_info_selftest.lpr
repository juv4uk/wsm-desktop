{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест тексту про диск для в╕кна ~Система~ (K6). Без зал╕за. }
program wsm_block_info_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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
    Result := '<нема╓>';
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
  Check('до проби в╕кно н╕чого не показу╓', not WsmBlockInfoStorageLine(L) and (L = ''));

  I.State := bpsAbsent;
  Check('пристрою нема╓', LineOf(I) = 'Диск: VirtIO нема╓');
  I.State := bpsSkipped;
  Check('пропущено', LineOf(I) = 'Диск: пропущено');
  I.State := bpsFailed;
  Check('зб╕й назива╓ адресу', LineOf(I) = 'Диск 00:03.0: зб╕й');

  I.State := bpsReady;
  Check('готовий, але не чита╓ться: не об╕ця╓ читання', LineOf(I) = 'Диск 00:03.0: не чита╓ться');
  I.ReadOk := True;
  Check('чита╓ться без кадру WSMB', LineOf(I) = 'Диск 00:03.0: без кадру WSMB');
  I.FrameOk := True;
  Check('читання з кадром', LineOf(I) = 'Диск 00:03.0: читання');
  Check('слово ~запис~ не з`явля╓ться без доказаного запису', Pos('запис', LineOf(I)) = 0);
  I.WriteTested := True;
  Check('запис доведений', LineOf(I) = 'Диск 00:03.0: читання, запис');

  { Адреса: ш╕стнадцяткова, з нулями, функц╕я одна цифра. }
  I.Bus := $1F; I.Dev := $0A; I.Func := 5;
  Check('адреса пишеться ш╕стнадцятково', LineOf(I) = 'Диск 1f:0a.5: читання, запис');
  I.Func := 15;
  Check('функц╕я PCI не виходить за 0..7', Pos('.7:', LineOf(I)) > 0);

  { Жоден стан не да╓ рядка, довшого за межу в╕кна. }
  I.Bus := $FF; I.Dev := $1F; I.Func := 7;
  for S := Low(S) to High(S) do
  begin
    I.State := S;
    if WsmBlockInfoLine(I, L) then
      Check('довжина рядка для стану ' + IntToStr(Ord(S)), Length(L) <= WsmBlockLineMax);
  end;

  { Зн╕мок, який чита╓ хук. }
  WsmBlockInfo := I;
  WsmBlockInfo.State := bpsReady;
  Check('хук в╕дда╓ рядок з╕ зн╕мка', WsmBlockInfoStorageLine(L) and (Pos('Диск ff:1f.7', L) = 1));
  WsmBlockInfoReset;
  Check('скидання поверта╓ ~не пробували~', not WsmBlockInfoStorageLine(L));

  { SATA (K6): рядок не об╕ця╓ б╕льше, н╕ж дов╕в режим. }
  WsmAhciInfoReset;
  Check('SATA: проби не було, рядка нема', not WsmAhciInfoLine(WsmAhciInfo, L));
  FillChar(A, SizeOf(A), 0);
  A.Bus := 0; A.Dev := $1F; A.Func := 2;
  A.State := bpsAbsent;
  Check('SATA: контролера нема╓', WsmAhciInfoLine(A, L) and (L = 'SATA: контролера нема╓'));
  A.State := bpsSkipped;
  Check('SATA: пропущено', WsmAhciInfoLine(A, L) and (L = 'SATA: пропущено'));
  A.State := bpsFailed;
  Check('SATA: зб╕й назива╓ адресу', WsmAhciInfoLine(A, L) and (L = 'SATA 00:1f.2: зб╕й'));
  A.State := bpsReady;
  A.Inventory := True;
  A.SataDisks := 0;
  Check('SATA: огляд без диск╕в', WsmAhciInfoLine(A, L) and (L = 'SATA 00:1f.2: диск╕в нема (огляд)'));
  A.SataDisks := 3;
  Check('SATA: огляд не об╕ця╓ читання', WsmAhciInfoLine(A, L) and (L = 'SATA 00:1f.2: диск╕в 3 (огляд)') and
    (Pos('читання', L) = 0));
  A.SataDisks := 12;
  Check('SATA: двозначне число диск╕в', WsmAhciInfoLine(A, L) and (L = 'SATA 00:1f.2: диск╕в 12 (огляд)'));
  A.Inventory := False;
  A.SataDisks := 2;
  A.ReadOk := 0;
  Check('SATA: активний режим без прочитаного диска не об╕ця╓ читання',
    WsmAhciInfoLine(A, L) and (L = 'SATA 00:1f.2: не чита╓ться'));
  A.ReadOk := 2;
  Check('SATA: прочитано два диски', WsmAhciInfoLine(A, L) and (L = 'SATA 00:1f.2: диск 2, читання'));
  A.Bus := $FF; A.Dev := $1F; A.Func := 7;
  Check('SATA: найдовша адреса вм╕щу╓ться', WsmAhciInfoLine(A, L) and (Length(L) <= WsmBlockLineMax));
  A.State := bpsNotProbed;
  Check('SATA: стан ~не пробували~ мовчить', not WsmAhciInfoLine(A, L));

  { ╤ндексований хук для в╕кна ~Система~. }
  WsmBlockInfoReset;
  WsmAhciInfoReset;
  WsmAhciInfo := A;
  WsmAhciInfo.State := bpsReady;
  WsmAhciInfo.Inventory := True;
  Check('хук: ╕ндекс 0 мовчить без проби VirtIO', not WsmStorageLine(0, L));
  Check('хук: ╕ндекс 1 в╕дда╓ SATA', WsmStorageLine(1, L) and (Pos('SATA ', L) = 1));
  Check('хук: ╕ндекс поза межами мовчить', (not WsmStorageLine(3, L)) and (not WsmStorageLine(-1, L)) and
    (L = ''));
  WsmAhciInfoReset;

  { NVMe (K6): рядок не об╕ця╓ б╕льше, н╕ж дов╕в режим. }
  WsmNvmeInfoReset;
  Check('NVMe: проби не було, рядка нема', not WsmNvmeInfoLine(WsmNvmeInfo, L));
  FillChar(N, SizeOf(N), 0);
  N.Bus := 3; N.Dev := 0; N.Func := 0;
  N.State := bpsAbsent;
  Check('NVMe: контролера нема╓', WsmNvmeInfoLine(N, L) and (L = 'NVMe: контролера нема╓'));
  N.State := bpsSkipped;
  Check('NVMe: пропущено', WsmNvmeInfoLine(N, L) and (L = 'NVMe: пропущено'));
  N.State := bpsFailed;
  Check('NVMe: зб╕й назива╓ адресу', WsmNvmeInfoLine(N, L) and (L = 'NVMe 03:00.0: зб╕й'));
  N.State := bpsReady;
  N.Inventory := True;
  N.VsMajor := 1; N.VsMinor := 4;
  Check('NVMe: огляд показу╓ верс╕ю й не об╕ця╓ читання', WsmNvmeInfoLine(N, L) and
    (L = 'NVMe 03:00.0: v1.4 (огляд)') and (Pos('читання', L) = 0) and (Pos('диск', L) = 0));
  N.VsMajor := 2; N.VsMinor := 0;
  Check('NVMe: верс╕я 2.0', WsmNvmeInfoLine(N, L) and (L = 'NVMe 03:00.0: v2.0 (огляд)'));
  N.Inventory := False;
  N.ReadOk := False;
  Check('NVMe: активний режим без прочитаного сектора не об╕ця╓ читання',
    WsmNvmeInfoLine(N, L) and (L = 'NVMe 03:00.0: не чита╓ться'));
  N.ReadOk := True;
  Check('NVMe: сектор прочитано', WsmNvmeInfoLine(N, L) and (L = 'NVMe 03:00.0: диск, читання'));
  N.Bus := $FF; N.Dev := $1F; N.Func := 7;
  N.Inventory := True; N.VsMajor := 255; N.VsMinor := 255;
  Check('NVMe: найдовший рядок вм╕щу╓ться', WsmNvmeInfoLine(N, L) and (Length(L) <= WsmBlockLineMax));
  N.State := bpsNotProbed;
  Check('NVMe: стан ~не пробували~ мовчить', not WsmNvmeInfoLine(N, L));

  WsmNvmeInfoReset;
  WsmNvmeInfo := N;
  WsmNvmeInfo.State := bpsReady;
  WsmNvmeInfo.Inventory := False; WsmNvmeInfo.ReadOk := True;
  Check('хук: ╕ндекс 2 в╕дда╓ NVMe', WsmStorageLine(2, L) and (Pos('NVMe ', L) = 1));
  Check('хук: к╕льк╕сть рядк╕в 3', WsmStorageLines = 3);
  WsmNvmeInfoReset;

  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures = 0 then
    WriteLn('WSM_BLOCK_INFO_SELFTEST_OK')
  else
    Halt(1);
end.
