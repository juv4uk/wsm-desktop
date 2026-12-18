{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  "Зерно": генерац╕я з╕р нашо╖ галактики з одного числа (ADR 0022). Н╕чого не збер╕га╓ться:
  св╕т под╕лено на кл╕тинки по 65 536 п╕ксел╕в (близько парсека), а к╕льк╕сть, м╕сце, назва й
  клас з╕р кожно╖ кл╕тинки рахуються з числа-зерна й номера кл╕тинки. Те саме зерно завжди
  да╓ ту саму галактику, ╕нше да╓ ╕ншу.

  Щ╕льн╕сть з╕р задана яскрав╕стю фону в ц╕й точц╕ (диск, рукави, перемичка, ядро), а за кра╓м
  диска з╕р нема. Щ╕льн╕сть навмисно знижена (не б╕льше двох з╕р на кл╕тинку), щоб зор╕ лишались
  пом╕тними; справжня в к╕лька десятк╕в раз╕в б╕льша. Частки спектральних клас╕в наближен╕ до
  в╕домих для Сонячного околу (б╕льш╕сть це червон╕ карлики).
}
unit vy_seed;

{$mode objfpc}{$H+}

interface

uses
  vy_galaxy;

const
  CellShift = 16;                  { кл╕тинка 2^16 п╕ксел╕в св╕ту }
  PxPerPc = 64516.129;             { п╕ксел╕в св╕ту в парсеку (1 кпк = 64 516 129) }
  SeedMax = 2147483647;
  NearMax = 8;

type
  TStar = record
    WX, WY: Int64;                 { м╕сце у св╕т╕, п╕ксел╕ }
    Name: string[32];
    Cls: Char;                     { спектральний клас: O B A F G K M }
  end;
  TStarList = array of TStar;

var
  SeedValue: LongInt = 1;

function SeedApply(V: Int64): Boolean;
{ Зор╕ кл╕тинки (CX, CY): в╕д 0 до 2. }
function SeedCellStars(CX, CY: Int64; var Out: array of TStar): LongInt;
{ До NearMax найближчих з╕р до точки (X, Y) св╕ту, в╕д найближчо╖; поверта╓ ск╕льки знайдено. }
function SeedNearest(X, Y: Int64; var Out: array of TStar): LongInt;
{ В╕дстань в╕д точки до зор╕ в десятих частках парсека. }
function SeedDistPc10(const S: TStar; X, Y: Int64): LongInt;
{ Рядок списку: назва, клас, в╕дстань. }
function SeedLine(const S: TStar; X, Y: Int64): string;

implementation

uses
  Math, vy_os;

const
  SylCap: array[0..19] of string = (
    #$E2#$C1'', #$F7#$C5'', #$BD#$CF'', #$E4#$C1'', #$F6#$C5'', #$FA#$D5'', #$EB#$C1'', #$EC#$C5'', #$ED#$C9'', #$EE#$CF'',
    #$F0#$C1'', #$F2#$C5'', #$F3#$D5'', #$F4#$C1'', #$E8#$D5'', #$E3#$A6'', #$FE#$CF'', #$FB#$D5'', #$E0#$D2'', #$F1#$CE'');
  SylLow: array[0..19] of string = (
    #$C2#$C1'', #$D7#$C5'', #$AD#$CF'', #$C4#$C1'', #$D6#$C5'', #$DA#$D5'', #$CB#$C1'', #$CC#$C5'', #$CD#$C9'', #$CE#$CF'',
    #$D0#$C1'', #$D2#$C5'', #$D3#$D5'', #$D4#$C1'', #$C8#$D5'', #$C3#$A6'', #$DE#$CF'', #$DB#$D5'', #$C0#$D2'', #$D1#$CE'');
  SearchR = 40;                    { кл╕тинок навколо точки в пошуку найближчих }

function SeedApply(V: Int64): Boolean;
begin
  Result := (V >= 0) and (V <= SeedMax);
  if Result then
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
  Result := H xor (H shr 32);
end;

function ClassOf(H: LongWord): Char;
var
  K: LongInt;
begin
  K := H mod 1000;
  if K < 760 then Result := 'M'
  else if K < 880 then Result := 'K'
  else if K < 955 then Result := 'G'
  else if K < 985 then Result := 'F'
  else if K < 991 then Result := 'A'
  else if K < 999 then Result := 'B'
  else Result := 'O';
end;

function NameOf(H: QWord): string;
var
  Syl: LongInt;
begin
  Result := SylCap[H mod 20];
  H := H shr 8;
  Result := Result + SylLow[H mod 20];
  H := H shr 8;
  Syl := (H and 3) mod 3;          { 0..2 додаткових склад╕в }
  H := H shr 4;
  while Syl > 0 do
  begin
    Result := Result + SylLow[H mod 20];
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
  Result := 0;
  Right := ((CX shl CellShift) + (Int64(1) shl (CellShift - 1))) / PxPerKpc;
  Up := -(((CY shl CellShift) + (Int64(1) shl (CellShift - 1))) / PxPerKpc);
  Rk := Sqrt(Right * Right + Up * Up);
  if Rk > 15.5 then
    Exit;                          { за кра╓м диска з╕р нема }
  { яскрав╕сть фону плюс основа диска: м╕ж рукавами зор╕ теж ╓, лише р╕дш╕ }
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
    if Result > High(Out) then
      Break;
    G := Mix(SeedValue, CX, CY, 10 + K);
    Out[Result].WX := (CX shl CellShift) + Int64(G and Mask);
    Out[Result].WY := (CY shl CellShift) + Int64((G shr 20) and Mask);
    Out[Result].Cls := ClassOf(LongWord((G shr 40) and $FFFFFF));
    Out[Result].Name := NameOf(Mix(SeedValue, CX, CY, 100 + K));
    Inc(Result);
  end;
end;

function Dist2(const S: TStar; X, Y: Int64): Double;
var
  DX, DY: Double;
begin
  DX := S.WX - X;
  DY := S.WY - Y;
  Result := DX * DX + DY * DY;
end;

function SeedNearest(X, Y: Int64; var Out: array of TStar): LongInt;
var
  CX0, CY0, CX, CY: Int64;
  Cell: array[0..1] of TStar;
  N, I, J, Cap: LongInt;
  T: TStar;
begin
  Result := 0;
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
        if (Result = Cap) and (Dist2(Cell[I], X, Y) >= Dist2(Out[Cap - 1], X, Y)) then
          Continue;
        if Result < Cap then
        begin
          Out[Result] := Cell[I];
          Inc(Result);
        end
        else
          Out[Cap - 1] := Cell[I];
        J := Result - 1;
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
  Result := Round(Sqrt(Dist2(S, X, Y)) / PxPerPc * 10);
end;

function SeedLine(const S: TStar; X, Y: Int64): string;
var
  D: LongInt;
begin
  D := SeedDistPc10(S, X, Y);
  Result := string(S.Name) + ' ' + S.Cls + '  ' + OsIntToStr(D div 10) + ',' + OsIntToStr(D mod 10) + ' '#$D0#$CB'';
end;

end.
