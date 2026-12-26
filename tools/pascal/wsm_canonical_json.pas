{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Канонічний JSON: детермінована серіалізація для хешування.

  Відповідник canonical_json із wsm_install/plan.py:
    json.dumps(v, ensure_ascii=False, sort_keys=True, separators=(",", ":"))

  Тобто: ключі відсортовані, без пробілів, кирилиця йде як UTF-8
  (а не \uXXXX), true/false/null малими літерами.

  Навіщо: однаковий вхід мусить дати однаковий рядок, інакше хеші
  плану інсталяції розійдуться між Python і FPC.

  Використання: wsm-canonical-json --selftest }

program wsm_canonical_json;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, wsm_canonical, cwstring;

{ --- Самотест: еталони з Python --- }

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure CheckEq(const Name, Got, Want: string);
begin
  Inc(Checks);
  if Got = Want then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    WriteLn('        отримано: ', Got);
    WriteLn('        очікувано: ', Want);
    Inc(Failures);
  end;
end;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: wsm-canonical-json --selftest');
    Halt(2);
  end;

  WriteLn('== Еталони Python canonical_json ==');

  { Значення нижче отримані запуском справжнього plan.py:
      json.dumps(v, ensure_ascii=False, sort_keys=True, separators=(",", ":")) }
  CheckEq('порожній об''єкт', CanonicalJson('{}'), '{}');
  CheckEq('ключі відсортовано', CanonicalJson('{"b":1,"a":2}'), '{"a":2,"b":1}');
  CheckEq('кирилиця без екранування', CanonicalJson('{"s":"Я"}'), '{"s":"Я"}');
  CheckEq('масив з null і true',
    CanonicalJson('[1,"два",true,null]'), '[1,"два",true,null]');
  CheckEq('вкладений об''єкт',
    CanonicalJson('{"n":{"z":0,"a":[]}}'), '{"n":{"a":[],"z":0}}');
  CheckEq('ціле лишається цілим', CanonicalJson('{"a":1}'), '{"a":1}');
  CheckEq('1.0 лишається 1.0', CanonicalJson('{"a":1.0}'), '{"a":1.0}');
  CheckEq('експонента стає дробовим', CanonicalJson('{"a":1e3}'), '{"a":1000.0}');
  CheckEq('звичайне дробове', CanonicalJson('{"a":1.5}'), '{"a":1.5}');
  CheckEq('0.1', CanonicalJson('{"a":0.1}'), '{"a":0.1}');
  CheckEq('велике 1e300', CanonicalJson('{"a":1e300}'), '{"a":1e+300}');
  CheckEq('мале 1e-300', CanonicalJson('{"a":1e-300}'), '{"a":1e-300}');

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
