{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Канон╕чний JSON: детерм╕нована сер╕ал╕зац╕я для хешування.

  В╕дпов╕дник canonical_json ╕з wsm_install/plan.py:
    json.dumps(v, ensure_ascii=False, sort_keys=True, separators=(",", ":"))

  Тобто: ключ╕ в╕дсортован╕, без проб╕л╕в, кирилиця йде як UTF-8
  (а не \uXXXX), true/false/null малими л╕терами.

  Нав╕що: однаковий вх╕д мусить дати однаковий рядок, ╕накше хеш╕
  плану ╕нсталяц╕╖ роз╕йдуться м╕ж Python ╕ FPC.

  Використання: wsm-canonical-json --selftest }

program wsm_canonical_json;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, wsm_canonical;

{ --- Самотест: еталони з Python --- }

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure CheckEq(const Name, Got, Want: string);
begin
  Inc(Checks);
  if Got = Want then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    WriteLn('        отримано: ', Got);
    WriteLn('        оч╕кувано: ', Want);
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

  { Значення нижче отриман╕ запуском справжнього plan.py:
      json.dumps(v, ensure_ascii=False, sort_keys=True, separators=(",", ":")) }
  CheckEq('порожн╕й об''╓кт', CanonicalJson('{}'), '{}');
  CheckEq('ключ╕ в╕дсортовано', CanonicalJson('{"b":1,"a":2}'), '{"a":2,"b":1}');
  CheckEq('кирилиця без екранування', CanonicalJson('{"s":"Я"}'), '{"s":"Я"}');
  CheckEq('масив з null ╕ true',
    CanonicalJson('[1,"два",true,null]'), '[1,"два",true,null]');
  CheckEq('вкладений об''╓кт',
    CanonicalJson('{"n":{"z":0,"a":[]}}'), '{"n":{"a":[],"z":0}}');
  CheckEq('ц╕ле лиша╓ться ц╕лим', CanonicalJson('{"a":1}'), '{"a":1}');
  CheckEq('1.0 лиша╓ться 1.0', CanonicalJson('{"a":1.0}'), '{"a":1.0}');
  CheckEq('експонента ста╓ дробовим', CanonicalJson('{"a":1e3}'), '{"a":1000.0}');
  CheckEq('звичайне дробове', CanonicalJson('{"a":1.5}'), '{"a":1.5}');
  CheckEq('0.1', CanonicalJson('{"a":0.1}'), '{"a":0.1}');
  CheckEq('велике 1e300', CanonicalJson('{"a":1e300}'), '{"a":1e+300}');
  CheckEq('мале 1e-300', CanonicalJson('{"a":1e-300}'), '{"a":1e-300}');

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
