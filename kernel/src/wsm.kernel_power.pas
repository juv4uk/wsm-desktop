{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Міст між столом і апаратним виконавцем живлення (#1817).

  wsm.power знає, як видати команду S5 або reset, але не знає, звідки взяти
  дані FADT і реальні порти. Цей модуль бере прочитані при старті дані,
  зв'язує порти wsm.power_x86_64, виконує дію і пише маркер WSM-POWER, щоб
  приймання в QEMU бачило саме факт видачі команди, а не намір.

  True від WsmKernelPowerExecute означає "команду видано", а не "машина
  вимкнулась": фізичне вимкнення доводить окреме приймання.
}
unit wsm.kernel_power;

{$mode fpc}{$H+}{$J-}{$CODEPAGE UTF8}

interface

uses
  vy_os, wsm.acpi, wsm.power, wsm.power_x86_64;

{ Прив'язує виконавця до даних FADT і реальних портів. Викликати один раз,
  після того як ядро прочитало ACPI. Повертає False, якщо порти не зв'язались. }
function WsmKernelPowerInit(const Acpi: TWsmAcpiPowerInfo): Boolean;

{ Що ядро справді може виконати. Стіл показує ці дії доступними лише тоді,
  коли тут True. }
function WsmKernelPowerCapability: TOsPowerCapability;

{ Виконавець у формі хука vy_os: стіл кличе його, а не порти напряму. }
function WsmKernelPowerExecute(Action: TOsPowerAction; var Message: string): Boolean;

{ Скільки команд уже видано. Приймання звіряє, що запит дійшов до заліза. }
function WsmKernelPowerRuns: LongInt;

{ Один рядок можливості для журналу завантаження. }
procedure WsmKernelPowerReport;

implementation

uses
  wsm.serial;

var
  Bound: Boolean = False;
  Io: TWsmPowerIo;
  Info: TWsmAcpiPowerInfo;
  Runs: LongInt = 0;

function ActionName(Action: TOsPowerAction): PAnsiChar;
begin
  case Action of
    osPowerShutdown: ActionName := 'shutdown';
    osPowerReboot: ActionName := 'reboot';
  else
    ActionName := 'unknown';
  end;
end;

function WsmKernelPowerInit(const Acpi: TWsmAcpiPowerInfo): Boolean;
begin
  Info := Acpi;
  Bound := WsmPowerX86Bind(Io);
  WsmKernelPowerInit := Bound;
end;

function WsmKernelPowerCapability: TOsPowerCapability;
begin
  { Вимкнення потребує перевіреного S5 з FADT. Перезавантаження має ще й
    запасний шлях через контролер клавіатури, тому йому досить зв'язаних
    портів. }
  WsmKernelPowerCapability.CanShutdown := Bound and Info.ShutdownValid;
  WsmKernelPowerCapability.CanReboot := Bound;
end;

function WsmKernelPowerExecute(Action: TOsPowerAction; var Message: string): Boolean;
var
  Error: TWsmPowerError;
begin
  Message := '';
  if not Bound then
  begin
    Message := 'порти живлення не зв''язані';
    WsmKernelPowerExecute := False;
    Exit;
  end;

  { Маркер «requested» друкуємо до запису в порт: S5 і reset гасять машину
    одразу, і рядок після команди може не встигнути в серіал. }
  Say('WSM-POWER action=');
  Say(ActionName(Action));
  Say(' requested'#10);

  Error := '';
  case Action of
    osPowerShutdown:
      WsmKernelPowerExecute := WsmPowerShutdown(Info, Io, Error);
    osPowerReboot:
      WsmKernelPowerExecute := WsmPowerReboot(Info, Io, Error);
  else
    Error := 'невідома дія живлення';
    WsmKernelPowerExecute := False;
  end;

  if WsmKernelPowerExecute then
  begin
    Inc(Runs);
    Message := 'команду видано';
  end
  else if Error = '' then
    Message := 'виконавець відмовив без причини'
  else
    Message := Error;

  Say('WSM-POWER action=');
  Say(ActionName(Action));
  if WsmKernelPowerExecute then
    Say(' result=ok'#10)
  else
    Say(' result=fail'#10);
end;

function WsmKernelPowerRuns: LongInt;
begin
  WsmKernelPowerRuns := Runs;
end;

procedure WsmKernelPowerReport;
var
  Capability: TOsPowerCapability;
begin
  Capability := WsmKernelPowerCapability;
  Say('WSM-POWER capability');
  if Capability.CanShutdown then
    Say(' shutdown=yes')
  else
    Say(' shutdown=no');
  if Capability.CanReboot then
    Say(' reboot=yes')
  else
    Say(' reboot=no');
  { Причина відмови — щоб журнал завантаження сам казав, чого бракує:
    зв'язаних портів чи перевіреного _S5 у таблицях. }
  if not Capability.CanShutdown then
  begin
    if Bound then
    begin
      Say(' shutdown_reason=no-s5 step=');
      SayDec(Info.FailStep);
      Say(#10);
    end
    else
      Say(' shutdown_reason=no-ports'#10);
  end
  else
    Say(#10);
end;

end.
