program wsm_integer_inventory;
{$mode fpc}{$H+}{$CODEPAGE UTF8}

{ SPDX-License-Identifier: LicenseRef-VOLNOSTI
  SPDX-FileCopyrightText: 2026 AHAPXICT

  Класифікація кожного Integer в активному Pascal-корпусі (issue #3414).

  У режимі fpc Integer — 16 біт (SmallInt), у режимі objfpc — 32 (LongInt).
  Це тиха зміна діапазону: ні помилки, ні попередження компілятора.

  Вжиток (перелік файлів — відстежувані git, від кореня репозиторію):
    git ls-files -- '*.pas' '*.pp' '*.lpr' '*.dpr' '*.inc' | sort |
      tools/pascal/wsm-integer-inventory

  Друк у stdout, по рядку на входження Integer у коді:
    шлях, рядок, режим, роль, призначення, цільовий тип, ризик — через табуляцію
    режим:    objfpc | fpc | none — з першої директиви mode на початку рядка
    роль:     результат | параметр | оголошення | масив | приведення | тип | інше
    цільовий: LongInt | SizeInt | переглянути
    ризик:    низький | середній | високий

  Входження в коментарях (фігурні дужки, круглі з зірочкою, подвійна коса риска)
  і в рядкових сталих не рахуються: вони не код. Нічого не змінює. }

uses SysUtils;

type
  TState = (stCode, stBrace, stParenStar, stStr, stLine);

var
  State: TState;
  BraceDepth: LongInt;
  Depth: LongInt;
  Mode: string;

function Lower(const S: string): string;
var
  I: LongInt;
begin
  Lower := S;
  for I := 1 to Length(Lower) do
    if Lower[I] in ['A'..'Z'] then
      Lower[I] := Chr(Ord(Lower[I]) + 32);
end;

function TrimRightSp(const S: string): string;
var
  N: LongInt;
begin
  N := Length(S);
  while (N > 0) and (S[N] in [' ', #9]) do
    Dec(N);
  TrimRightSp := Copy(S, 1, N);
end;

function TrimSp(const S: string): string;
var
  I, N: LongInt;
begin
  I := 1;
  N := Length(S);
  while (I <= N) and (S[I] in [' ', #9]) do
    Inc(I);
  while (N >= I) and (S[N] in [' ', #9]) do
    Dec(N);
  TrimSp := Copy(S, I, N - I + 1);
end;

function IsWordChar(C: Char): Boolean;
begin
  IsWordChar := C in ['a'..'z', 'A'..'Z', '0'..'9', '_'];
end;

function Eq(const A, B: string): Boolean;
begin
  Eq := CompareStr(A, B) = 0;
end;

function OpensBefore(const S: string): LongInt;
var
  I: LongInt;
begin
  OpensBefore := 0;
  for I := 1 to Length(S) do
    if S[I] = '(' then
      Inc(OpensBefore)
    else if S[I] = ')' then
      Dec(OpensBefore);
end;

function NameOf(const Before: string): string;
var
  N, J: LongInt;
begin
  NameOf := '';
  N := Length(Before);
  while (N > 0) and (Before[N] in [' ', #9]) do
    Dec(N);
  if (N = 0) or (Before[N] <> ':') then
    Exit;
  Dec(N);
  while (N > 0) and (Before[N] in [' ', #9]) do
    Dec(N);
  J := N;
  while (J > 0) and IsWordChar(Before[J]) do
    Dec(J);
  if J = N then
    Exit;
  if not (Before[J + 1] in ['a'..'z', 'A'..'Z', '_']) then
    Exit;
  NameOf := Copy(Before, J + 1, N - J);
end;

function IsArrayBefore(const Before: string): Boolean;
var
  T: string;
  N: LongInt;
begin
  IsArrayBefore := False;
  T := TrimRightSp(Before);
  if Length(T) < 2 then
    Exit;
  if Copy(T, Length(T) - 1, 2) <> 'of' then
    Exit;
  if (Length(T) > 2) and not (T[Length(T) - 2] in [' ', #9]) then
    Exit;
  T := TrimRightSp(Copy(T, 1, Length(T) - 2));
  if (Length(T) > 0) and (T[Length(T)] = ']') then
  begin
    N := Length(T);
    while (N > 0) and (T[N] <> '[') do
      Dec(N);
    if N = 0 then
      Exit;
    T := TrimRightSp(Copy(T, 1, N - 1));
  end;
  T := Lower(T);
  if Length(T) < 5 then
    Exit;
  if Copy(T, Length(T) - 4, 5) <> 'array' then
    Exit;
  if (Length(T) > 5) and not (T[Length(T) - 5] in [' ', #9, '(', ';']) then
    Exit;
  IsArrayBefore := True;
end;

function InSet(const Name, Set1: string): Boolean;
var
  Item: string;
  I: LongInt;
begin
  InSet := False;
  Item := '';
  for I := 1 to Length(Set1) + 1 do
  begin
    if (I <= Length(Set1)) and (Set1[I] <> ' ') then
      Item := Item + Set1[I]
    else
    begin
      if (Item <> '') and (Item = Name) then
      begin
        InSet := True;
        Exit;
      end;
      Item := '';
    end;
  end;
end;

procedure Classify(const Before, After, Name: string; D0: LongInt;
  var Role, Purpose, Target, Risk: string);
var
  A, B, T, N: string;
begin
  A := TrimSp(After);
  B := TrimRightSp(Before);
  if (Length(A) > 0) and (A[1] = '(') then
    Role := 'приведення'
  else if IsArrayBefore(Before) then
    Role := 'масив'
  else if (A = ';') and (Length(B) >= 2) and (B[Length(B)] = ':') then
  begin
    T := TrimRightSp(Copy(B, 1, Length(B) - 1));
    if (Length(T) > 0) and (T[Length(T)] = ')') then
      Role := 'результат'
    else if D0 + OpensBefore(Before) > 0 then
      Role := 'параметр'
    else if (Name <> '') and (Length(A) > 0) and (A[1] in ['=', ';']) then
      Role := 'оголошення'
    else if (Length(B) > 0) and (B[Length(B)] = '=') then
      Role := 'тип'
    else
      Role := 'інше';
  end
  else if D0 + OpensBefore(Before) > 0 then
    Role := 'параметр'
  else if (Name <> '') and (Length(A) > 0) and (A[1] in ['=', ';']) then
    Role := 'оголошення'
  else if (Length(B) > 0) and (B[Length(B)] = '=') then
    Role := 'тип'
  else
    Role := 'інше';

  if Eq(Role, 'приведення') then
  begin
    Purpose := 'приведення'; Target := 'переглянути'; Risk := 'високий';
  end
  else if Eq(Role, 'результат') then
  begin
    Purpose := 'код повернення'; Target := 'LongInt'; Risk := 'низький';
  end
  else if Eq(Role, 'масив') then
  begin
    Purpose := 'елемент масиву'; Target := 'LongInt'; Risk := 'низький';
  end
  else if (Eq(Role, 'параметр')) or (Eq(Role, 'оголошення')) then
  begin
    N := Lower(Name);
    if (Length(N) = 1) and (N[1] in ['i', 'j', 'k', 'n', 'x', 'y', 'z', 'm']) then
    begin
      Purpose := 'індекс циклу'; Target := 'LongInt'; Risk := 'низький';
    end
    else if InSet(N,
      'len length size sizes offset offs offsets pos position bytes capacity cap ' +
      'total span limit depth width height stride cnt count counts') then
    begin
      Purpose := 'розмір/зміщення'; Target := 'SizeInt'; Risk := 'середній';
    end
    else if InSet(N,
      'rc ret res result err error errors code status state fail fails failed ' +
      'failures checks ok done level kind flags tag gen generation') then
    begin
      Purpose := 'код стану/лічильник'; Target := 'LongInt'; Risk := 'низький';
    end
    else
    begin
      Purpose := 'лічильник'; Target := 'LongInt'; Risk := 'низький';
    end;
  end
  else if Eq(Role, 'тип') then
  begin
    Purpose := 'аліас типу'; Target := 'переглянути'; Risk := 'середній';
  end
  else
  begin
    Purpose := 'поза класифікацією'; Target := 'переглянути'; Risk := 'середній';
  end;
end;

function MaskLine(const Line: string): string;
var
  I, N: LongInt;
  C, D: Char;
begin
  MaskLine := '';
  N := Length(Line);
  I := 1;
  while I <= N do
  begin
    C := Line[I];
    if I < N then
      D := Line[I + 1]
    else
      D := #0;
    if State = stCode then
    begin
      if C = '{' then
      begin
        State := stBrace; BraceDepth := 1; MaskLine := MaskLine + ' ';
      end
      else if (C = '(') and (D = '*') then
      begin
        State := stParenStar; MaskLine := MaskLine + '  '; Inc(I);
      end
      else if (C = '/') and (D = '/') then
      begin
        State := stLine; MaskLine := MaskLine + '  '; Inc(I);
      end
      else if C = '''' then
      begin
        State := stStr; MaskLine := MaskLine + ' ';
      end
      else
      begin
        if C = '(' then
          Inc(Depth)
        else if C = ')' then
          Dec(Depth);
        MaskLine := MaskLine + C;
      end;
    end
    else if State = stBrace then
    begin
      if C = '{' then
        Inc(BraceDepth)
      else if C = '}' then
      begin
        Dec(BraceDepth);
        if BraceDepth = 0 then
          State := stCode;
      end;
      MaskLine := MaskLine + ' ';
    end
    else if State = stParenStar then
    begin
      if (C = '*') and (D = ')') then
      begin
        State := stCode; MaskLine := MaskLine + '  '; Inc(I);
      end
      else
        MaskLine := MaskLine + ' ';
    end
    else if State = stStr then
    begin
      if C = '''' then
      begin
        if D = '''' then
        begin
          MaskLine := MaskLine + '  '; Inc(I);
        end
        else
        begin
          State := stCode; MaskLine := MaskLine + ' ';
        end;
      end
      else
        MaskLine := MaskLine + ' ';
    end
    else
      MaskLine := MaskLine + ' ';
    Inc(I);
  end;
  if State = stLine then
    State := stCode;
end;

procedure ScanFile(const Path: string);
var
  F: Text;
  Line, Masked, Low, Before, After, Name, Role, Purpose, Target, Risk: string;
  T: string;
  LineNo, I, N: LongInt;
  D0: LongInt;
  LB, LA: Char;
begin
  if not FileExists(Path) then
    Exit;
  Assign(F, Path);
  Reset(F);
  State := stCode;
  BraceDepth := 0;
  Depth := 0;
  Mode := 'none';
  LineNo := 0;
  while not Eof(F) do
  begin
    ReadLn(F, Line);
    Inc(LineNo);
    T := Lower(Line);
    if Mode = 'none' then
    begin
      T := TrimSp(Copy(T, 1, 24));
      if Copy(T, 1, 7) = '{$mode ' then
      begin
        T := Copy(T, 8, Length(T));
        I := 1;
        while (I <= Length(T)) and (T[I] in ['a'..'z']) do
          Inc(I);
        if I > 1 then
          Mode := Copy(T, 1, I - 1);
      end;
    end;
    D0 := Depth;
    Masked := MaskLine(Line);
    Low := Lower(Masked);
    N := Length(Low);
    I := 1;
    while I <= N - 6 do
    begin
      if Copy(Low, I, 7) = 'integer' then
      begin
        LB := #0;
        if I > 1 then
          LB := Low[I - 1];
        LA := #0;
        if I + 7 <= N then
          LA := Low[I + 7];
        if (not IsWordChar(LB)) and (not IsWordChar(LA)) then
        begin
          Before := Copy(Low, 1, I - 1);
          After := Copy(Low, I + 7, N);
          Name := NameOf(Before);
          Classify(Before, After, Name, D0, Role, Purpose, Target, Risk);
          WriteLn(Path, #9, LineNo, #9, Mode, #9, Role, #9, Purpose, #9,
            Target, #9, Risk);
        end;
        Inc(I, 7);
      end
      else
        Inc(I);
    end;
  end;
  Close(F);
end;

var
  Path: string;
begin
  while not Eof(Input) do
  begin
    ReadLn(Input, Path);
    if Path <> '' then
      ScanFile(Path);
  end;
end.
