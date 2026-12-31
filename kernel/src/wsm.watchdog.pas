{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Сторожовий таймер ядра: якщо цикл ядра не оновлює позначку довше за ліміт,
  таймерний переривач бачить це й перезапускає машину замість тиші.

  Тут лише чиста логіка й примітив перезапуску; стан і asm-перевірку тримає
  wsm.kernel_irq, бо саме він володіє лічильником тіків і обробником IRQ0.
  Примітив перезапуску прив'язується ззовні (WsmWatchdogBindReset), щоб
  самотест міг перевірити порт і значення, не торкаючись заліза.
}
unit wsm.watchdog;

{$mode fpc}{$J-}{$CODEPAGE UTF8}

interface

const
  { Скільки тіків PIT (приблизно мілісекунд) цикл ядра може мовчати. }
  WsmWatchdogTimeoutTicks = 5000;

  { Порт і команда перезапуску через i8042: 0xFE пульсує лінією reset. }
  WsmWatchdogResetPort = $64;
  WsmWatchdogResetCommand = $FE;

  WsmWatchdogDeadlineDisarmed = 0;

type
  { Запис байта в порт. У ядрі це out, у самотесті — підставний приймач. }
  TWsmWatchdogWrite8 = procedure(Context: Pointer; Port: Word; Value: Byte); cdecl;

var
  { Куди писати перезапуск. Без прив'язки WsmWatchdogResetMachine відмовляє. }
  WsmWatchdogResetWriter: TWsmWatchdogWrite8 = nil;
  WsmWatchdogResetContext: Pointer = nil;

procedure WsmWatchdogBindReset(Writer: TWsmWatchdogWrite8; Context: Pointer);

{ Наступний дедлайн від поточних тіків. Нуль означає «не озброєний», тому
  озброєння з нульовим лімітом віддає 1: мовчазний таймер — це не таймер. }
function WsmWatchdogNextDeadline(Ticks, TimeoutTicks: QWord): QWord;

{ Чи прострочено. Нульовий дедлайн — ніколи. }
function WsmWatchdogIsExpired(Ticks, Deadline: QWord): Boolean;

{ Перезапуск машини. False — приймач не прив'язаний, нічого не сталося. }
function WsmWatchdogResetMachine: Boolean;

implementation

procedure WsmWatchdogBindReset(Writer: TWsmWatchdogWrite8; Context: Pointer);
begin
  WsmWatchdogResetWriter := Writer;
  WsmWatchdogResetContext := Context;
end;

function WsmWatchdogNextDeadline(Ticks, TimeoutTicks: QWord): QWord;
var
  Limit: QWord;
begin
  Limit := TimeoutTicks;
  if Limit = 0 then
    Limit := 1;
  WsmWatchdogNextDeadline := Ticks + Limit;
  { Нуль — ознака «не озброєний»; переповнення не має її вдавати. }
  if WsmWatchdogNextDeadline = WsmWatchdogDeadlineDisarmed then
    WsmWatchdogNextDeadline := 1;
end;

function WsmWatchdogIsExpired(Ticks, Deadline: QWord): Boolean;
begin
  WsmWatchdogIsExpired := (Deadline <> WsmWatchdogDeadlineDisarmed) and (Ticks >= Deadline);
end;

function WsmWatchdogResetMachine: Boolean;
begin
  WsmWatchdogResetMachine := False;
  if not Assigned(WsmWatchdogResetWriter) then
    Exit;
  WsmWatchdogResetWriter(WsmWatchdogResetContext,
    WsmWatchdogResetPort, WsmWatchdogResetCommand);
  WsmWatchdogResetMachine := True;
end;

end.
