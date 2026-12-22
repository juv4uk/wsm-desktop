{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Hosted-самотест моста живлення (#1817): підроблені ACPI-дані й підроблені
  порти проходять тим самим кодом, що й справжні. Перевіряється не фізичне
  вимкнення, а те, що команда видається на правильний порт і що відмова
  лишається відмовою. }
program wsm_kernel_power_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, wsm.acpi, wsm.power, wsm.kernel_power;

const
  Pm1aPort = $404;
  Pm1bPort = $408;
  ResetPort = $CF9;
  KbcStatus = $64;
  KbcCommand = $64;

type
  TFakePorts = record
    Pm1aValue: Word;
    Pm1bValue: Word;
    KbcStatus: Byte;
    Write16Count: LongInt;
    LastWrite16Port: Word;
    LastWrite16Value: Word;
    Write8Count: LongInt;
    LastWrite8Port: Word;
    LastWrite8Value: Byte;
  end;

var
  Failures: LongInt;
  Checks: LongInt;
  Fake: TFakePorts;

procedure Check(Condition: Boolean; const What: string);
begin
  Inc(Checks);
  if not Condition then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function Read8(Context: Pointer; Port: Word; out Value: Byte): Boolean; cdecl;
begin
  Value := TFakePorts(Context^).KbcStatus;
  Result := True;
end;

function Write8(Context: Pointer; Port: Word; Value: Byte): Boolean; cdecl;
begin
  Inc(TFakePorts(Context^).Write8Count);
  TFakePorts(Context^).LastWrite8Port := Port;
  TFakePorts(Context^).LastWrite8Value := Value;
  Result := True;
end;

function Read16(Context: Pointer; Port: Word; out Value: Word): Boolean; cdecl;
begin
  if Port = Pm1aPort then
    Value := TFakePorts(Context^).Pm1aValue
  else
    Value := TFakePorts(Context^).Pm1bValue;
  Result := True;
end;

function Write16(Context: Pointer; Port: Word; Value: Word): Boolean; cdecl;
begin
  Inc(TFakePorts(Context^).Write16Count);
  TFakePorts(Context^).LastWrite16Port := Port;
  TFakePorts(Context^).LastWrite16Value := Value;
  Result := True;
end;

function FakeIo: TWsmPowerIo;
begin
  Result.Context := @Fake;
  Result.ReadPort8 := @Read8;
  Result.WritePort8 := @Write8;
  Result.ReadPort16 := @Read16;
  Result.WritePort16 := @Write16;
end;

function IoWithout16: TWsmPowerIo;
begin
  Result := FakeIo;
  Result.ReadPort16 := nil;
  Result.WritePort16 := nil;
end;

function IoWithout8: TWsmPowerIo;
begin
  Result := FakeIo;
  Result.ReadPort8 := nil;
  Result.WritePort8 := nil;
end;

{ Жодного порту: так виглядає машина, де I/O не зв'язався взагалі. }
function IoNone: TWsmPowerIo;
begin
  Result.Context := @Fake;
  Result.ReadPort8 := nil;
  Result.WritePort8 := nil;
  Result.ReadPort16 := nil;
  Result.WritePort16 := nil;
end;

{ S5 із справжнім PM1a: SCI_EN уже стоїть, як його ставить прошивка. }
function S5Info: TWsmAcpiPowerInfo;
begin
  Result := Default(TWsmAcpiPowerInfo);
  Result.ShutdownValid := True;
  Result.Pm1aControlPort := Pm1aPort;
  Result.Pm1ControlLength := 2;
  Result.SleepTypeA := 5;
  Result.ResetValid := True;
  Result.ResetPort := ResetPort;
  Result.ResetValue := $06;
end;

function NoS5Info: TWsmAcpiPowerInfo;
begin
  Result := Default(TWsmAcpiPowerInfo);
  Result.ResetValid := True;
  Result.ResetPort := ResetPort;
  Result.ResetValue := $06;
end;

procedure ResetFake;
begin
  Fake.Pm1aValue := $0001;   { SCI_EN }
  Fake.Pm1bValue := $0001;
  Fake.KbcStatus := 0;
  Fake.Write16Count := 0;
  Fake.LastWrite16Port := 0;
  Fake.LastWrite16Value := 0;
  Fake.Write8Count := 0;
  Fake.LastWrite8Port := 0;
  Fake.LastWrite8Value := 0;
end;

var
  Error: TWsmKernelPowerError;
  Info: TWsmAcpiPowerInfo;

begin
  Failures := 0;
  Checks := 0;
  ResetFake;

  { 1. До Attach виконавця немає: спроба відмовляє, нічого не пише. }
  Check(not WsmKernelPowerReady, 'до Attach виконавця немає');
  Check(not WsmKernelPowerRequest(False), 'вимкнення без виконавця відмовляє');
  Check(Pos('not attached', WsmKernelPowerError) > 0,
    'причина відмови - виконавця не під''єднано');
  Check(Fake.Write16Count = 0, 'без виконавця жодного запису в порт');
  Check(Fake.Write8Count = 0, 'без виконавця жодного байта в порт');

  { 2. Немає ні S5, ні портів: Attach відмовляє з причиною. }
  Check(not WsmKernelPowerAttach(Default(TWsmAcpiPowerInfo), IoNone, Error),
    'Attach без ACPI і без портів відмовляє');
  Check(Error <> '', 'відмова Attach має причину');
  Check(not WsmKernelPowerReady, 'після відмови виконавця немає');

  { 3. Повний виконавець: S5 і reset. }
  Check(WsmKernelPowerAttach(S5Info, FakeIo, Error), 'Attach із S5 і reset');
  Check(Error = '', 'успішний Attach без причини');
  Check(WsmKernelPowerReady, 'виконавець готовий');

  { 4. Вимкнення: SLP_EN і тип сну в PM1a, один запис. }
  Check(WsmKernelPowerRequest(False), 'вимкнення видано');
  Check(Fake.Write16Count = 1, 'вимкнення - рівно один 16-бітний запис');
  Check(Fake.LastWrite16Port = Pm1aPort, 'запис у PM1a control');
  Check((Fake.LastWrite16Value and WSM_POWER_SLP_EN) <> 0, 'SLP_EN стоїть');
  { SLP_TYP це біти 10-12; WSM_POWER_SLP_TYP_MASK ширший, бо накриває ще й
    SLP_EN у біті 13, тому тип читається своєю маскою. }
  Check(((Fake.LastWrite16Value shr 10) and $07) = 5, 'тип сну S5 у полі SLP_TYP');
  Check(WsmKernelPowerError = '', 'після успіху причина порожня');

  { 5. Перезавантаження йде через reset-порт, а не через S5. }
  Check(WsmKernelPowerRequest(True), 'перезавантаження видано');
  Check(Fake.Write8Count = 1, 'перезавантаження - рівно один байтовий запис');
  Check(Fake.LastWrite8Port = ResetPort, 'reset пише в CF9');
  Check(Fake.LastWrite8Value = $06, 'reset пише значення з ACPI');
  Check(Fake.Write16Count = 1, 'перезавантаження не торкало PM1a');

  { 6. Лише reset: вимкнення чесно відмовляє, перезавантаження працює. }
  ResetFake;
  Info := NoS5Info;
  Check(WsmKernelPowerAttach(Info, FakeIo, Error), 'Attach із самим reset');
  Check(not WsmKernelPowerRequest(False), 'вимкнення без S5 відмовляє');
  Check(Pos('S5', WsmKernelPowerError) > 0, 'причина - немає шляху S5');
  Check(Fake.Write16Count = 0, 'відмова не писала в PM1a');
  Check(WsmKernelPowerRequest(True), 'перезавантаження з самим reset працює');

  { 7. Лише S5: перезавантаження відмовляє, вимкнення працює. }
  ResetFake;
  Info := S5Info;
  Info.ResetValid := False;
  Info.ResetPort := 0;
  Check(WsmKernelPowerAttach(Info, IoWithout8, Error), 'Attach із самим S5');
  Check(not WsmKernelPowerRequest(True), 'перезавантаження без 8-бітних портів відмовляє');
  Check(Pos('reset', WsmKernelPowerError) > 0, 'причина - немає шляху reset');
  Check(WsmKernelPowerRequest(False), 'вимкнення з самим S5 працює');
  Check(Fake.Write16Count = 1, 'вимкнення зробило один запис');

  { 8. Немає S5 і немає 8-бітних портів: Attach відмовляє. }
  Info := NoS5Info;
  Check(not WsmKernelPowerAttach(Info, IoWithout8, Error),
    'Attach без жодного шляху відмовляє');
  Check(not WsmKernelPowerReady, 'після другої відмови виконавця немає');

  { 9. Відмова драйвера не стає успіхом: PM1a без SCI_EN. }
  ResetFake;
  Fake.Pm1aValue := $0000;
  Check(WsmKernelPowerAttach(S5Info, FakeIo, Error), 'Attach перед відмовою SCI_EN');
  Check(not WsmKernelPowerRequest(False), 'вимкнення без SCI_EN відмовляє');
  Check(Pos('SCI_EN', WsmKernelPowerError) > 0, 'причина - SCI_EN не стоїть');
  Check(Fake.Write16Count = 0, 'відмова SCI_EN не писала в PM1a');

  WriteLn('wsm.kernel_power selftest: ', Checks, ' checks, ', Failures, ' failures');
  if Failures > 0 then
    Halt(1);
  WriteLn('all checks passed');
end.
