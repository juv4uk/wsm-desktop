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

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, fpjson, jsonparser;

function EscapeStr(const S: string): string;
var
  i: LongInt;
  C: Char;
begin
  Result := '"';
  for i := 1 to Length(S) do
  begin
    C := S[i];
    case C of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      #8: Result := Result + '\b';
      #9: Result := Result + '\t';
      #10: Result := Result + '\n';
      #12: Result := Result + '\f';
      #13: Result := Result + '\r';
    else
      if Ord(C) < 32 then
        Result := Result + '\u' + LowerCase(IntToHex(Ord(C), 4))
      else
        Result := Result + C;
    end;
  end;
  Result := Result + '"';
end;

function NumberText(D: TJSONData): string;
var
  F: Double;
  EPos: LongInt;
begin
  { Python розрізняє int і float: 1 → 1, але 1.0 → 1.0 і 1e3 → 1000.0.
    Дивимось не на значення, а на те, чи число записане цілим. }
  F := D.AsFloat;
  if (D is TJSONNumber) and (TJSONNumber(D).NumberType = ntInteger) then
    Result := IntToStr(D.AsInt64)
  else
  begin
    Result := FloatToStr(F);
    { Python пише експоненту малими літерами й зі знаком:
      1E300 → 1e+300, 1E-300 → 1e-300. }
    if Pos('E', Result) > 0 then
    begin
      Result[Pos('E', Result)] := 'e';
      EPos := Pos('e', Result);
      if (EPos > 0) and (EPos < Length(Result)) and
         (Result[EPos + 1] <> '+') and (Result[EPos + 1] <> '-') then
        Insert('+', Result, EPos + 1);
    end;
    if (Pos('.', Result) = 0) and (Pos('e', Result) = 0) then
      Result := Result + '.0';
  end;
end;

function Canonical(D: TJSONData): string;
var
  A: TJSONArray;
  O: TJSONObject;
  Names: TStringList;
  i: LongInt;
begin
  if D = nil then
    Exit('null');
  case D.JSONType of
    jtNull: Result := 'null';
    jtBoolean:
      if D.AsBoolean then Result := 'true' else Result := 'false';
    jtNumber: Result := NumberText(D);
    jtString: Result := EscapeStr(D.AsString);
    jtArray:
      begin
        A := TJSONArray(D);
        Result := '[';
        for i := 0 to A.Count - 1 do
        begin
          if i > 0 then Result := Result + ',';
          Result := Result + Canonical(A.Items[i]);
        end;
        Result := Result + ']';
      end;
    jtObject:
      begin
        O := TJSONObject(D);
        Names := TStringList.Create;
        try
          Names.Sorted := True;
          for i := 0 to O.Count - 1 do
            Names.Add(O.Names[i]);
          Result := '{';
          for i := 0 to Names.Count - 1 do
          begin
            if i > 0 then Result := Result + ',';
            Result := Result + EscapeStr(Names[i]) + ':' +
              Canonical(O.Find(Names[i]));
          end;
          Result := Result + '}';
        finally
          Names.Free;
        end;
      end;
  else
    Result := 'null';
  end;
end;

function CanonicalJson(const Text: string): string;
var
  D: TJSONData;
begin
  D := GetJSON(Text);
  try
    Result := Canonical(D);
  finally
    D.Free;
  end;
end;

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
