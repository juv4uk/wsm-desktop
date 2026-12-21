{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  vy_exact: точне значення заданої ширини домену (ADR 0046).

  Значення - знакове ціле в домені Dn, де n = 12 * 2^k: D12, D24, D48 і далі.
  Дріб подано як знак окремо плюс два беззнакові модулі (Num, Den). Інваріанти
  ті самі, що MakeNumber у wsm-lazarus і canonical у sens:

    * Den > 0, gcd(Num, Den) = 1;
    * Den > 1 лише для нецілого; ціле - Den = 1;
    * знак ніколи не на знаменнику; нуль - 0/1 без знаку;
    * модулі вкладаються в ширину домену: Num < 2^Width, Den < 2^Width.

  Діапазон цієї редакції - D12, D24, D48 (модулі вкладаються в QWord). D96 і
  D192 ADR називає, але тут вони дають eeBadWidth - явну відмову, а не тихе
  обрізання.

  Переповнення не загортається. Проміжні добутки рахуються без 128-бітної
  арифметики: якщо сума бітів двох множників перевищує 64, операція дає
  eeOverflow. Це свідомо консервативно - питання 128-бітних проміжних
  результатів лишається за задачею #3008, а не вирішується мовчки тут.
  Результат, що не вклався в ширину, піднімається на наступний щабель
  драбини (D12 -> D24 -> D48) або дає eeOverflow.

  Ділення на нуль перевіряється до обчислення і дає eeDivZero. Порівняння
  точне, перехресним множенням, без float.

  Друку дві канонічні форми, як у SENS: людська "p/q" і машинна
  "#q2:<bits>/<bits>". Канонічний друк не округлює ніколи; десятковий вивід -
  окрема функція поверх цього, і тут її немає.
}
unit vy_exact;

{$mode objfpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}

interface

type
  TExactError = (eeNone, eeDivZero, eeOverflow, eeBadWidth, eeBadText);

  TExact = record
    Negative: Boolean;
    Width: Word;      { ширина домену в бітах: 12, 24 або 48 }
    Num: QWord;       { беззнаковий модуль чисельника }
    Den: QWord;       { беззнаковий модуль знаменника, завжди > 0 }
  end;

const
  ExactWidthFirst = 12;
  ExactWidthLast = 48;

{ Ширина леґітимна лише як 12 * 2^k і лише в межах цієї редакції. }
function ExactWidthValid(AWidth: Word): Boolean;
{ Наступний щабель драбини; 0, якщо далі за межу редакції. }
function ExactNextWidth(AWidth: Word): Word;

function ExactZero(AWidth: Word; out E: TExactError): TExact;
function ExactFromInt(AValue: Int64; AWidth: Word; out E: TExactError): TExact;
function ExactMake(ANegative: Boolean; ANum, ADen: QWord; AWidth: Word;
  out E: TExactError): TExact;

function ExactAdd(const A, B: TExact; out E: TExactError): TExact;
function ExactSub(const A, B: TExact; out E: TExactError): TExact;
function ExactMul(const A, B: TExact; out E: TExactError): TExact;
function ExactDiv(const A, B: TExact; out E: TExactError): TExact;
function ExactNeg(const A: TExact): TExact;
{ -1, 0, 1; eeOverflow, якщо перехресний добуток не вкладається в QWord. }
function ExactCompare(const A, B: TExact; out E: TExactError): LongInt;

function ExactIsInteger(const A: TExact): Boolean;
function ExactGcd(A, B: QWord): QWord;
function ExactToText(const A: TExact): string;
function ExactToMachine(const A: TExact): string;
function ExactParse(const S: string; AWidth: Word; out E: TExactError): TExact;
function ExactErrorText(E: TExactError): string;

implementation

