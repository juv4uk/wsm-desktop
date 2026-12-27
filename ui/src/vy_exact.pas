{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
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

  Переповнення не загортається. Проміжні добутки рахуються у 128 бітах (два
  QWord): добуток двох 48-бітних модулів - до 96 бітів, і без 128-бітного
  проміжку суми з великими знаменниками відмовляли б там, де результат
  насправді вкладається в домен. Після скорочення на gcd результат або
  вкладається в ширину, або піднімається на наступний щабель драбини
  (D12 -> D24 -> D48), або дає eeOverflow.

  Ділення на нуль перевіряється до обчислення і дає eeDivZero. Порівняння
  точне, перехресним множенням, без float.

  Друку дві канонічні форми, як у SENS: людська "p/q" і машинна
  "#q2:<bits>/<bits>". Канонічний друк не округлює ніколи; десятковий вивід -
  окрема функція поверх цього, і тут її немає.
}
unit vy_exact;

{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}

interface

type
  TExactError = (eeNone, eeDivZero, eeOverflow, eeBadWidth, eeBadText);

  { erDown: до меншого значення; erUp: до більшого; erNearest: до найближчого, половини від нуля. }
  TExactRounding = (erDown, erUp, erNearest);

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

function ExactZero(AWidth: Word; var E: TExactError): TExact;
function ExactFromInt(AValue: Int64; AWidth: Word; var E: TExactError): TExact;
function ExactMake(ANegative: Boolean; ANum, ADen: QWord; AWidth: Word;
  var E: TExactError): TExact;

function ExactAdd(const A, B: TExact; var E: TExactError): TExact;
function ExactSub(const A, B: TExact; var E: TExactError): TExact;
function ExactMul(const A, B: TExact; var E: TExactError): TExact;
function ExactDiv(const A, B: TExact; var E: TExactError): TExact;
function ExactNeg(const A: TExact): TExact;
{ -1, 0, 1. Порівняння точне, без float. }
function ExactCompare(const A, B: TExact; var E: TExactError): LongInt;

function ExactIsInteger(const A: TExact): Boolean;
function ExactGcd(A, B: QWord): QWord;
function ExactToText(const A: TExact): string;
{ Десятковий вивід - окрема функція поверх канонічної форми, з власним
  явним правилом округлення (ADR 0046). Канонічний друк не округлює ніколи,
  тому це не заміна ExactToText/ExactToWire, а додаток для людини. }
function ExactToDecimal(const A: TExact; ADigits: Word;
  AMode: TExactRounding): string;
{ Канонічна машинна форма за законом SENS (docs/canonical-serialization.md):
  нуль - "0"; ціле невід'ємне - "#d<width>:<рівно width бітів>"; решта -
  "#q2:<знак?><біти чисельника>/<біти знаменника>". }
function ExactToWire(const A: TExact): string;
function ExactFromWire(const S: string; ADefaultWidth: Word;
  var E: TExactError): TExact;
function ExactParse(const S: string; AWidth: Word; var E: TExactError): TExact;
function ExactErrorText(E: TExactError): string;

implementation

type
  TU128 = record
    Hi, Lo: QWord;
  end;

function ExactErrorText(E: TExactError): string;
begin
  case E of
    eeNone: ExactErrorText := 'без помилок';
    eeDivZero: ExactErrorText := 'ділення на нуль';
    eeOverflow: ExactErrorText := 'результат не вкладається в ширину домену';
    eeBadWidth: ExactErrorText := 'ширина домену не з драбини 12*2^k';
    eeBadText: ExactErrorText := 'текст не є точним значенням p/q';
  end;
end;

function ExactWidthValid(AWidth: Word): Boolean;
begin
  ExactWidthValid := (AWidth = 12) or (AWidth = 24) or (AWidth = 48);
end;

function ExactNextWidth(AWidth: Word): Word;
begin
  case AWidth of
    12: ExactNextWidth := 24;
    24: ExactNextWidth := 48;
  else
    ExactNextWidth := 0;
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
  ExactGcd := A;
