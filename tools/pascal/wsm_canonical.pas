{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Канонічний JSON як модуль.

  Виділено з програми wsm_canonical_json.pas, щоб перевірка плану
  інсталяції могла рахувати plan_sha256 тим самим способом, що й
  решта інструментів. Поведінка не змінена. }

unit wsm_canonical;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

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
  EscapeStr := '"';
  for i := 1 to Length(S) do
  begin
    C := S[i];
    case C of
      '"': EscapeStr := EscapeStr + '\"';
      '\': EscapeStr := EscapeStr + '\\';
      #8: EscapeStr := EscapeStr + '\b';
      #9: EscapeStr := EscapeStr + '\t';
      #10: EscapeStr := EscapeStr + '\n';
      #12: EscapeStr := EscapeStr + '\f';
      #13: EscapeStr := EscapeStr + '\r';
    else
      if Ord(C) < 32 then
        EscapeStr := EscapeStr + '\u' + LowerCase(IntToHex(Ord(C), 4))
      else
        EscapeStr := EscapeStr + C;
    end;
  end;
  EscapeStr := EscapeStr + '"';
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
    NumberText := IntToStr(D.AsInt64)
  else
  begin
    NumberText := FloatToStr(F);
    { Python пише експоненту малими літерами й зі знаком:
      1E300 -> 1e+300, 1E-300 -> 1e-300. }
    if Pos('E', NumberText) > 0 then
    begin
      NumberText[Pos('E', NumberText)] := 'e';
      EPos := Pos('e', NumberText);
      if (EPos > 0) and (EPos < Length(NumberText)) and
         (NumberText[EPos + 1] <> '+') and (NumberText[EPos + 1] <> '-') then
        Insert('+', NumberText, EPos + 1);
    end;
    if (Pos('.', NumberText) = 0) and (Pos('e', NumberText) = 0) then
      NumberText := NumberText + '.0';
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
    begin Canonical := 'null'; Exit; end;
  case D.JSONType of
    jtNull: Canonical := 'null';
    jtBoolean:
      if D.AsBoolean then Canonical := 'true' else Canonical := 'false';
    jtNumber: Canonical := NumberText(D);
    jtString: Canonical := EscapeStr(D.AsString);
    jtArray:
      begin
        A := TJSONArray(D);
        Canonical := '[';
        for i := 0 to A.Count - 1 do
        begin
          if i > 0 then Canonical := Canonical + ',';
          Canonical := Canonical + Canonical(A.Items[i]);
        end;
        Canonical := Canonical + ']';
      end;
    jtObject:
      begin
        O := TJSONObject(D);
        Names := TStringList.Create;
          Names.Sorted := True;
          for i := 0 to O.Count - 1 do
            Names.Add(O.Names[i]);
          Canonical := '{';
          for i := 0 to Names.Count - 1 do
          begin
            if i > 0 then Canonical := Canonical + ',';
            Canonical := Canonical + EscapeStr(Names[i]) + ':' +
              Canonical(O.Find(Names[i]));
          end;
          Canonical := Canonical + '}';
        Names.Free;
      end;
  else
    Canonical := 'null';
  end;
end;

function CanonicalJson(const Text: string): string;
var
  D: TJSONData;
begin
  D := GetJSON(Text);
    CanonicalJson := Canonical(D);
  D.Free;
end;

end.
