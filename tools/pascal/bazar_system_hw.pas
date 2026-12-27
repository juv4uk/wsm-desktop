{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Залізо в декларації системи (ADR 0050): заявлений рівень CPU не може бути
  вищим за підтверджений клас машини.

  Факти дає /proc/cpuinfo (bazar_cpu_isa): спільний рівень усіх процесорів
  хоста, x86-64-v1..v4. Декларація лише заявляє намір (system.cpu-level);
  класифікатор лишається спостереженням, а не дозволом.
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

end.