end;

{ Скільки бітів потрібно, щоб подати V; 0 для нуля. }
function BitsNeeded(V: QWord): Word;
begin
  BitsNeeded := 0;
  while V <> 0 do
  begin
    Inc(BitsNeeded);
    V := V shr 1;
  end;
end;

{ ---- 128-бітні проміжні результати ---- }

function U128From64(V: QWord): TU128;
begin
  U128From64.Hi := 0;
  U128From64.Lo := V;
end;

function U128IsZero(const A: TU128): Boolean;
begin
  U128IsZero := (A.Hi = 0) and (A.Lo = 0);
end;

{ Повний добуток 64x64 у 128 бітів, по 32-бітних половинах. }
function U128Mul(A, B: QWord): TU128;
var
  A0, A1, B0, B1, P0, P1, P2, P3, Mid, Carry: QWord;
begin
  A0 := A and $FFFFFFFF;
  A1 := A shr 32;
  B0 := B and $FFFFFFFF;
  B1 := B shr 32;
  P0 := A0 * B0;
  P1 := A0 * B1;
  P2 := A1 * B0;
  P3 := A1 * B1;
  Mid := (P0 shr 32) + (P1 and $FFFFFFFF) + (P2 and $FFFFFFFF);
  U128Mul.Lo := (P0 and $FFFFFFFF) or (Mid shl 32);
  Carry := Mid shr 32;
  U128Mul.Hi := P3 + (P1 shr 32) + (P2 shr 32) + Carry;
end;

function U128Add(const A, B: TU128): TU128;
var
  Sum: QWord;
begin
  Sum := A.Lo + B.Lo;
  U128Add.Lo := Sum;
  U128Add.Hi := A.Hi + B.Hi;
  if Sum < A.Lo then
    Inc(U128Add.Hi);
end;

{ A - B; викликач гарантує A >= B. }
function U128Sub(const A, B: TU128): TU128;
begin
  U128Sub.Lo := A.Lo - B.Lo;
  U128Sub.Hi := A.Hi - B.Hi;
  if A.Lo < B.Lo then
    Dec(U128Sub.Hi);
end;

function U128Cmp(const A, B: TU128): LongInt;
begin
  if A.Hi <> B.Hi then
  begin
    if A.Hi < B.Hi then
      U128Cmp := -1
    else
      U128Cmp := 1;
    Exit;
  end;
  if A.Lo < B.Lo then
    U128Cmp := -1
  else if A.Lo > B.Lo then
    U128Cmp := 1
  else
    U128Cmp := 0;
end;

function U128Bit(const A: TU128; AIndex: LongInt): Boolean;
begin
  if AIndex >= 64 then
    U128Bit := ((A.Hi shr (AIndex - 64)) and 1) = 1
  else
    U128Bit := ((A.Lo shr AIndex) and 1) = 1;
end;

function U128Shl1(const A: TU128): TU128;
begin
  U128Shl1.Hi := (A.Hi shl 1) or (A.Lo shr 63);
  U128Shl1.Lo := A.Lo shl 1;
end;

{ Ділення з остачею: побітове віднімання, 128 ітерацій. Повільно, але
  передбачувано і без float. }
function U128DivMod(const A, B: TU128; var Q: TU128): TU128;
var
  I: LongInt;
begin
  Q.Hi := 0;
  Q.Lo := 0;
  U128DivMod.Hi := 0;
  U128DivMod.Lo := 0;
  if U128IsZero(B) then
    Exit;
  for I := 127 downto 0 do
  begin
    U128DivMod := U128Shl1(U128DivMod);
    if U128Bit(A, I) then
      U128DivMod.Lo := U128DivMod.Lo or 1;
    Q := U128Shl1(Q);
    if U128Cmp(U128DivMod, B) >= 0 then
    begin
      U128DivMod := U128Sub(U128DivMod, B);
      Q.Lo := Q.Lo or 1;
    end;
  end;
end;

