{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест CanonicalJson: сталий запис JSON.

  Канонічний JSON - це те, що хешують і з чим звіряють квитанції. Якщо
  два однакові за змістом документи дають різний текст, звірка ламається
  без жодної помилки: хеші просто не збігаються, і ніхто не розуміє
  чому.

  Запуск: wsm-canonical-selftest --selftest }

program wsm_canonical_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, wsm_canonical, cwstring;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

procedure TestKeyOrder;
begin
  Check('ключі відсортовано',
    CanonicalJson('{"b":1,"a":2}') = '{"a":2,"b":1}',
    CanonicalJson('{"b":1,"a":2}'));
  Check('порядок у вході не важить',
    CanonicalJson('{"a":2,"b":1}') = CanonicalJson('{"b":1,"a":2}'),
    CanonicalJson('{"a":2,"b":1}'));
  Check('вкладений об''єкт теж відсортовано',
    CanonicalJson('{"z":{"b":1,"a":2}}') = '{"z":{"a":2,"b":1}}',
    CanonicalJson('{"z":{"b":1,"a":2}}'));
end;

procedure TestWhitespace;
begin
  Check('пробіли прибрано',
    CanonicalJson('{ "a" : 1 , "b" : 2 }') = '{"a":1,"b":2}',
    CanonicalJson('{ "a" : 1 , "b" : 2 }'));
  Check('переводи рядків прибрано',
    CanonicalJson('{' + #10 + '  "a": 1' + #10 + '}') = '{"a":1}',
    CanonicalJson('{' + #10 + '  "a": 1' + #10 + '}'));
end;

procedure TestArrays;
begin
  { Порядок у масиві - частина значення, його не можна сортувати. }
  Check('порядок масиву збережено',
    CanonicalJson('[3,1,2]') = '[3,1,2]', CanonicalJson('[3,1,2]'));
  Check('порожній масив', CanonicalJson('[]') = '[]', CanonicalJson('[]'));
  Check('порожній об''єкт', CanonicalJson('{}') = '{}', CanonicalJson('{}'));
end;

procedure TestScalars;
begin
  Check('null', CanonicalJson('null') = 'null', CanonicalJson('null'));
  Check('true', CanonicalJson('true') = 'true', CanonicalJson('true'));
  Check('false', CanonicalJson('false') = 'false', CanonicalJson('false'));
  Check('рядок', CanonicalJson('"abc"') = '"abc"', CanonicalJson('"abc"'));
end;

procedure TestEscaping;
begin
  { Лапка всередині рядка мусить бути екранована, інакше вийде не JSON. }
  Check('лапка екранується',
    Pos('\"', CanonicalJson('"a\"b"')) > 0, CanonicalJson('"a\"b"'));
  Check('обернений слеш екранується',
    Pos('\\', CanonicalJson('"a\\b"')) > 0, CanonicalJson('"a\\b"'));
end;

procedure TestStable;
var
  A, B: string;
begin
  { Однаковий за змістом вхід дає побайтово однаковий вихід. }
  A := CanonicalJson('{"b":[1,2],"a":{"y":true,"x":null}}');
  B := CanonicalJson('{ "a" : { "x" : null , "y" : true } , "b" : [ 1 , 2 ] }');
  Check('різний запис - той самий канонічний текст', A = B, A + ' / ' + B);
  Check('повторний виклик стабільний', CanonicalJson(A) = A, CanonicalJson(A));
end;

begin
  WriteLn('wsm_canonical: самотест CanonicalJson');
  TestKeyOrder;
  TestWhitespace;
  TestArrays;
  TestScalars;
  TestEscaping;
  TestStable;
  WriteLn;
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('Є невдачі');
    Halt(1);
  end;
  WriteLn('усі перевірки пройдено');
  Halt(0);
end.
