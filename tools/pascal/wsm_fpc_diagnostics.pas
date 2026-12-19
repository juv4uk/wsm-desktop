{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ���¦� ������ FPC: ����� ���Ц������ -> ���������� � �����.

  �����, ��ϧ ���������: ��Ϥ�æ� wsm_pascal_ua �ͦ� ����������
  ���������� ������� � FPC-��� � ��� PositionMap ��� ����������
  צ����������, ��� Φ�� �� ������ ��צ� fpc, ��� �� צ����������
  �����������.

  ��� ������ �� ަ��� GUI � �� �������� ���Ц�����: צ� ���� �����
  �����, �˦ ��� ��� ����������.

  �������, �˦ ����ͦ���:
    path(line,col) Error: �����
    path(line,col) Fatal: �����
    path(line) Warning: �����
    Fatal: �����                     (��� ����æ�)
  ���� ���� ���� ���������� - �������� � �������, �� � ̦������. }

unit wsm_fpc_diagnostics;

{$mode objfpc}{$H+}


interface

uses
  SysUtils;

type
  TDiagKind = (dkError, dkFatal, dkWarning, dkNote, dkHint, dkUnknown);

  TFpcDiag = record
    FileName: RawByteString;
    Line: LongInt;      { 0 - ����æ� ����� }
    Column: LongInt;    { 0 - ������� ����� }
    Kind: TDiagKind;
    Message: RawByteString;
  end;

{ �������� ���� ����� ������. False - ����� �� � Ħ����������
  (���������, ~Free Pascal Compiler version ...~ ��� �����Φ�). }
function ParseFpcLine(const S: RawByteString; out D: TFpcDiag): Boolean;

function KindName(K: TDiagKind): RawByteString;

{ �������� ���� (1-based) � �����̦ -> ����� � �������� (1-based).
  ���Ҧ���, ��� Ц��� ���������� צ���������� ����æ� ��������
  ����Φ ���������� �� �����, � �� �������������. }
procedure OffsetToLineColumn(const Source: RawByteString;
  Offset: SizeInt; out Line, Column: LongInt);

implementation

function KindName(K: TDiagKind): RawByteString;
begin
  case K of
    dkError: Result := 'Error';
    dkFatal: Result := 'Fatal';
    dkWarning: Result := 'Warning';
    dkNote: Result := 'Note';
    dkHint: Result := 'Hint';
    else Result := 'Unknown';
  end;
end;

procedure OffsetToLineColumn(const Source: RawByteString;
  Offset: SizeInt; out Line, Column: LongInt);
var
  I: SizeInt;
begin
  Line := 1;
  Column := 1;
  if Offset < 1 then Exit;
  if Offset > Length(Source) + 1 then Offset := Length(Source) + 1;
  for I := 1 to Offset - 1 do
  begin
    if Source[I] = #10 then
    begin
      Inc(Line);
      Column := 1;
    end
    else
      Inc(Column);
  end;
end;

function StartsWithWord(const S, W: RawByteString; P: SizeInt): Boolean;
begin
  Result := (P >= 1) and (P + Length(W) - 1 <= Length(S)) and
            (Copy(S, P, Length(W)) = W);
end;

function ParseFpcLine(const S: RawByteString; out D: TFpcDiag): Boolean;
var
  P, Q, I: SizeInt;
  Num: RawByteString;
  Kinds: array[0..4] of RawByteString;
  K: LongInt;
begin
  D.FileName := '';
  D.Line := 0;
  D.Column := 0;
  D.Kind := dkUnknown;
  D.Message := '';
  Result := False;
  if S = '' then Exit;

  Kinds[0] := 'Fatal: ';
  Kinds[1] := 'Error: ';
  Kinds[2] := 'Warning: ';
  Kinds[3] := 'Note: ';
  Kinds[4] := 'Hint: ';

  { ������� ��� ����æ�: ����� ����������� � ���� Ħ���������. }
  for K := 0 to 4 do
    if StartsWithWord(S, Kinds[K], 1) then
    begin
      case K of
        0: D.Kind := dkFatal;
        1: D.Kind := dkError;
        2: D.Kind := dkWarning;
        3: D.Kind := dkNote;
        4: D.Kind := dkHint;
      end;
      D.Message := Copy(S, Length(Kinds[K]) + 1, MaxInt);
      Exit(True);
    end;

  { ������� � ����æ��: ������� ~(�����~ Ц��� ���Φ �����. }
  P := Pos('(', S);
  if P < 2 then Exit;
  D.FileName := Copy(S, 1, P - 1);

  { Ц��� ~(~ ��� ��� ����� }
  Q := P + 1;
  Num := '';
  while (Q <= Length(S)) and (S[Q] in ['0'..'9']) do
  begin
    Num := Num + S[Q];
    Inc(Q);
  end;
  if Num = '' then Exit;
  D.Line := StrToIntDef(Num, 0);

  if (Q <= Length(S)) and (S[Q] = ',') then
  begin
    Inc(Q);
    Num := '';
    while (Q <= Length(S)) and (S[Q] in ['0'..'9']) do
    begin
      Num := Num + S[Q];
      Inc(Q);
    end;
    D.Column := StrToIntDef(Num, 0);
  end;

  if (Q > Length(S)) or (S[Q] <> ')') then Exit;

  Inc(Q);
  while (Q <= Length(S)) and (S[Q] = ' ') do Inc(Q);

  for K := 0 to 4 do
    if StartsWithWord(S, Kinds[K], Q) then
    begin
      case K of
        0: D.Kind := dkFatal;
        1: D.Kind := dkError;
        2: D.Kind := dkWarning;
        3: D.Kind := dkNote;
        4: D.Kind := dkHint;
      end;
      D.Message := Copy(S, Q + Length(Kinds[K]), MaxInt);
      Exit(True);
    end;

  { ����æ� �, ���� ����� - ��� ���� �������. }
  D.Message := Copy(S, Q, MaxInt);
  Result := True;
end;

end.