function ExactErrorText(E: TExactError): string;
begin
  case E of
    eeNone: Result := 'без помилок';
    eeDivZero: Result := 'ділення на нуль';
    eeOverflow: Result := 'результат не вкладається в ширину домену';
    eeBadWidth: Result := 'ширина домену не з драбини 12*2^k';
    eeBadText: Result := 'текст не є точним значенням p/q';
  end;
end;

function ExactWidthValid(AWidth: Word): Boolean;
begin
  Result := (AWidth = 12) or (AWidth = 24) or (AWidth = 48);
end;

function ExactNextWidth(AWidth: Word): Word;
begin
  case AWidth of
    12: Result := 24;
    24: Result := 48;
  else
    Result := 0;
  end;
end;

function ExactGcd(A, B: QWord): QWord;
var
  T: QWord;
begin
  while B <> 0 do
  begin
    T := A mod B;
    A := B;
    B := T;
  end;
  Result := A;
end;

{ Скільки бітів потрібно, щоб подати V; 0 для нуля. }
function BitsNeeded(V: QWord): Word;
begin
  Result := 0;
  while V <> 0 do
  begin
    Inc(Result);
    V := V shr 1;
  end;
end;

{ Множення без 128-бітної арифметики: множимо лише тоді, коли добуток
  гарантовано вкладається в QWord. }
function TryMul(A, B: QWord; out R: QWord): Boolean;
begin
  R := 0;
  if (A = 0) or (B = 0) then
    Exit(True);
  if BitsNeeded(A) + BitsNeeded(B) > 64 then
    Exit(False);
  R := A * B;
  Result := True;
end;

function FitsWidth(const A: TExact): Boolean;
begin
  Result := (BitsNeeded(A.Num) <= A.Width) and (BitsNeeded(A.Den) <= A.Width);
end;

{ Нормалізація: gcd, знак, нуль. Якщо модулі не вкладаються в ширину -
  eeOverflow; викликач має право підняти щабель і повторити. }
function MakeChecked(ANegative: Boolean; ANum, ADen: QWord; AWidth: Word;
  out E: TExactError): TExact;
var
  G: QWord;
begin
  E := eeNone;
  Result.Negative := False;
  Result.Width := AWidth;
  Result.Num := 0;
  Result.Den := 1;
  if not ExactWidthValid(AWidth) then
  begin
    E := eeBadWidth;
    Exit;
  end;
  if ADen = 0 then
  begin
    E := eeDivZero;
    Exit;
  end;
  if ANum = 0 then
    Exit;
  G := ExactGcd(ANum, ADen);
  if G > 1 then
  begin
    ANum := ANum div G;
    ADen := ADen div G;
  end;
  Result.Negative := ANegative;
  Result.Num := ANum;
  Result.Den := ADen;
  if not FitsWidth(Result) then
    E := eeOverflow;
end;

{ Повторює MakeChecked, піднімаючи щабель, поки результат не вкладеться. }
function MakeWidening(ANegative: Boolean; ANum, ADen: QWord; AWidth: Word;
  out E: TExactError): TExact;
var
  W: Word;
begin
  W := AWidth;
  Result := MakeChecked(ANegative, ANum, ADen, W, E);
  while (E = eeOverflow) and (ExactNextWidth(W) <> 0) do
  begin
    W := ExactNextWidth(W);
    Result := MakeChecked(ANegative, ANum, ADen, W, E);
  end;
end;

function ExactZero(AWidth: Word; out E: TExactError): TExact;
begin
  Result := MakeChecked(False, 0, 1, AWidth, E);
end;

function ExactMake(ANegative: Boolean; ANum, ADen: QWord; AWidth: Word;
  out E: TExactError): TExact;
begin
  Result := MakeChecked(ANegative, ANum, ADen, AWidth, E);
end;

function ExactFromInt(AValue: Int64; AWidth: Word; out E: TExactError): TExact;
var
  Neg: Boolean;
  Mag: QWord;