function U128Gcd(A, B: TU128): TU128;
var
  T, Q: TU128;
begin
  while not U128IsZero(B) do
  begin
    { остача й частка - у різні змінні: передавати A одночасно як вхід і як
      out-параметр не можна, інакше частка затирає вхід і gcd виходить хибним }
    T := U128DivMod(A, B, Q);
    A := B;
    B := T;
  end;
  U128Gcd := A;
end;

function U128To64(const A: TU128; var V: QWord): Boolean;
begin
  V := A.Lo;
  U128To64 := A.Hi = 0;
end;

function FitsWidth(const A: TExact): Boolean;
begin
  FitsWidth := (BitsNeeded(A.Num) <= A.Width) and (BitsNeeded(A.Den) <= A.Width);
end;

{ Нормалізація: gcd, знак, нуль. Якщо модулі не вкладаються в ширину -
  eeOverflow; викликач має право підняти щабель і повторити. }
function MakeChecked(ANegative: Boolean; ANum, ADen: QWord; AWidth: Word;
  var E: TExactError): TExact;
var
  G: QWord;
begin
  E := eeNone;
  MakeChecked.Negative := False;
  MakeChecked.Width := AWidth;
  MakeChecked.Num := 0;
  MakeChecked.Den := 1;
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
  MakeChecked.Negative := ANegative;
  MakeChecked.Num := ANum;
  MakeChecked.Den := ADen;
  if not FitsWidth(MakeChecked) then
    E := eeOverflow;
end;

function ExactZero(AWidth: Word; var E: TExactError): TExact;
begin
  ExactZero := MakeChecked(False, 0, 1, AWidth, E);
end;

function ExactMake(ANegative: Boolean; ANum, ADen: QWord; AWidth: Word;
  var E: TExactError): TExact;
begin
  ExactMake := MakeChecked(ANegative, ANum, ADen, AWidth, E);
end;

function ExactFromInt(AValue: Int64; AWidth: Word; var E: TExactError): TExact;
var
  Neg: Boolean;
  Mag: QWord;
begin
  Neg := AValue < 0;
  if Neg then
    Mag := QWord(-(AValue + 1)) + 1
  else
    Mag := QWord(AValue);
  ExactFromInt := MakeChecked(Neg, Mag, 1, AWidth, E);
end;

function ExactNeg(const A: TExact): TExact;
begin
  ExactNeg := A;
  if A.Num <> 0 then
    ExactNeg.Negative := not A.Negative;
end;

{ Скоротити пару на gcd, перевірити вкладення в QWord і підібрати ширину. }
function ReduceToExact(ANegative: Boolean; ANum, ADen: TU128; AWidth: Word;
  var E: TExactError): TExact;
var
  G, Num, Den, QN, QD: TU128;
  N64, D64: QWord;
  W: Word;
begin
  E := eeNone;
  ReduceToExact := ExactZero(AWidth, E);
  if E <> eeNone then
    Exit;
  if U128IsZero(ANum) then
    Exit;
  if U128IsZero(ADen) then
  begin
    E := eeDivZero;
    Exit;
  end;
  G := U128Gcd(ANum, ADen);
  if U128Cmp(G, U128From64(1)) > 0 then
  begin
    U128DivMod(ANum, G, QN);
    U128DivMod(ADen, G, QD);
    Num := QN;
    Den := QD;
  end
  else
  begin
    Num := ANum;
    Den := ADen;
  end;
  if (not U128To64(Num, N64)) or (not U128To64(Den, D64)) then
  begin
    E := eeOverflow;
    Exit;
  end;
  W := AWidth;
  ReduceToExact := MakeChecked(ANegative, N64, D64, W, E);
  while (E = eeOverflow) and (ExactNextWidth(W) <> 0) do
  begin
    W := ExactNextWidth(W);
    ReduceToExact := MakeChecked(ANegative, N64, D64, W, E);
  end;
end;

{ Додавання двох значень: спільний знаменник у 128 бітах, далі модулі з
  урахуванням знаків і скорочення. }
