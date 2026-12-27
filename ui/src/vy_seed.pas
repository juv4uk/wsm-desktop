{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  "Зерно": генерація зір нашої галактики з одного числа (ADR 0022). Нічого не зберігається:
  світ поділено на клітинки по 65 536 пікселів (близько парсека), а кількість, місце, назва й
  клас зір кожної клітинки рахуються з числа-зерна й номера клітинки. Те саме зерно завжди
  дає ту саму галактику, інше дає іншу.

  Щільність зір задана яскравістю фону в цій точці (диск, рукави, перемичка, ядро), а за краєм
  диска зір нема. Щільність навмисно знижена (не більше двох зір на клітинку), щоб зорі лишались
  помітними; справжня в кілька десятків разів більша. Частки спектральних класів наближені до
  відомих для Сонячного околу (більшість це червоні карлики).
}
unit vy_seed;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_galaxy;

const
  CellShift = 16;                  { клітинка 2^16 пікселів світу }
  PxPerPc = 64516.129;             { пікселів світу в парсеку (1 кпк = 64 516 129) }
  SeedMax = 2147483647;
  NearMax = 8;

type
  TStar = record
    WX, WY: Int64;                 { місце у світі, пікселі }
    Name: string[32];
    Cls: Char;                     { спектральний клас: O B A F G K M }
  end;
  TStarList = array of TStar;

var
  SeedValue: LongInt = 1;

function SeedApply(V: Int64): Boolean;
{ Зорі клітинки (CX, CY): від 0 до 2. }
function SeedCellStars(CX, CY: Int64; var Out: array of TStar): LongInt;
{ До NearMax найближчих зір до точки (X, Y) світу, від найближчої; повертає скільки знайдено. }
function SeedNearest(X, Y: Int64; var Out: array of TStar): LongInt;
{ Відстань від точки до зорі в десятих частках парсека. }
function SeedDistPc10(const S: TStar; X, Y: Int64): LongInt;
{ Рядок списку: назва, клас, відстань. }
function SeedLine(const S: TStar; X, Y: Int64): string;

implementation

uses
  Math, vy_os;

const
  SylCap: array[0..19] of string = (
    'Ба', 'Ве', 'Ґо', 'Да', 'Же', 'Зу', 'Ка', 'Ле', 'Ми', 'Но',
    'Па', 'Ре', 'Су', 'Та', 'Ху', 'Ці', 'Чо', 'Шу', 'Юр', 'Ян');
  SylLow: array[0..19] of string = (
    'ба', 'ве', 'ґо', 'да', 'же', 'зу', 'ка', 'ле', 'ми', 'но',
    'па', 'ре', 'су', 'та', 'ху', 'ці', 'чо', 'шу', 'юр', 'ян');
  SearchR = 40;                    { клітинок навколо точки в пошуку найближчих }

function SeedApply(V: Int64): Boolean;
begin
  SeedApply := (V >= 0) and (V <= SeedMax);
  if SeedApply then
    SeedValue := V;
end;

function Mix(A, B, C, D: Int64): QWord;
var
  H: QWord;
begin
  H := QWord(A) * QWord($9E3779B97F4A7C15);
  H := (H xor (H shr 30)) * QWord($BF58476D1CE4E5B9) xor QWord(B);
  H := (H xor (H shr 27)) * QWord($94D049BB133111EB) xor QWord(C) * QWord($C2B2AE3D27D4EB4F);
  H := (H xor (H shr 31)) * QWord($9E3779B97F4A7C15) xor QWord(D);
  H := (H xor (H shr 29)) * QWord($BF58476D1CE4E5B9);
  Mix := H xor (H shr 32);
end;

function ClassOf(H: LongWord): Char;
var
  K: LongInt;
begin
  K := H mod 1000;
  if K < 760 then ClassOf := 'M'
  else if K < 880 then ClassOf := 'K'
  else if K < 955 then ClassOf := 'G'
  else if K < 985 then ClassOf := 'F'
  else if K < 991 then ClassOf := 'A'
  else if K < 999 then ClassOf := 'B'
  else ClassOf := 'O';
end;

function NameOf(H: QWord): string;
var
  Syl: LongInt;
