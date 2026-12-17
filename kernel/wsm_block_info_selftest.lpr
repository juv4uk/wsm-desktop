{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест тексту про диск для вікна «Система» (K6). Без заліза. }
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
    Result := '<немає>';
end;

var
  I: TWsmKernelBlockInfo;
  A: TWsmAhciInfo;
  L: string;
  S: TWsmBlockProbeState;
begin
  FillChar(I, SizeOf(I), 0);
  I.Bus := 0; I.Dev := 3; I.Func := 0;

  WsmBlockInfoReset;
  Check('до проби вікно нічого не показує', not WsmBlockInfoStorageLine(L) and (L = ''));

  I.State := bpsAbsent;
  Check('пристрою немає', LineOf(I) = 'Диск: VirtIO немає');
  I.State := bpsSkipped;
  Check('пропущено', LineOf(I) = 'Диск: пропущено');
  I.State := bpsFailed;
  Check('збій називає адресу', LineOf(I) = 'Диск 00:03.0: збій');

  I.State := bpsReady;
  Check('готовий, але не читається: не обіцяє читання', LineOf(I) = 'Диск 00:03.0: не читається');
  I.ReadOk := True;
  Check('читається без кадру WSMB', LineOf(I) = 'Диск 00:03.0: без кадру WSMB');
  I.FrameOk := True;
  Check('читання з кадром', LineOf(I) = 'Диск 00:03.0: читання');
  Check('слово «запис» не з`являється без доказаного запису', Pos('запис', LineOf(I)) = 0);
  I.WriteTested := True;
  Check('запис доведений', LineOf(I) = 'Диск 00:03.0: читання, запис');

  { Адреса: шістнадцяткова, з нулями, функція одна цифра. }
  I.Bus := $1F; I.Dev := $0A; I.Func := 5;
  Check('адреса пишеться шістнадцятково', LineOf(I) = 'Диск 1f:0a.5: читання, запис');
  I.Func := 15;
  Check('функція PCI не виходить за 0..7', Pos('.7:', LineOf(I)) > 0);

  { Жоден стан не дає рядка, довшого за межу вікна. }
  I.Bus := $FF; I.Dev := $1F; I.Func := 7;
  for S := Low(S) to High(S) do
  begin
    I.State := S;
    if WsmBlockInfoLine(I, L) then
      Check('довжина рядка для стану ' + IntToStr(Ord(S)), Length(L) <= WsmBlockLineMax);
  end;

  { Знімок, який читає хук. }
  WsmBlockInfo := I;
  WsmBlockInfo.State := bpsReady;
  Check('хук віддає рядок зі знімка', WsmBlockInfoStorageLine(L) and (Pos('Диск ff:1f.7', L) = 1));
  WsmBlockInfoReset;
  Check('скидання повертає «не пробували»', not WsmBlockInfoStorageLine(L));

  { SATA (K6): рядок не обіцяє більше, ніж довів режим. }
  WsmAhciInfoReset;
  Check('SATA: проби не було, рядка нема', not WsmAhciInfoLine(WsmAhciInfo, L));
  FillChar(A, SizeOf(A), 0);
  A.Bus := 0; A.Dev := $1F; A.Func := 2;
  A.State := bpsAbsent;
  Check('SATA: контролера немає', WsmAhciInfoLine(A, L) and (L = 'SATA: контролера немає'));
  A.State := bpsSkipped;
  Check('SATA: пропущено', WsmAhciInfoLine(A, L) and (L = 'SATA: пропущено'));
  A.State := bpsFailed;
  Check('SATA: збій називає адресу', WsmAhciInfoLine(A, L) and (L = 'SATA 00:1f.2: збій'));
  A.State := bpsReady;
  A.Inventory := True;
  A.SataDisks := 0;
  Check('SATA: огляд без дисків', WsmAhciInfoLine(A, L) and (L = 'SATA 00:1f.2: дисків нема (огляд)'));
  A.SataDisks := 3;
  Check('SATA: огляд не обіцяє читання', WsmAhciInfoLine(A, L) and (L = 'SATA 00:1f.2: дисків 3 (огляд)') and
    (Pos('читання', L) = 0));
  A.SataDisks := 12;
  Check('SATA: двозначне число дисків', WsmAhciInfoLine(A, L) and (L = 'SATA 00:1f.2: дисків 12 (огляд)'));
  A.Inventory := False;
  A.SataDisks := 2;
  A.ReadOk := 0;
  Check('SATA: активний режим без прочитаного диска не обіцяє читання',
    WsmAhciInfoLine(A, L) and (L = 'SATA 00:1f.2: не читається'));
  A.ReadOk := 2;
  Check('SATA: прочитано два диски', WsmAhciInfoLine(A, L) and (L = 'SATA 00:1f.2: диск 2, читання'));
  A.Bus := $FF; A.Dev := $1F; A.Func := 7;
  Check('SATA: найдовша адреса вміщується', WsmAhciInfoLine(A, L) and (Length(L) <= WsmBlockLineMax));
  A.State := bpsNotProbed;
  Check('SATA: стан «не пробували» мовчить', not WsmAhciInfoLine(A, L));

  { Індексований хук для вікна «Система». }
  WsmBlockInfoReset;
  WsmAhciInfoReset;
  WsmAhciInfo := A;
  WsmAhciInfo.State := bpsReady;
  WsmAhciInfo.Inventory := True;
  Check('хук: індекс 0 мовчить без проби VirtIO', not WsmStorageLine(0, L));
  Check('хук: індекс 1 віддає SATA', WsmStorageLine(1, L) and (Pos('SATA ', L) = 1));
  Check('хук: індекс поза межами мовчить', (not WsmStorageLine(2, L)) and (not WsmStorageLine(-1, L)) and
    (L = ''));
  WsmAhciInfoReset;

  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures = 0 then
    WriteLn('WSM_BLOCK_INFO_SELFTEST_OK')
  else
    Halt(1);
end.