function AddCore(const A, B: TExact; var E: TExactError): TExact;
var
  AN, BN, D, Mag: TU128;
  Neg: Boolean;
  W: Word;
begin
  E := eeNone;
  AddCore := ExactZero(A.Width, E);
  if E <> eeNone then
    Exit;
  if A.Num = 0 then
  begin
    AddCore := B;
    Exit;
  end;
  if B.Num = 0 then
  begin
    AddCore := A;
    Exit;
  end;
  AN := U128Mul(A.Num, B.Den);
  BN := U128Mul(B.Num, A.Den);
  D := U128Mul(A.Den, B.Den);
  if A.Negative = B.Negative then
  begin
    Mag := U128Add(AN, BN);
    Neg := A.Negative;
  end
  else if U128Cmp(AN, BN) > 0 then
  begin
    Mag := U128Sub(AN, BN);
    Neg := A.Negative;
  end
  else if U128Cmp(BN, AN) > 0 then
  begin
    Mag := U128Sub(BN, AN);
    Neg := B.Negative;
  end
  else
  begin
    Mag := U128From64(0);
    Neg := False;
  end;
  if A.Width > B.Width then
    W := A.Width
  else
    W := B.Width;
  AddCore := ReduceToExact(Neg, Mag, D, W, E);
end;

function ExactAdd(const A, B: TExact; var E: TExactError): TExact;
begin
  ExactAdd := AddCore(A, B, E);
end;

function ExactSub(const A, B: TExact; var E: TExactError): TExact;
begin
  ExactSub := AddCore(A, ExactNeg(B), E);
end;

function ExactMul(const A, B: TExact; var E: TExactError): TExact;
var
  Num, Den: TU128;
  W: Word;
begin
  E := eeNone;
  ExactMul := ExactZero(A.Width, E);
  if E <> eeNone then
    Exit;
  if (A.Num = 0) or (B.Num = 0) then
  begin
    ExactMul := ExactZero(A.Width, E);
    Exit;
  end;
  Num := U128Mul(A.Num, B.Num);
  Den := U128Mul(A.Den, B.Den);
  { множення піднімає щабель: D12*D12 -> D24, D24*D24 -> D48 }
  if A.Width > B.Width then
    W := A.Width
  else
    W := B.Width;
  if ExactNextWidth(W) <> 0 then
    W := ExactNextWidth(W);
  ExactMul := ReduceToExact(A.Negative xor B.Negative, Num, Den, W, E);
end;

function ExactDiv(const A, B: TExact; var E: TExactError): TExact;
var
  Num, Den: TU128;
  W: Word;
begin
  E := eeNone;
  ExactDiv := ExactZero(A.Width, E);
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
  Num := U128Mul(A.Num, B.Den);
  Den := U128Mul(A.Den, B.Num);
  if A.Width > B.Width then
    W := A.Width
  else
    W := B.Width;
  ExactDiv := ReduceToExact(A.Negative xor B.Negative, Num, Den, W, E);
end;

function ExactCompare(const A, B: TExact; var E: TExactError): LongInt;
var
  L, R: TU128;
  ANeg, BNeg: Boolean;
begin
  E := eeNone;
  ExactCompare := 0;
  ANeg := A.Negative and (A.Num <> 0);
  BNeg := B.Negative and (B.Num <> 0);
  if ANeg <> BNeg then
  begin
    if ANeg then
      ExactCompare := -1
    else
      ExactCompare := 1;
    Exit;
  end;
  L := U128Mul(A.Num, B.Den);
  R := U128Mul(B.Num, A.Den);
  ExactCompare := U128Cmp(L, R);
  if ANeg then
    ExactCompare := -ExactCompare;
end;

function ExactIsInteger(const A: TExact): Boolean;
begin
  ExactIsInteger := A.Den = 1;
end;

function UIntToText(V: QWord): string;
begin
  if V = 0 then
    Exit('0');
  UIntToText := '';
  while V <> 0 do
  begin
    UIntToText := Char(Ord('0') + (V mod 10)) + UIntToText;
    V := V div 10;
  end;
