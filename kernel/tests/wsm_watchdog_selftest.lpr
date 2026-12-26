{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест wsm.watchdog: логіка дедлайну й примітив перезапуску.
  Заліза не торкається — запис у порт іде в підставний приймач. }
program wsm_watchdog_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, wsm.watchdog;

var
  Checks: LongInt;
  Failures: LongInt;
  SeenPort: LongInt;
  SeenValue: LongInt;
  SeenContext: Pointer;

procedure Check(const Cond: Boolean; const What: string);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

procedure FakeWriter(Context: Pointer; Port: Word; Value: Byte); cdecl;
begin
  SeenContext := Context;
  SeenPort := Port;
  SeenValue := Value;
end;

var
  Marker: LongInt;
  Deadline: QWord;

begin
  Checks := 0;
  Failures := 0;

  { 1. Дедлайн рахується від поточних тіків. }
  Check(WsmWatchdogNextDeadline(100, 5000) = 5100, 'deadline is ticks plus timeout');
  Check(WsmWatchdogNextDeadline(0, 1) = 1, 'deadline at the very start is one');
  Check(WsmWatchdogNextDeadline(7, 0) = 8, 'zero timeout still arms the timer');
  Check(WsmWatchdogNextDeadline(7, 0) <> WsmWatchdogDeadlineDisarmed,
    'zero timeout never disarms');

  { 2. Переповнення не має вдавати «не озброєний». }
  Deadline := WsmWatchdogNextDeadline(High(QWord) - 5, 100);
  Check(Deadline <> WsmWatchdogDeadlineDisarmed,
    'overflowing deadline stays armed');
  Deadline := WsmWatchdogNextDeadline(High(QWord) - 4, 4);
  Check(Deadline <> WsmWatchdogDeadlineDisarmed,
    'deadline landing exactly on zero stays armed');

  { 3. Прострочення: рівно на дедлайні вже прострочено. }
  Check(not WsmWatchdogIsExpired(0, WsmWatchdogDeadlineDisarmed),
    'disarmed timer never expires');
  Check(not WsmWatchdogIsExpired(5099, 5100), 'one tick before the deadline is fine');
  Check(WsmWatchdogIsExpired(5100, 5100), 'the deadline tick itself expires');
  Check(WsmWatchdogIsExpired(99999, 5100), 'far past the deadline expires');

  { 4. Оновлення позначки відсуває дедлайн. }
  Deadline := WsmWatchdogNextDeadline(1000, 5000);
  Check(Deadline = 6000, 'first deadline');
  Check(not WsmWatchdogIsExpired(5500, Deadline), 'kicked timer has not expired');
  Deadline := WsmWatchdogNextDeadline(5500, 5000);
  Check(Deadline = 10500, 'kick moves the deadline forward');
  Check(not WsmWatchdogIsExpired(6000, Deadline), 'old deadline no longer counts');

  { 5. Перезапуск без прив'язки нічого не робить і каже про це. }
  WsmWatchdogBindReset(nil, nil);
  SeenPort := -1;
  SeenValue := -1;
  Check(not WsmWatchdogResetMachine, 'unbound reset reports failure');
  Check((SeenPort = -1) and (SeenValue = -1), 'unbound reset writes nothing');

  { 6. Прив'язаний приймач дістає рівно пульс i8042. }
  Marker := 4242;
  WsmWatchdogBindReset(@FakeWriter, @Marker);
  Check(WsmWatchdogResetMachine, 'bound reset reports success');
  Check(SeenPort = WsmWatchdogResetPort, 'reset goes to the i8042 command port');
  Check(SeenValue = WsmWatchdogResetCommand, 'reset sends the pulse command');
  Check(SeenContext = @Marker, 'reset passes the bound context through');

  { 7. Тайм-аут за замовчуванням не безкінечний. }
  Check(WsmWatchdogTimeoutTicks > 0, 'default timeout is positive');
  Check(WsmWatchdogTimeoutTicks >= 1000,
    'default timeout is at least a second of PIT ticks');

  WriteLn('WSM_WATCHDOG_SELFTEST checks=', Checks, ' failures=', Failures);
  if Failures = 0 then
  begin
    WriteLn('WSM_WATCHDOG_SELFTEST=PASS');
    Halt(0);
  end;
  WriteLn('WSM_WATCHDOG_SELFTEST=FAIL');
  Halt(1);
end.