begin
  Neg := AValue < 0;
  if Neg then
    Mag := QWord(-(AValue + 1)) + 1
  else
    Mag := QWord(AValue);
  Result := MakeChecked(Neg, Mag, 1, AWidth, E);
end;

function ExactNeg(const A: TExact): TExact;
begin
  Result := A;
  if A.Num <> 0 then
    Result.Negative := not A.Negative;
end;

{ Додавання двох значень: спільний знаменник, далі модулі з урахуванням
  знаків. Добутки перевіряються на вкладення в QWord. }
function AddCore(const A, B: TExact; out E: TExactError): TExact;
var
  AN, BN, D, Mag: QWord;
  Neg: Boolean;
  W: Word;
begin
  E := eeNone;
  Result := ExactZero(A.Width, E);
  if E <> eeNone then
    Exit;
  if A.Num = 0 then
  begin
    Result := B;
    Exit;
  end;
  if B.Num = 0 then
  begin
    Result := A;
    Exit;
  end;
  if not TryMul(A.Den, B.Den, D) then
  begin
    E := eeOverflow;
    Exit;
  end;
  if not TryMul(A.Num, B.Den, AN) then
  begin
    E := eeOverflow;
    Exit;
  end;
  if not TryMul(B.Num, A.Den, BN) then
  begin
    E := eeOverflow;
    Exit;
  end;
  if A.Negative = B.Negative then
  begin
    if High(QWord) - AN < BN then
    begin
      E := eeOverflow;
      Exit;
    end;
    Mag := AN + BN;
    Neg := A.Negative;
  end
  else if AN > BN then
  begin
    Mag := AN - BN;
    Neg := A.Negative;
  end
  else if BN > AN then
  begin
    Mag := BN - AN;
    Neg := B.Negative;
  end
  else
  begin
    Mag := 0;
    Neg := False;
  end;
  if A.Width > B.Width then
    W := A.Width
  else
    W := B.Width;
  Result := MakeWidening(Neg, Mag, D, W, E);
end;

function ExactAdd(const A, B: TExact; out E: TExactError): TExact;
begin
  Result := AddCore(A, B, E);
end;

function ExactSub(const A, B: TExact; out E: TExactError): TExact;
begin
  Result := AddCore(A, ExactNeg(B), E);
end;

function ExactMul(const A, B: TExact; out E: TExactError): TExact;
var
  Num, Den: QWord;
  W: Word;
begin
  E := eeNone;
  Result := ExactZero(A.Width, E);
  if E <> eeNone then
    Exit;
  if (A.Num = 0) or (B.Num = 0) then
  begin
    Result := ExactZero(A.Width, E);
    Exit;
  end;
  if not TryMul(A.Num, B.Num, Num) then
  begin
    E := eeOverflow;
    Exit;
  end;
  if not TryMul(A.Den, B.Den, Den) then
  begin
    E := eeOverflow;
    Exit;
  end;
  { множення піднімає щабель: D12*D12 -> D24, D24*D24 -> D48 }
  if A.Width > B.Width then
    W := A.Width
  else
    W := B.Width;
  if ExactNextWidth(W) <> 0 then
    W := ExactNextWidth(W);
  Result := MakeWidening(A.Negative xor B.Negative, Num, Den, W, E);
end;

function ExactDiv(const A, B: TExact; out E: TExactError): TExact;
var
  Num, Den: QWord;
  W: Word;
begin
  E := eeNone;
  Result := ExactZero(A.Width, E);
  if E <> eeNone then
    Exit;
  { ділення на нуль перевіряється до будь-якого множення }
  if B.Num = 0 then
  begin
    E := eeDivZero;
    Exit;
  end;
  if A.Num = 0 then
    Exit;
  if not TryMul(A.Num, B.Den, Num) then
  begin
    E := eeOverflow;
    Exit;
  end;
  if not TryMul(A.Den, B.Num, Den) then
  begin
    E := eeOverflow;
    Exit;
  end;
  if A.Width > B.Width then
    W := A.Width
  else
    W := B.Width;
  Result := MakeWidening(A.Negative xor B.Negative, Num, Den, W, E);
