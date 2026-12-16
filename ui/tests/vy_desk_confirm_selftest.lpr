{ Самотест підтвердження небезпечної дії (задача #1817). }
program desk_confirm_selftest;
{$mode objfpc}{$H+}
uses cwstring, SysUtils, vy_actions, vy_actions_system, vy_app, vy_wm, vy_desk_app;
var Failures: LongInt;
procedure Check(const N: string; Got, Want: LongInt);
begin
  if Got <> Want then begin WriteLn('FAIL: ', N, ': ', Got, ' <> ', Want); Inc(Failures); end
  else WriteLn('PASS: ', N);
end;
begin
  Failures := 0;
  Check('нічого не просили', Ord(DeskConfirmStep(-1, -1)), Ord(dcNone));
  Check('перший раз — питати', Ord(DeskConfirmStep(-1, 0)), Ord(dcNeedsConfirm));
  Check('та сама дія вдруге — виконувати', Ord(DeskConfirmStep(0, 0)), Ord(dcReady));
  Check('інша дія — знову питати', Ord(DeskConfirmStep(0, 1)), Ord(dcNeedsConfirm));
  Check('після підтвердження інша — питати', Ord(DeskConfirmStep(1, 0)), Ord(dcNeedsConfirm));
  Check('негативний запит — нічого', Ord(DeskConfirmStep(0, -1)), Ord(dcNone));
  if Failures > 0 then begin WriteLn('збоїв: ', Failures); Halt(1); end;
  WriteLn('desk_confirm: усі перевірки пройдено');
end.
