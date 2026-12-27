{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Розбір виводу FPC: рядок компілятора -> координати й текст.

  Ланка, якої бракувало: проєкція wsm_pascal_ua вміє перекласти
  українське джерело в FPC-код і має PositionMap для зворотного
  відображення, але ніщо не читало вивід fpc, щоб це відображення
  застосувати.

  Цей модуль не чіпає GUI й не викликає компілятор: він лише читає
  рядки, які той уже надрукував.

  Формати, які розуміємо:
    path(line,col) Error: текст
    path(line,col) Fatal: текст
    path(line) Warning: текст
    Fatal: текст                     (без позиції)
  Шлях може бути кириличним - працюємо з байтами, не з літерами. }

unit wsm_fpc_diagnostics;

{$mode fpc}{$H+}{$CODEPAGE UTF8}


interface

uses
  SysUtils;

type
  TDiagKind = (dkError, dkFatal, dkWarning, dkNote, dkHint, dkUnknown);

  TFpcDiag = record
    FileName: RawByteString;
    Line: LongInt;      { 0 - позиції немає }
    Column: LongInt;    { 0 - колонки немає }
    Kind: TDiagKind;
    Message: RawByteString;
  end;

{ Розбирає один рядок виводу. False - рядок не є діагностикою
  (наприклад, "Free Pascal Compiler version ..." або порожній). }
function ParseFpcLine(const S: RawByteString; var D: TFpcDiag): Boolean;

function KindName(K: TDiagKind): RawByteString;

{ Байтовий зсув (1-based) у джерелі -> рядок і стовпець (1-based).
  Потрібно, щоб після зворотного відображення позиції показати
  людині координати ЇЇ файлу, а не згенерованого. }
procedure OffsetToLineColumn(const Source: RawByteString;
  Offset: SizeInt; var Line, Column: LongInt);

implementation

function KindName(K: TDiagKind): RawByteString;
begin
  case K of
    dkError: KindName := 'Error';
    dkFatal: KindName := 'Fatal';
    dkWarning: KindName := 'Warning';
    dkNote: KindName := 'Note';
    dkHint: KindName := 'Hint';
    else KindName := 'Unknown';
  end;
end;

procedure OffsetToLineColumn(const Source: RawByteString;
  Offset: SizeInt; var Line, Column: LongInt);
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
  StartsWithWord := (P >= 1) and (P + Length(W) - 1 <= Length(S)) and
            (Copy(S, P, Length(W)) = W);
end;

function ParseFpcLine(const S: RawByteString; var D: TFpcDiag): Boolean;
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
  ParseFpcLine := False;
  if S = '' then Exit;

  Kinds[0] := 'Fatal: ';
  Kinds[1] := 'Error: ';
  Kinds[2] := 'Warning: ';
  Kinds[3] := 'Note: ';
  Kinds[4] := 'Hint: ';

  { Випадок без позиції: рядок починається з виду діагностики. }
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
      ParseFpcLine := True; Exit;
    end;

  { Випадок з позицією: шукаємо "(число" після імені файлу. }
  P := Pos('(', S);
  if P < 2 then Exit;
  D.FileName := Copy(S, 1, P - 1);

  { після "(" має йти число }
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
      ParseFpcLine := True; Exit;
    end;

  { Позиція є, виду немає - усе одно корисно. }
  D.Message := Copy(S, Q, MaxInt);
  ParseFpcLine := True;
end;

end.