end;

function ExactCompare(const A, B: TExact; out E: TExactError): LongInt;
var
  L, R: QWord;
  ANeg, BNeg: Boolean;
begin
  E := eeNone;
  Result := 0;
  ANeg := A.Negative and (A.Num <> 0);
  BNeg := B.Negative and (B.Num <> 0);
  if ANeg <> BNeg then
  begin
    if ANeg then
      Result := -1
    else
      Result := 1;
    Exit;
  end;
  if not TryMul(A.Num, B.Den, L) then
  begin
    E := eeOverflow;
    Exit;
  end;
  if not TryMul(B.Num, A.Den, R) then
  begin
    E := eeOverflow;
    Exit;
  end;
  if L < R then
    Result := -1
  else if L > R then
    Result := 1
  else
    Result := 0;
  if ANeg then
    Result := -Result;
end;

function ExactIsInteger(const A: TExact): Boolean;
begin
  Result := A.Den = 1;
end;

function UIntToText(V: QWord): string;
begin
  if V = 0 then
    Exit('0');
  Result := '';
  while V <> 0 do
  begin
    Result := Char(Ord('0') + (V mod 10)) + Result;
    V := V div 10;
  end;
end;

function UIntToBin(V: QWord): string;
begin
  if V = 0 then
    Exit('0');
  Result := '';
  while V <> 0 do
  begin
    if (V and 1) = 1 then
      Result := '1' + Result
    else
      Result := '0' + Result;
    V := V shr 1;
  end;
end;

function ExactToText(const A: TExact): string;
begin
  Result := '';
  if A.Negative and (A.Num <> 0) then
    Result := '-';
  Result := Result + UIntToText(A.Num);
  if A.Den <> 1 then
    Result := Result + '/' + UIntToText(A.Den);
end;

function ExactToMachine(const A: TExact): string;
begin
  Result := '#q2:';
  if A.Negative and (A.Num <> 0) then
    Result := Result + '-';
  Result := Result + UIntToBin(A.Num);
  if A.Den <> 1 then
    Result := Result + '/' + UIntToBin(A.Den);
end;

function ParseUInt(const S: string; out V: QWord): Boolean;
var
  K: LongInt;
  D: QWord;
begin
  V := 0;
  Result := False;
  if S = '' then
    Exit;
  for K := 1 to Length(S) do
  begin
    if (S[K] < '0') or (S[K] > '9') then
      Exit;
    D := QWord(Ord(S[K]) - Ord('0'));
    if V > (High(QWord) - D) div 10 then
      Exit;
    V := V * 10 + D;
  end;
  Result := True;
end;

function ExactParse(const S: string; AWidth: Word; out E: TExactError): TExact;
var
  Body, NumPart, DenPart: string;
  Neg: Boolean;
  Slash: LongInt;
  Num, Den: QWord;
begin
  E := eeNone;
  Result := ExactZero(AWidth, E);
  if E <> eeNone then
    Exit;
  Body := S;
  Neg := False;
  if (Body <> '') and (Body[1] = '-') then
  begin
    Neg := True;
    Body := Copy(Body, 2, Length(Body) - 1);
  end;
  Slash := Pos('/', Body);
  if Slash = 0 then
  begin
    NumPart := Body;
    DenPart := '1';
  end
  else
  begin
    NumPart := Copy(Body, 1, Slash - 1);
    DenPart := Copy(Body, Slash + 1, Length(Body) - Slash);
  end;
  if (not ParseUInt(NumPart, Num)) or (not ParseUInt(DenPart, Den)) then
  begin
    E := eeBadText;
    Exit;
  end;
  Result := MakeChecked(Neg, Num, Den, AWidth, E);
end;

end.