end;

function UIntToBin(V: QWord): string;
begin
  if V = 0 then
    Exit('0');
  UIntToBin := '';
  while V <> 0 do
  begin
    if (V and 1) = 1 then
      UIntToBin := '1' + UIntToBin
    else
      UIntToBin := '0' + UIntToBin;
    V := V shr 1;
  end;
end;

function ExactToText(const A: TExact): string;
begin
  ExactToText := '';
  if A.Negative and (A.Num <> 0) then
    ExactToText := '-';
  ExactToText := ExactToText + UIntToText(A.Num);
  if A.Den <> 1 then
    ExactToText := ExactToText + '/' + UIntToText(A.Den);
end;

{ Розбір десяткового цілого оголошено наперед: ExactFromWire стоїть вище. }
function ParseUInt(const S: string; var V: QWord): Boolean; forward;

{ Двійкове подання рівно AWidth бітів, з початковими нулями. }
function UIntToBinPadded(V: QWord; AWidth: Word): string;
begin
  UIntToBinPadded := UIntToBin(V);
  while Length(UIntToBinPadded) < AWidth do
    UIntToBinPadded := '0' + UIntToBinPadded;
end;

{ Десятковий вивід: ціла частина діленням, далі по одній цифрі з остачі.
  Остача завжди менша за знаменник (<= 2^48), тож множення на 10 не
  переповнює QWord і 128-бітна арифметика тут не потрібна. Округлення
  робиться рівно один раз - на останній цифрі. }
function ExactToDecimal(const A: TExact; ADigits: Word;
  AMode: TExactRounding): string;
var
  IntPart, Rem, Digit: QWord;
  K: LongInt;
  Frac: string;
  Bump, NonZero: Boolean;
begin
  IntPart := A.Num div A.Den;
  Rem := A.Num mod A.Den;
  SetLength(Frac, ADigits);
  for K := 1 to ADigits do
  begin
    Rem := Rem * 10;
    Digit := Rem div A.Den;
    Rem := Rem mod A.Den;
    Frac[K] := Char(Ord('0') + Digit);
  end;
  Bump := False;
  if Rem <> 0 then
    case AMode of
      { Напрямок задається для самого числа, а не для його модуля. }
      erDown: Bump := A.Negative;
      erUp: Bump := not A.Negative;
      { Рівно половина округлюється від нуля. }
      erNearest: Bump := (Rem * 2) >= A.Den;
    end;
  if Bump then
  begin
    if ADigits = 0 then
      Inc(IntPart)
    else
    begin
      K := ADigits;
      while K >= 1 do
      begin
        if Frac[K] = '9' then
        begin
          Frac[K] := '0';
          if K = 1 then
          begin
            Inc(IntPart);
            K := 0;
          end
        end
        else
        begin
          Frac[K] := Char(Ord(Frac[K]) + 1);
          K := 0;
        end;
        if K > 1 then
          Dec(K);
      end;
    end;
  end;
  { Знак потрібен щоразу, коли значення не нуль: -1/2 з двома цифрами - це
    "-0.50", а не "0.50". Нуль без знаку навіть після округлення вниз. }
  NonZero := IntPart <> 0;
  if not NonZero then
    for K := 1 to Length(Frac) do
      if Frac[K] <> '0' then
      begin
        NonZero := True;
        Break;
      end;
  ExactToDecimal := '';
  if A.Negative and NonZero then
    ExactToDecimal := '-';
  ExactToDecimal := ExactToDecimal + UIntToText(IntPart);
  if ADigits > 0 then
    ExactToDecimal := ExactToDecimal + '.' + Frac;
end;

function ExactToWire(const A: TExact): string;
begin
  if A.Num = 0 then
    Exit('0');
  if (A.Den = 1) and (not A.Negative) then
  begin
    { ціле з точною числовою identity домену несе ширину, а не величину }
    ExactToWire := '#d' + UIntToText(A.Width) + ':' + UIntToBinPadded(A.Num, A.Width);
    Exit;
  end;
  ExactToWire := '#q2:';
  if A.Negative then
    ExactToWire := ExactToWire + '-';
  ExactToWire := ExactToWire + UIntToBin(A.Num) + '/' + UIntToBin(A.Den);
