{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Вузький виконавець x86 ACPI power actions (#1817).
  ACPI-таблиці тут уже мають бути перевірені wsm.acpi; цей модуль повторно
  перевіряє межі перед I/O. Hosted selftest використовує підроблені порти.
  True означає ~команду видано~, а не доказ фізичного вимкнення/перезапуску.
}
unit wsm.power;

{$mode fpc}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm.acpi;

const
  WSM_POWER_KBC_STATUS = $64;
  WSM_POWER_KBC_COMMAND = $64;
  WSM_POWER_KBC_RESET = $FE;
  WSM_POWER_KBC_POLL_MAX = 65536;
  WSM_POWER_SLP_TYP_MASK = $3C00;
  WSM_POWER_SLP_EN = $2000;
  WSM_POWER_SCI_EN = $0001;

type
  TWsmPowerRead8 = function(Context: Pointer; Port: Word; var Value: Byte): Boolean; cdecl;
  TWsmPowerWrite8 = function(Context: Pointer; Port: Word; Value: Byte): Boolean; cdecl;
  TWsmPowerRead16 = function(Context: Pointer; Port: Word; var Value: Word): Boolean; cdecl;
  TWsmPowerWrite16 = function(Context: Pointer; Port: Word; Value: Word): Boolean; cdecl;

  TWsmPowerIo = record
    Context: Pointer;
    ReadPort8: TWsmPowerRead8;
    WritePort8: TWsmPowerWrite8;
    ReadPort16: TWsmPowerRead16;
    WritePort16: TWsmPowerWrite16;
  end;

  TWsmPowerError = string[95];

function WsmPowerShutdown(const Info: TWsmAcpiPowerInfo; const Io: TWsmPowerIo;
  var Error: TWsmPowerError): Boolean;
function WsmPowerReboot(const Info: TWsmAcpiPowerInfo; const Io: TWsmPowerIo;
  var Error: TWsmPowerError): Boolean;

implementation

function SleepControl(Current: Word; SleepType: Byte): Word;
begin
  SleepControl := (Current and not Word(WSM_POWER_SLP_TYP_MASK)) or
    (Word(SleepType) shl 10) or WSM_POWER_SLP_EN;
end;

function WsmPowerShutdown(const Info: TWsmAcpiPowerInfo; const Io: TWsmPowerIo;
  var Error: TWsmPowerError): Boolean;
var
  CurrentA, CurrentB, NewA, NewB: Word;
begin
  WsmPowerShutdown := False;
  Error := '';
  if not Info.ShutdownValid then
  begin
    Error := 'ACPI S5 data is absent or unverified';
    Exit;
  end;
  if (Info.Pm1aControlPort = 0) or (Info.Pm1ControlLength <> 2) or
     (Info.SleepTypeA > 7) or (Info.SleepTypeB > 7) then
  begin
    Error := 'ACPI PM1 control fields are outside bounds';
    Exit;
  end;
  if (Info.Pm1bControlPort <> 0) and
     (Info.Pm1bControlPort = Info.Pm1aControlPort) then
  begin
    Error := 'ACPI PM1a and PM1b ports are invalid';
    Exit;
  end;
  if not Assigned(Io.ReadPort16) or not Assigned(Io.WritePort16) then
  begin
    Error := '16-bit port I/O is unavailable';
    Exit;
  end;
  if not Io.ReadPort16(Io.Context, Info.Pm1aControlPort, CurrentA) then
  begin
    Error := 'cannot read PM1a control register';
    Exit;
  end;
  if (CurrentA and WSM_POWER_SCI_EN) = 0 then
  begin
    Error := 'ACPI SCI_EN is not set';
    Exit;
  end;
  NewA := SleepControl(CurrentA, Info.SleepTypeA);

  if Info.Pm1bControlPort <> 0 then
  begin
    if not Io.ReadPort16(Io.Context, Info.Pm1bControlPort, CurrentB) then
    begin
      Error := 'cannot read PM1b control register';
      Exit;
    end;
    NewB := SleepControl(CurrentB, Info.SleepTypeB);
    if not Io.WritePort16(Io.Context, Info.Pm1bControlPort, NewB) then
    begin
      Error := 'cannot write PM1b control register';
      Exit;
    end;
  end;

  if not Io.WritePort16(Io.Context, Info.Pm1aControlPort, NewA) then
  begin
    Error := 'cannot write PM1a control register';
    Exit;
  end;
  WsmPowerShutdown := True;
end;

function WsmPowerReboot(const Info: TWsmAcpiPowerInfo; const Io: TWsmPowerIo;
  var Error: TWsmPowerError): Boolean;
var
  Status: Byte;
  I: LongWord;
begin
  WsmPowerReboot := False;
  Error := '';
  if Info.ResetValid and (Info.ResetPort <> 0) and Assigned(Io.WritePort8) then
    if Io.WritePort8(Io.Context, Info.ResetPort, Info.ResetValue) then
    begin
      WsmPowerReboot := True;
      Exit;
    end;
  if not Assigned(Io.ReadPort8) or not Assigned(Io.WritePort8) then
  begin
    Error := '8-bit port I/O is unavailable';
    Exit;
  end;
  I := 0;
  while I < WSM_POWER_KBC_POLL_MAX do
  begin
    if not Io.ReadPort8(Io.Context, WSM_POWER_KBC_STATUS, Status) then
    begin
      Error := 'cannot read keyboard-controller status';
      Exit;
    end;
    if (Status and $02) = 0 then
    begin
      if not Io.WritePort8(Io.Context, WSM_POWER_KBC_COMMAND, WSM_POWER_KBC_RESET) then
      begin
        Error := 'cannot issue keyboard-controller reset';
        Exit;
      end;
      WsmPowerReboot := True;
      Exit;
    end;
    Inc(I);
  end;
  Error := 'keyboard-controller input buffer stayed busy';
end;

end.
