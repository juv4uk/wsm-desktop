{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест wsm.time: календар, київський пояс, хід за тактами. }
program wsm_time_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, DateUtils, wsm.time;

var
  Failures: LongInt = 0;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function Civil(Y, Mo, D, H, Mi, S: LongInt): TWsmCivil;
begin
  Result.Year := Y; Result.Month := Mo; Result.Day := D;
  Result.Hour := H; Result.Min := Mi; Result.Sec := S;
end;

var
  T: Int64;
  C: TWsmCivil;
  Off: LongInt;
begin
  Check(not WsmTimeLocal(0, C, Off), 'до старту час невідомий');
  Check(WsmCivilToUnix(Civil(1970, 1, 1, 0, 0, 0)) = 0, 'початок відліку');

  { Звіряємо з DateUtils на кожному дні з годиною, що плаває. }
  T := 0;
  while T < Int64(200) * 365 * 86400 do
  begin
    WsmUnixToCivil(T, C);
    if (WsmCivilToUnix(C) <> T) or
       (DateTimeToUnix(EncodeDateTime(C.Year, C.Month, C.Day, C.Hour, C.Min, C.Sec, 0)) <> T) then
    begin
      Check(False, 'календар розходиться на ' + IntToStr(T));
      Break;
    end;
    Inc(T, 86400 + 3607);
  end;

  { 2026: літній час з 29 березня 01:00 UTC до 25 жовтня 01:00 UTC. }
  T := WsmCivilToUnix(Civil(2026, 3, 29, 1, 0, 0));
  Check(WsmKyivOffsetMin(T - 1) = 120, 'за секунду до весняного переходу');
  Check(WsmKyivOffsetMin(T) = 180, 'весняний перехід');
  T := WsmCivilToUnix(Civil(2026, 10, 25, 1, 0, 0));
  Check(WsmKyivOffsetMin(T - 1) = 180, 'за секунду до осіннього переходу');
  Check(WsmKyivOffsetMin(T) = 120, 'осінній перехід');

  { T - мить осіннього переходу: до неї літо, від неї зима. }
  WsmTimeSetZone(0, True);
  Check((WsmZoneOffsetMin(T - 1) = 60) and (WsmZoneOffsetMin(T) = 0), 'Лондон із літнім часом');
  WsmTimeSetZone(330, False);
  Check((WsmZoneOffsetMin(T - 1) = 330) and (WsmZoneOffsetMin(T) = 330), 'пояс без літнього часу');
  WsmTimeSetZone(120, True);

  Check(WsmTicksToMs(1193182) = 1193000, 'такт PIT коротший за мілісекунду');

  { Годинник плати в місцевому зимовому часі. }
  WsmTimeStart(Civil(2026, 12, 31, 23, 59, 30), True, 5000);
  Check(WsmTimeUtc(5000) = WsmCivilToUnix(Civil(2026, 12, 31, 21, 59, 30)), 'місцевий -> UTC');
  Check(WsmTimeLocal(5000 + 31010, C, Off) and (C.Year = 2027) and (C.Month = 1) and
    (C.Day = 1) and (C.Hour = 0) and (C.Min = 0) and (Off = 120), 'перехід через Новий рік');

  { Годинник плати в UTC, влітку показ на три години попереду. }
  WsmTimeStart(Civil(2026, 7, 1, 12, 0, 0), False, 0);
  Check(WsmTimeLocal(0, C, Off) and (C.Hour = 15) and (Off = 180), 'UTC -> київський літній');

  WriteLn('wsm.time selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