end;

{ Двійкові цифри без знаку і без початкових нулів вимог немає: приймаємо
  будь-яку кількість, але відмовляємо на порожньому рядку й чужому символі. }
function ParseBits(const S: string; var V: QWord): Boolean;
var
  K: LongInt;
begin
  V := 0;
  ParseBits := False;
  if S = '' then
    Exit;
  for K := 1 to Length(S) do
  begin
    if (S[K] <> '0') and (S[K] <> '1') then
      Exit;
    if V > High(QWord) shr 1 then
      Exit;
    V := (V shl 1) or QWord(Ord(S[K]) - Ord('0'));
  end;
  ParseBits := True;
end;

function ExactFromWire(const S: string; ADefaultWidth: Word;
  var E: TExactError): TExact;
var
  Body, NumPart, DenPart, WidthPart: string;
  Colon, Slash, K: LongInt;
  Neg: Boolean;
  Num, Den, W: QWord;
  Width: Word;
begin
  E := eeNone;
  ExactFromWire := ExactZero(ADefaultWidth, E);
  if E <> eeNone then
    Exit;
  if S = '0' then
    Exit;
  if Copy(S, 1, 3) = '#q2' then
  begin
    if (Length(S) < 4) or (S[4] <> ':') then
    begin
      E := eeBadText;
      Exit;
    end;
    Body := Copy(S, 5, Length(S) - 4);
    Neg := False;
    if (Body <> '') and (Body[1] = '-') then
    begin
      Neg := True;
      Body := Copy(Body, 2, Length(Body) - 1);
    end;
    Slash := Pos('/', Body);
    if Slash = 0 then
    begin
      E := eeBadText;
      Exit;
    end;
    NumPart := Copy(Body, 1, Slash - 1);
    DenPart := Copy(Body, Slash + 1, Length(Body) - Slash);
    if (not ParseBits(NumPart, Num)) or (not ParseBits(DenPart, Den)) then
    begin
      E := eeBadText;
      Exit;
    end;
    ExactFromWire := MakeChecked(Neg, Num, Den, ADefaultWidth, E);
    Exit;
  end;
  if Copy(S, 1, 2) = '#d' then
  begin
    Colon := Pos(':', S);
    if Colon <= 3 then
    begin
      E := eeBadText;
      Exit;
    end;
    WidthPart := Copy(S, 3, Colon - 3);
    if not ParseUInt(WidthPart, W) then
    begin
      E := eeBadText;
      Exit;
    end;
    if (W = 0) or (W > 4096) then
    begin
      E := eeBadWidth;
      Exit;
    end;
    Width := Word(W);
    Body := Copy(S, Colon + 1, Length(S) - Colon);
    if not ParseBits(Body, Num) then
    begin
      E := eeBadText;
      Exit;
    end;
    { читач відновлює ту саму ширину, а не виводить домен із величини }
    if Length(Body) <> Width then
    begin
      E := eeBadText;
      Exit;
    end;
    ExactFromWire := MakeChecked(False, Num, 1, Width, E);
    Exit;
  end;
  E := eeBadText;
end;

function ParseUInt(const S: string; var V: QWord): Boolean;
var
  K: LongInt;
  D: QWord;
begin
  V := 0;
  ParseUInt := False;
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
  ParseUInt := True;
end;

function ExactParse(const S: string; AWidth: Word; var E: TExactError): TExact;
var
  Body, NumPart, DenPart: string;
  Neg: Boolean;
  Slash: LongInt;
  Num, Den: QWord;
begin
  E := eeNone;
  ExactParse := ExactZero(AWidth, E);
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
  ExactParse := MakeChecked(Neg, Num, Den, AWidth, E);
end;

end.
