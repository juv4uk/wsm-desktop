{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Орнамент SENS як фон столу.

  Орнамент це відображення програми SENS через її канонічний потік T5M (специфікація
  SENS-UA-TRICOLOR-0.1 у репозиторії sens). Фізичний .sens це байти 0..242, у кожному п'ять
  тритів за основою 3 (старший перший). Один трит це одна позиція "сектора"; позиції йдуть
  від центру назовні рядками (рядок r має r+1 позицій), а сім інших секторів це дзеркала.
  Трит 0 чорний, 1 червоний, 2 білий; усе після останнього триту біле.

  Тут орнамент не малюється наперед: для будь-якої точки обчислюється її трит зворотним
  відображенням (точка -> орбіта -> номер триту). Це дає той самий результат, що й пряме
  малювання орбіт у переглядачі SENS, і не потребує пам'яті під картинку.

  Дані: байти lib/compiler-nucleus.sens (ядро компілятора SENS), див. vy_ornament_data.inc.
}
unit vy_ornament;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

interface

const
  OrnBlack = 0;
  OrnRed = 1;
  OrnWhite = 2;

{ Сторона орнаменту в точках (парна). }
function OrnamentSide: LongInt;
{ Скільки справжніх тритів у програмі (без кінцевого доповнення). }
function OrnamentTritCount: LongInt;
{ Трит у точці PX, PY (0..Side-1); за межами 2. }
function OrnamentTritAt(PX, PY: LongInt): LongInt;
{ Трит у точці безкінечної площини: орнамент відбивається від своїх країв, тож без швів. }
function OrnamentTritWorld(OX, OY: Int64): LongInt;

implementation

const
  OrnData: array[0..37185] of Byte = (
    {$I vy_ornament_data.inc}
  );
  Pow3: array[0..4] of LongInt = (81, 27, 9, 3, 1);   { розряди байта, старший перший }

var
  Count: LongInt = 0;
  Side: LongInt = 0;
  Ready: Boolean = False;

{ Трит із номером Index у потоці (без перевірки меж). }
function RawTrit(Index: LongInt): LongInt;
begin
  Result := (OrnData[Index div 5] div Pow3[Index mod 5]) mod 3;
end;

procedure Prepare;
var
  N: LongInt;
  Tail: LongInt;
  H: Int64;
begin
  if Ready then
    Exit;
  N := Length(OrnData) * 5;
  Tail := 0;
  while (N > 0) and (Tail < 4) and (RawTrit(N - 1) = 2) do
  begin
    Dec(N);
    Inc(Tail);
  end;
  Count := N;
  H := 1;                                   { найменше n, що n(n+1)/2 >= число тритів }
  while H * (H + 1) div 2 < Count do
    Inc(H);
  Side := LongInt(H * 2);
  Ready := True;
end;

function OrnamentSide: LongInt;
begin
  Prepare;
  Result := Side;
end;

function OrnamentTritCount: LongInt;
begin
  Prepare;
  Result := Count;
end;

function OrnamentTritAt(PX, PY: LongInt): LongInt;
var
  DX, DY, Hi, Lo: Int64;
  Row, Col, Index: Int64;
begin
  Prepare;
  if (PX < 0) or (PY < 0) or (PX >= Side) or (PY >= Side) then
    Exit(OrnWhite);
  DX := Abs(2 * Int64(PX) + 1 - Side);       { відстань від центру в півточках, завжди непарна }
  DY := Abs(2 * Int64(PY) + 1 - Side);
  if DX > DY then
  begin
    Hi := DX;
    Lo := DY;
  end
  else
  begin
    Hi := DY;
    Lo := DX;
  end;
  Row := (Hi - 1) div 2;                     { рядок і стовпець сектора: стовпець не більший за рядок }
  Col := (Lo - 1) div 2;
  Index := Row * (Row + 1) div 2 + Col;
  if Index >= Count then
    Exit(OrnWhite);
  Result := RawTrit(LongInt(Index));
end;

function Reflect(V: Int64; Period: LongInt): LongInt;
var
  M: Int64;
begin
  M := V mod (2 * Int64(Period));
  if M < 0 then
    M := M + 2 * Int64(Period);
  if M >= Period then
    M := 2 * Int64(Period) - 1 - M;
  Result := LongInt(M);
end;

function OrnamentTritWorld(OX, OY: Int64): LongInt;
begin
  Prepare;
  { центр орнаменту в початку площини: зсуваємо на половину сторони }
  Result := OrnamentTritAt(Reflect(OX + Side div 2, Side), Reflect(OY + Side div 2, Side));
end;

end.
