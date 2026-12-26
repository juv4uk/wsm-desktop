{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Канонічний JSON як модуль.

  Виділено з програми wsm_canonical_json.pas, щоб перевірка плану
  інсталяції могла рахувати plan_sha256 тим самим способом, що й
  решта інструментів. Поведінка не змінена. }

unit wsm_canonical;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

interface

uses
  SysUtils, Classes, fpjson, jsonparser;

function CanonicalJson(const Text: string): string;

implementation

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
  { Python розрізняє int і float: 1 -> 1, але 1.0 -> 1.0 і 1e3 -> 1000.0.
    Дивимось не на значення, а на те, чи число записане цілим. }
  F := D.AsFloat;
  if (D.JSONType = jtNumber) and (TJSONNumber(D).NumberType = ntInteger) then
    Result := IntToStr(D.AsInt64)
  else
  begin
    Result := FloatToStr(F);
    { Python пише експоненту малими літерами й зі знаком:
      1E300 -> 1e+300, 1E-300 -> 1e-300. }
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

end.
