{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Залізо в декларації системи (ADR 0050): заявлений рівень CPU не може бути
  вищим за підтверджений клас машини.

  Факти дає /proc/cpuinfo (bazar_cpu_isa): спільний рівень усіх процесорів
  хоста, x86-64-v1..v4, і /proc/meminfo: MemTotal у МіБ. Декларація лише
  заявляє намір (hardware.cpu-level, hardware.memory-mib); класифікатор
  лишається спостереженням, а не дозволом.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit bazar_system_hw;

interface

{ Спільний рівень x86-64 з тексту /proc/cpuinfo; False - не підтверджено. }
function BazarSystemHwConfirm(const CpuInfoText: string; var Level: Byte;
  var ErrorText: string): Boolean;

{ Заявлений рівень (1..4) проти підтвердженого класу машини. Відмова:
  клас не підтверджено або заявлено вище за нього. }
function BazarSystemHwCheck(DeclaredLevel: Byte; const CpuInfoText: string;
  var ConfirmedLevel: Byte; var ErrorText: string): Boolean;

{ Пам'ять машини з тексту /proc/meminfo: рядок MemTotal: N kB -> МіБ.
  False - рядка немає або він не число. }
function BazarSystemMemTotal(const MemInfoText: string; var TotalMib: LongInt;
  var ErrorText: string): Boolean;

{ Заявлений hardware.memory-mib (0 - не заявлено) проти фактичної пам'яті.
  Відмова: факти не прочитано або машина має менше, ніж оголошено. }
function BazarSystemMemCheck(DeclaredMib: LongInt; const MemInfoText: string;
  var TotalMib: LongInt; var ErrorText: string): Boolean;

implementation

uses
  SysUtils, bazar_cpu_isa;

function BazarSystemHwConfirm(const CpuInfoText: string; var Level: Byte;
  var ErrorText: string): Boolean;
begin
  Level := 0;
  ErrorText := '';
  BazarSystemHwConfirm := DetectCpuIsaLevelFromText(CpuInfoText, Level,
    ErrorText);
end;

function BazarSystemHwCheck(DeclaredLevel: Byte; const CpuInfoText: string;
  var ConfirmedLevel: Byte; var ErrorText: string): Boolean;
begin
  BazarSystemHwCheck := False;
  ConfirmedLevel := 0;
  ErrorText := '';
  if (DeclaredLevel < 1) or (DeclaredLevel > 4) then
  begin
    ErrorText := 'заявлений рівень CPU має бути v1..v4';
    Exit;
  end;
  if not BazarSystemHwConfirm(CpuInfoText, ConfirmedLevel, ErrorText) then
  begin
    ErrorText := 'клас машини не підтверджено: ' + ErrorText;
    Exit;
  end;
  if DeclaredLevel > ConfirmedLevel then
  begin
    ErrorText := 'ціль збірки x86-64-v' + IntToStr(DeclaredLevel) +
      ' вища за підтверджений клас машини x86-64-v' +
      IntToStr(ConfirmedLevel);
    Exit;
  end;
  BazarSystemHwCheck := True;
end;

{ Рядок 'MemTotal:' із /proc/meminfo: число в kB. }
function BazarSystemMemTotal(const MemInfoText: string; var TotalMib: LongInt;
  var ErrorText: string): Boolean;
var
  Start, Stop, I: LongInt;
  Line, Number: string;
  Kb: QWord;
  Digit: QWord;
begin
  BazarSystemMemTotal := False;
  TotalMib := 0;
  ErrorText := '';
  Start := 1;
  while Start <= Length(MemInfoText) do
  begin
    Stop := Start;
    while (Stop <= Length(MemInfoText)) and (MemInfoText[Stop] <> #10) do
      Inc(Stop);
    Line := Copy(MemInfoText, Start, Stop - Start);
    if Copy(Line, 1, 9) = 'MemTotal:' then
    begin
      Number := '';
      for I := 10 to Length(Line) do
        if Line[I] in ['0'..'9'] then
          Number := Number + Line[I]
        else if Number <> '' then
          Break;
      if Number = '' then
      begin
        ErrorText := 'MemTotal без числа';
        Exit;
      end;
      Kb := 0;
      for I := 1 to Length(Number) do
      begin
        Digit := QWord(Ord(Number[I]) - Ord('0'));
        if Kb > (High(QWord) - Digit) div 10 then
        begin
          ErrorText := 'MemTotal завеликий';
          Exit;
        end;
        Kb := Kb * 10 + Digit;
      end;
      TotalMib := LongInt(Kb div 1024);
      BazarSystemMemTotal := True;
      Exit;
    end;
    Start := Stop + 1;
  end;
  ErrorText := 'у meminfo немає рядка MemTotal:';
end;

function BazarSystemMemCheck(DeclaredMib: LongInt; const MemInfoText: string;
  var TotalMib: LongInt; var ErrorText: string): Boolean;
begin
  BazarSystemMemCheck := False;
  TotalMib := 0;
  ErrorText := '';
  if DeclaredMib < 0 then
  begin
    ErrorText := 'hardware.memory-mib не може бути від''ємним';
    Exit;
  end;
  if not BazarSystemMemTotal(MemInfoText, TotalMib, ErrorText) then
  begin
    ErrorText := 'пам''ять машини не підтверджено: ' + ErrorText;
    Exit;
  end;
  if (DeclaredMib > 0) and (TotalMib < DeclaredMib) then
  begin
    ErrorText := 'машина має ' + IntToStr(TotalMib) +
      ' МіБ, а декларація вимагає ' + IntToStr(DeclaredMib) + ' МіБ';
    Exit;
  end;
  BazarSystemMemCheck := True;
end;

end.
