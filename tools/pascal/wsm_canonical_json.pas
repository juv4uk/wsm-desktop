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
begin
  { Цілі друкуємо без коми й без .0 — так само, як Python. }
  F := D.AsFloat;
  if (F = Int(F)) and (Abs(F) < 1e15) then
    Result := IntToStr(D.AsInt64)
  else
    Result := FloatToStr(F);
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

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
