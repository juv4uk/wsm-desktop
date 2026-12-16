{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Канонічний JSON: детермінована серіалізація для хешування.

  Відповідник canonical_json із wsm_install/plan.py:
    json.dumps(v, ensure_ascii=False, sort_keys=True, separators=(",", ":"))

  Ключі відсортовані, без пробілів, кирилиця як UTF-8 (не \uXXXX),
  true/false/null малими.

  ВАЖЛИВО: навмисно БЕЗ fpjson. Наш пакет FPC 3.3.1 мінімальний і
  fp-units-fcl у ньому немає, тож розбір і друк — власні, на
  SysUtils і Classes.

  Використання: wsm-canonical-json --selftest }

program wsm_canonical_json;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes;

type
  TJKind = (jkNull, jkBool, jkNum, jkStr, jkArr, jkObj);

  TJVal = class
    Kind: TJKind;
    Bool: Boolean;
    NumText: string;
    Str: string;
    Items: array of TJVal;
    Names: array of string;
    Vals: array of TJVal;
    destructor Destroy; override;
  end;

destructor TJVal.Destroy;
var
  i: LongInt;
begin
  for i := 0 to High(Items) do Items[i].Free;
  for i := 0 to High(Vals) do Vals[i].Free;
  inherited;
end;

function NewVal(K: TJKind): TJVal;
begin
  Result := TJVal.Create;
  Result.Kind := K;
end;

{ --- Розбір --- }

type
  TParser = record
    S: string;
    P: LongInt;
  end;

