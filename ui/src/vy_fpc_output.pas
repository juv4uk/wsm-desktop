{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Малий parser діагностик Free Pascal (#1474).
  Без SysUtils/FCL: придатний до спільного графа UI і freestanding compile witness.
  Підтримує UTF-8 шляхи без перекодування:
    file.pas(12,7) Error: ...
    file.pas(12) Warning: ...
}
unit vy_fpc_output;

{$mode objfpc}{$H+}

interface

type
  TFpcSeverity = (fpcNote, fpcHint, fpcWarning, fpcError, fpcFatal);

  TFpcDiagnostic = record
    Path: string;
    Line: LongInt;
    Column: LongInt;
    Severity: TFpcSeverity;
    MessageText: string;
  end;

function FpcParseDiagnostic(const RawLine: string; out Item: TFpcDiagnostic): Boolean;
function FpcSeverityText(Severity: TFpcSeverity): string;

implementation

function IsDigit(C: Char): Boolean; inline;
begin
  Result := (C >= '0') and (C <= '9');
end;

function TrimAscii(const S: string): string;
var
  A, B: LongInt;
begin
  A := 1;
  B := Length(S);
  while (A <= B) and (S[A] <= ' ') do Inc(A);
  while (B >= A) and (S[B] <= ' ') do Dec(B);
  Result := Copy(S, A, B - A + 1);
end;

function ParseNumber(const S: string; var P: LongInt; out Value: LongInt): Boolean;
var
  N: LongInt;
begin
  Result := False;
  N := 0;
  if (P > Length(S)) or not IsDigit(S[P]) then Exit;
  while (P <= Length(S)) and IsDigit(S[P]) do
  begin
    if N > (High(LongInt) - (Ord(S[P]) - Ord('0'))) div 10 then Exit;
    N := N * 10 + Ord(S[P]) - Ord('0');
    Inc(P);
  end;
  Value := N;
  Result := True;
end;

function SeverityOf(const S: string; out Severity: TFpcSeverity): Boolean;
var
  W: string;
begin
  W := S;
  if W = 'Note' then Severity := fpcNote
  else if W = 'Hint' then Severity := fpcHint
  else if W = 'Warning' then Severity := fpcWarning
  else if W = 'Error' then Severity := fpcError
  else if W = 'Fatal' then Severity := fpcFatal
  else Exit(False);
  Result := True;
end;

function FpcParseDiagnostic(const RawLine: string; out Item: TFpcDiagnostic): Boolean;
var
  S, PathPart, SeverityPart: string;
  OpenPos, ClosePos, P, SeverityStart, ColonPos: LongInt;
  LineNo, ColumnNo: LongInt;
  Severity: TFpcSeverity;
begin
  Item.Path := '';
  Item.Line := 0;
  Item.Column := 0;
  Item.MessageText := '';
  Item.Severity := fpcError;
  Result := False;
  S := TrimAscii(RawLine);
  if S = '' then Exit;

  { Шукаємо саме дужку координат, після якої йде рівень діагностики.
    Не беремо останню ')' у рядку: текст помилки сам може містити дужки. }
  ClosePos := Length(S);
  ColonPos := 0;
  while ClosePos > 0 do
  begin
    if S[ClosePos] = ')' then
    begin
      P := ClosePos + 1;
      while (P <= Length(S)) and (S[P] <= ' ') do Inc(P);
      SeverityStart := P;
      while (P <= Length(S)) and (S[P] > ' ') and (S[P] <> ':') do Inc(P);
      if (P <= Length(S)) and (S[P] = ':') then
      begin
        SeverityPart := Copy(S, SeverityStart, P - SeverityStart);
        if SeverityOf(SeverityPart, Severity) then
        begin
          ColonPos := P;
          Break;
        end;
      end;
    end;
    Dec(ClosePos);
  end;
  if (ClosePos = 0) or (ColonPos = 0) then Exit;

  OpenPos := ClosePos - 1;
  while (OpenPos > 0) and (S[OpenPos] <> '(') do Dec(OpenPos);
  if OpenPos = 0 then Exit;
  PathPart := TrimAscii(Copy(S, 1, OpenPos - 1));
  if PathPart = '' then Exit;

  P := OpenPos + 1;
  if not ParseNumber(S, P, LineNo) then Exit;
  if (P <= ClosePos) and (S[P] = ',') then
  begin
    Inc(P);
    if not ParseNumber(S, P, ColumnNo) then Exit;
  end
  else
    ColumnNo := 1;
  if (P <> ClosePos) or (LineNo < 1) or (ColumnNo < 1) then Exit;

  P := ColonPos + 1;
  while (P <= Length(S)) and (S[P] <= ' ') do Inc(P);
  Item.Path := PathPart;
  Item.Line := LineNo;
  Item.Column := ColumnNo;
  Item.Severity := Severity;
  Item.MessageText := TrimAscii(Copy(S, P, Length(S)));
  Result := True;
end;

function FpcSeverityText(Severity: TFpcSeverity): string;
begin
  case Severity of
    fpcNote: Result := 'Note';
    fpcHint: Result := 'Hint';
    fpcWarning: Result := 'Warning';
    fpcError: Result := 'Error';
    fpcFatal: Result := 'Fatal';
  end;
end;

end.
