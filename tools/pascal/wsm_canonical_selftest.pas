{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест CanonicalJson: сталий запис JSON.

  Канон╕чний JSON - це те, що хешують ╕ з чим зв╕ряють квитанц╕╖. Якщо
  два однаков╕ за зм╕стом документи дають р╕зний текст, зв╕рка лама╓ться
  без жодно╖ помилки: хеш╕ просто не зб╕гаються, ╕ н╕хто не розум╕╓
  чому.

  Запуск: wsm-canonical-selftest --selftest }

program wsm_canonical_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, wsm_canonical;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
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
  Check('ключ╕ в╕дсортовано',
    CanonicalJson('{"b":1,"a":2}') = '{"a":2,"b":1}',
    CanonicalJson('{"b":1,"a":2}'));
  Check('порядок у вход╕ не важить',
    CanonicalJson('{"a":2,"b":1}') = CanonicalJson('{"b":1,"a":2}'),
    CanonicalJson('{"a":2,"b":1}'));
  Check('вкладений об''╓кт теж в╕дсортовано',
    CanonicalJson('{"z":{"b":1,"a":2}}') = '{"z":{"a":2,"b":1}}',
    CanonicalJson('{"z":{"b":1,"a":2}}'));
end;

procedure TestWhitespace;
begin
  Check('проб╕ли прибрано',
    CanonicalJson('{ "a" : 1 , "b" : 2 }') = '{"a":1,"b":2}',
    CanonicalJson('{ "a" : 1 , "b" : 2 }'));
  Check('переводи рядк╕в прибрано',
    CanonicalJson('{' + #10 + '  "a": 1' + #10 + '}') = '{"a":1}',
    CanonicalJson('{' + #10 + '  "a": 1' + #10 + '}'));
end;

procedure TestArrays;
begin
  { Порядок у масив╕ - частина значення, його не можна сортувати. }
  Check('порядок масиву збережено',
    CanonicalJson('[3,1,2]') = '[3,1,2]', CanonicalJson('[3,1,2]'));
  Check('порожн╕й масив', CanonicalJson('[]') = '[]', CanonicalJson('[]'));
  Check('порожн╕й об''╓кт', CanonicalJson('{}') = '{}', CanonicalJson('{}'));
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
  { Лапка всередин╕ рядка мусить бути екранована, ╕накше вийде не JSON. }
  Check('лапка екрану╓ться',
    Pos('\"', CanonicalJson('"a\"b"')) > 0, CanonicalJson('"a\"b"'));
  Check('обернений слеш екрану╓ться',
    Pos('\\', CanonicalJson('"a\\b"')) > 0, CanonicalJson('"a\\b"'));
end;

procedure TestStable;
var
  A, B: string;
begin
  { Однаковий за зм╕стом вх╕д да╓ побайтово однаковий вих╕д. }
  A := CanonicalJson('{"b":[1,2],"a":{"y":true,"x":null}}');
  B := CanonicalJson('{ "a" : { "x" : null , "y" : true } , "b" : [ 1 , 2 ] }');
  Check('р╕зний запис - той самий канон╕чний текст', A = B, A + ' / ' + B);
  Check('повторний виклик стаб╕льний', CanonicalJson(A) = A, CanonicalJson(A));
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
  WriteLn(Format('Перев╕рок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('╢ невдач╕');
    Halt(1);
  end;
  WriteLn('ус╕ перев╕рки пройдено');
  Halt(0);
end.
