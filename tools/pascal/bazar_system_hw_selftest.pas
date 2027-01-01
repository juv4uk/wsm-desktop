{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест заліза в декларації: заявлений рівень проти підтвердженого класу. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program bazar_system_hw_selftest;

uses
  SysUtils, bazar_system_hw;

const
  V1 = 'sse2 lm';
  V2 = V1 + ' cx16 lahf_lm popcnt pni ssse3 sse4_1 sse4_2';
  V3 = V2 + ' avx avx2 bmi1 bmi2 f16c fma abm movbe xsave';

var
  Checks, Failures: LongInt;
  Confirmed: Byte;
  MemMib: LongInt;
  ErrorText: string;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if Condition then
    WriteLn('PASS: ', Name)
  else
  begin
    Inc(Failures);
    WriteLn(StdErr, 'FAIL: ', Name);
  end;
end;

function Block(const Flags: string): string;
begin
  Block := 'processor'#9': 0' + #10 + 'vendor_id'#9': GenuineIntel' + #10 +
    'flags'#9#9': ' + Flags + #10#10;
end;

begin
  Checks := 0;
  Failures := 0;

  Check('ціль v2 на машині v3 приймається',
    BazarSystemHwCheck(2, Block(V3), Confirmed, ErrorText) and
    (Confirmed = 3));
  Check('ціль v3 на машині v3 приймається',
    BazarSystemHwCheck(3, Block(V3), Confirmed, ErrorText) and
    (Confirmed = 3));
  Check('ціль v4 на машині v3 відхиляється',
    not BazarSystemHwCheck(4, Block(V3), Confirmed, ErrorText));
  Check('ціль v2 на машині v1 відхиляється',
    not BazarSystemHwCheck(2, Block(V1), Confirmed, ErrorText) and
    (Confirmed = 1));
  Check('рівень 0 відхиляється',
    not BazarSystemHwCheck(0, Block(V3), Confirmed, ErrorText));
  Check('рівень 5 відхиляється',
    not BazarSystemHwCheck(5, Block(V3), Confirmed, ErrorText));
  Check('порожній cpuinfo - клас не підтверджено',
    not BazarSystemHwCheck(1, '', Confirmed, ErrorText));
  Check('без lm - клас не підтверджено',
    not BazarSystemHwCheck(1, Block('sse2'), Confirmed, ErrorText) and
    (Confirmed = 0));

  Check('MemTotal із meminfo читається',
    BazarSystemMemTotal('MemTotal:       16384000 kB' + #10 + 'MemFree: 1 kB' +
      #10, MemMib, ErrorText) and (MemMib = 16000));
  Check('пам''яті машини досить',
    BazarSystemMemCheck(8192, 'MemTotal:       16384000 kB' + #10, MemMib,
      ErrorText) and (MemMib = 16000));
  Check('пам''яті машини мало',
    not BazarSystemMemCheck(32768, 'MemTotal:       16384000 kB' + #10, MemMib,
      ErrorText));
  Check('meminfo без MemTotal - відмова',
    not BazarSystemMemCheck(1024, 'MemFree: 1 kB' + #10, MemMib, ErrorText));

  if Failures > 0 then
  begin
    WriteLn(StdErr, 'bazar-system-hw-selftest: FAIL, ', Failures, ' of ',
      Checks);
    Halt(1);
  end;
  WriteLn('bazar-system-hw-selftest: PASS, ', Checks, ' checks');
end.