procedure SkipWs(var T: TParser);
begin
  while (T.P <= Length(T.S)) and (T.S[T.P] in [' ', #9, #10, #13]) do
    Inc(T.P);
end;

function ParseValue(var T: TParser): TJVal; forward;

function ParseString(var T: TParser): string;
var
  C: Char;
  Code: LongInt;
begin
  Result := '';
  Inc(T.P); { відкривна лапка }
  while T.P <= Length(T.S) do
  begin
    C := T.S[T.P];
    if C = '"' then
    begin
      Inc(T.P);
      Exit;
    end;
    if C = '\' then
    begin
      Inc(T.P);
      if T.P > Length(T.S) then Exit;
      C := T.S[T.P];
      case C of
        'n': Result := Result + #10;
        't': Result := Result + #9;
        'r': Result := Result + #13;
        'b': Result := Result + #8;
        'f': Result := Result + #12;
        'u':
          begin
            if T.P + 4 <= Length(T.S) then
            begin
              Code := StrToIntDef('$' + Copy(T.S, T.P + 1, 4), 63);
              Inc(T.P, 4);
              if Code < 128 then
                Result := Result + Chr(Code)
              else if Code < 2048 then
                Result := Result + Chr($C0 or (Code shr 6)) + Chr($80 or (Code and $3F))
              else
                Result := Result + Chr($E0 or (Code shr 12)) +
                  Chr($80 or ((Code shr 6) and $3F)) + Chr($80 or (Code and $3F));
            end;
          end;
      else
        Result := Result + C;
      end;
      Inc(T.P);
    end
    else
    begin
      Result := Result + C;
      Inc(T.P);
    end;
  end;
end;

function ParseValue(var T: TParser): TJVal;
var
  Start, N: LongInt;
  Name: string;
begin
  SkipWs(T);
  if T.P > Length(T.S) then
    Exit(NewVal(jkNull));

  case T.S[T.P] of
    '{':
      begin
        Result := NewVal(jkObj);
        Inc(T.P);
        SkipWs(T);
        if (T.P <= Length(T.S)) and (T.S[T.P] = '}') then
        begin
          Inc(T.P);
          Exit;
        end;
        while True do
        begin
          SkipWs(T);
          Name := ParseString(T);
          SkipWs(T);
          if (T.P <= Length(T.S)) and (T.S[T.P] = ':') then Inc(T.P);
          N := Length(Result.Names);
          SetLength(Result.Names, N + 1);
          SetLength(Result.Vals, N + 1);
          Result.Names[N] := Name;
          Result.Vals[N] := ParseValue(T);
          SkipWs(T);
          if (T.P <= Length(T.S)) and (T.S[T.P] = ',') then Inc(T.P)
          else
          begin
            if (T.P <= Length(T.S)) and (T.S[T.P] = '}') then Inc(T.P);
            Exit;
          end;
        end;
      end;
    '[':
      begin
        Result := NewVal(jkArr);
        Inc(T.P);
        SkipWs(T);
        if (T.P <= Length(T.S)) and (T.S[T.P] = ']') then
        begin
          Inc(T.P);
          Exit;
        end;
        while True do
        begin
          N := Length(Result.Items);
          SetLength(Result.Items, N + 1);
          Result.Items[N] := ParseValue(T);
          SkipWs(T);
          if (T.P <= Length(T.S)) and (T.S[T.P] = ',') then Inc(T.P)
          else
          begin
            if (T.P <= Length(T.S)) and (T.S[T.P] = ']') then Inc(T.P);
            Exit;
          end;
        end;
      end;
    '"': begin Result := NewVal(jkStr); Result.Str := ParseString(T); end;
    't': begin Result := NewVal(jkBool); Result.Bool := True; Inc(T.P, 4); end;
    'f': begin Result := NewVal(jkBool); Result.Bool := False; Inc(T.P, 5); end;
    'n': begin Result := NewVal(jkNull); Inc(T.P, 4); end;
  else
    begin
      Result := NewVal(jkNum);
      Start := T.P;
      while (T.P <= Length(T.S)) and (T.S[T.P] in ['0'..'9', '-', '+', '.', 'e', 'E']) do
        Inc(T.P);
      Result.NumText := Copy(T.S, Start, T.P - Start);
    end;
  end;
end;

{ --- Друк --- }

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

{ Python розрізняє int і float: 1 → 1, але 1.0 → 1.0, 1e3 → 1000.0.
  Оригінальний текст числа зберігаємо, але для дробових/експонентних
  форм відтворюємо те, що дасть json.dumps. }
function NumLikePython(const Txt: string): string;
var
  IsFloat: Boolean;
  i: LongInt;
  F: Double;
begin
  IsFloat := False;
  for i := 1 to Length(Txt) do
    if Txt[i] in ['.', 'e', 'E'] then
    begin
      IsFloat := True;
      Break;
    end;

  if not IsFloat then
    Exit(Txt);

  F := StrToFloatDef(Txt, 0.0);
  Result := FloatToStr(F);
  if (Pos('.', Result) = 0) and (Pos('E', Result) = 0) and
     (Pos('e', Result) = 0) then
    Result := Result + '.0';
end;

function Canonical(V: TJVal): string;
var
  Order: TStringList;
  i, j, N: LongInt;
begin
  if V = nil then
    Exit('null');
  case V.Kind of
    jkNull: Result := 'null';
    jkBool: if V.Bool then Result := 'true' else Result := 'false';
    jkNum: Result := NumLikePython(V.NumText);
    jkStr: Result := EscapeStr(V.Str);
    jkArr:
      begin
        Result := '[';
        for i := 0 to High(V.Items) do
        begin
          if i > 0 then Result := Result + ',';
          Result := Result + Canonical(V.Items[i]);
        end;
        Result := Result + ']';
      end;
    jkObj:
      begin
        { Ключі відсортовані. Порядок зберігаємо в індексному списку. }
        Order := TStringList.Create;
        try
          Order.Sorted := True;
          Order.Duplicates := dupIgnore;
          for i := 0 to High(V.Names) do
            Order.AddObject(V.Names[i], TObject(PtrInt(i)));
          Result := '{';
          for j := 0 to Order.Count - 1 do
          begin
            if j > 0 then Result := Result + ',';
            N := PtrInt(Order.Objects[j]);
            Result := Result + EscapeStr(V.Names[N]) + ':' + Canonical(V.Vals[N]);
          end;
          Result := Result + '}';
        finally
          Order.Free;
        end;
      end;
  end;
end;

function CanonicalJson(const Text: string): string;
var
  T: TParser;
  V: TJVal;
begin
  T.S := Text;
  T.P := 1;
  V := ParseValue(T);
  try
    Result := Canonical(V);
  finally
    V.Free;
  end;
end;

{ --- Самотест: еталони зі справжнього plan.py --- }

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

  CheckEq('порожній об''єкт', CanonicalJson('{}'), '{}');
  CheckEq('ключі відсортовано', CanonicalJson('{"b":1,"a":2}'), '{"a":2,"b":1}');
  CheckEq('кирилиця без екранування', CanonicalJson('{"s":"Я"}'), '{"s":"Я"}');
  CheckEq('масив з null і true',
    CanonicalJson('[1,"два",true,null]'), '[1,"два",true,null]');
  CheckEq('вкладений об''єкт',
    CanonicalJson('{"n":{"z":0,"a":[]}}'), '{"n":{"a":[],"z":0}}');
  CheckEq('пробіли у вході не впливають',
    CanonicalJson('{ "a" : 1 , "b" : [ 2 ] }'), '{"a":1,"b":[2]}');
  CheckEq('дробове лишається дробовим',
    CanonicalJson('{"a":1.5}'), '{"a":1.5}');
  CheckEq('1.0 лишається 1.0',
    CanonicalJson('{"a":1.0}'), '{"a":1.0}');
  CheckEq('експонента стає дробовим',
    CanonicalJson('{"a":1e3}'), '{"a":1000.0}');
  CheckEq('ціле лишається цілим',
    CanonicalJson('{"a":1}'), '{"a":1}');

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