begin
  NameOf := SylCap[H mod 20];
  H := H shr 8;
  NameOf := NameOf + SylLow[H mod 20];
  H := H shr 8;
  Syl := (H and 3) mod 3;          { 0..2 додаткових складів }
  H := H shr 4;
  while Syl > 0 do
  begin
    NameOf := NameOf + SylLow[H mod 20];
    H := H shr 8;
    Dec(Syl);
  end;
end;

function SeedCellStars(CX, CY: Int64; var Out: array of TStar): LongInt;
var
  Lam, Right, Up, Rk: Double;
  N, K: LongInt;
  H, G: QWord;
  Mask: Int64;
begin
  SeedCellStars := 0;
  Right := ((CX shl CellShift) + (Int64(1) shl (CellShift - 1))) / PxPerKpc;
  Up := -(((CY shl CellShift) + (Int64(1) shl (CellShift - 1))) / PxPerKpc);
  Rk := Sqrt(Right * Right + Up * Up);
  if Rk > 15.5 then
    Exit;                          { за краєм диска зір нема }
  { яскравість фону плюс основа диска: між рукавами зорі теж є, лише рідші }
  Lam := GalaxyLum(Right, Up) + 0.6 * Exp(-Rk / 2.5);
  if Lam > 1.6 then
    Lam := 1.6;
  H := Mix(SeedValue, CX, CY, 1);
  N := Trunc(Lam);
  if (H and $FFFF) < Frac(Lam) * 65536.0 then
    Inc(N);
  if N > 2 then
    N := 2;
  Mask := (Int64(1) shl CellShift) - 1;
  for K := 0 to N - 1 do
  begin
    if SeedCellStars > High(Out) then
      Break;
    G := Mix(SeedValue, CX, CY, 10 + K);
    Out[SeedCellStars].WX := (CX shl CellShift) + Int64(G and Mask);
    Out[SeedCellStars].WY := (CY shl CellShift) + Int64((G shr 20) and Mask);
    Out[SeedCellStars].Cls := ClassOf(LongWord((G shr 40) and $FFFFFF));
    Out[SeedCellStars].Name := NameOf(Mix(SeedValue, CX, CY, 100 + K));
    Inc(SeedCellStars);
  end;
end;

function Dist2(const S: TStar; X, Y: Int64): Double;
var
  DX, DY: Double;
begin
  DX := S.WX - X;
  DY := S.WY - Y;
  Dist2 := DX * DX + DY * DY;
end;

function SeedNearest(X, Y: Int64; var Out: array of TStar): LongInt;
var
  CX0, CY0, CX, CY: Int64;
  Cell: array[0..1] of TStar;
  N, I, J, Cap: LongInt;
  T: TStar;
begin
  SeedNearest := 0;
  Cap := High(Out) + 1;
  if Cap > NearMax then
    Cap := NearMax;
  CX0 := X div (Int64(1) shl CellShift);
  CY0 := Y div (Int64(1) shl CellShift);
  if X < 0 then Dec(CX0);
  if Y < 0 then Dec(CY0);
  for CY := CY0 - SearchR to CY0 + SearchR do
    for CX := CX0 - SearchR to CX0 + SearchR do
    begin
      N := SeedCellStars(CX, CY, Cell);
      for I := 0 to N - 1 do
      begin
        if (SeedNearest = Cap) and (Dist2(Cell[I], X, Y) >= Dist2(Out[Cap - 1], X, Y)) then
          Continue;
        if SeedNearest < Cap then
        begin
          Out[SeedNearest] := Cell[I];
          Inc(SeedNearest);
        end
        else
          Out[Cap - 1] := Cell[I];
        J := SeedNearest - 1;
        while (J > 0) and (Dist2(Out[J], X, Y) < Dist2(Out[J - 1], X, Y)) do
        begin
          T := Out[J];
          Out[J] := Out[J - 1];
          Out[J - 1] := T;
          Dec(J);
        end;
      end;
    end;
end;

function SeedDistPc10(const S: TStar; X, Y: Int64): LongInt;
begin
  SeedDistPc10 := Round(Sqrt(Dist2(S, X, Y)) / PxPerPc * 10);
end;

function SeedLine(const S: TStar; X, Y: Int64): string;
var
  D: LongInt;
begin
  D := SeedDistPc10(S, X, Y);
  SeedLine := string(S.Name) + ' ' + S.Cls + '  ' + OsIntToStr(D div 10) + ',' + OsIntToStr(D mod 10) + ' пк';
end;

end.
