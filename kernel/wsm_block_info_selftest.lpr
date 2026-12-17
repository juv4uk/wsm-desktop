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

  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures = 0 then
    WriteLn('WSM_BLOCK_INFO_SELFTEST_OK')
  else
    Halt(1);
end.
