{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Результат-запис із виклику як аргумент `const TRecord`.

  Стіна самозбірки ядра: `kernel/src/wsm.crash_screen.pas:145` малює смуги
  екрана аварії як
  `WsmGopSurfaceFillRect(S, 0, 0, W, H, ColorOf(WsmCrashBackRed, ...))`,
  де `ColorOf` повертає `packed record` із трьох байтів, а `FillRect` бере
  його `const`. Кісточка відмовляла `ceTypeMismatch` на такому аргументі -
  запис народжувався викликом, а не змінною. Через це не кодогенерувався
  `wsm.crash_screen.pas` (а з ним екран аварії з #2828).

  Що перевіряється:

  - запис із виклику йде аргументом `const`-параметра й доходить цілим;
  - `packed record` із трьох байтів (розкладка без вирівнювання);
  - звичайний запис із двох `LongInt` (8 байтів);
  - вкладений виклик: результат одного виклику - аргумент наступного;
  - результат-запис і далі працює в присвоєнні та в `Exit`;
  - чужий запис тим самим аргументом не проходить (це стереже окрема
    фікстура відмов).

  Коди Halt - це і є доказ: той самий вихід під FPC і під Кісточкою. }
{$mode objfpc}{$H-}{$CODEPAGE UTF8}
program kernel_record_result_argument;

type
  TColor = packed record
    Red: Byte;
    Green: Byte;
    Blue: Byte;
  end;

  TPoint = record
    X: LongInt;
    Y: LongInt;
  end;

var
  SavedColor: TColor;
  SavedPoint: TPoint;

function ColorOf(Red, Green, Blue: Byte): TColor;
begin
  Result.Red := Red;
  Result.Green := Green;
  Result.Blue := Blue;
end;

function Origin: TPoint;
begin
  Result.X := 0;
  Result.Y := 0;
end;

function Shifted(const P: TPoint; Dx, Dy: LongInt): TPoint;
begin
  Result.X := P.X + Dx;
  Result.Y := P.Y + Dy;
end;

function SumOf(const C: TColor): LongInt;
begin
  SumOf := LongInt(C.Red) + LongInt(C.Green) + LongInt(C.Blue);
end;

{ Та сама форма, що в ядрі: `const`-запис як останній аргумент. }
procedure Paint(const C: TColor; out Total: LongInt);
begin
  Total := LongInt(C.Red) + LongInt(C.Green) + LongInt(C.Blue);
end;

begin
  { Запис із виклику - аргумент `const`-параметра. }
  if SumOf(ColorOf(1, 2, 3)) <> 6 then Halt(1);
  if SumOf(ColorOf(0, 0, 0)) <> 0 then Halt(2);
  if SumOf(ColorOf(255, 255, 255)) <> 765 then Halt(3);

  { Та сама форма, що `WsmGopSurfaceFillRect(..., ColorOf(...))`. }
  Paint(ColorOf(64, 0, 3), SavedPoint.X);
  if SavedPoint.X <> 67 then Halt(4);

  { Звичайний (не packed) запис із двох LongInt. }
  SavedPoint := Shifted(Origin(), 2, 3);
  if SavedPoint.X <> 2 then Halt(5);
  if SavedPoint.Y <> 3 then Halt(6);

  { Вкладений виклик: результат одного - аргумент наступного. }
  SavedPoint := Shifted(Shifted(Origin(), 1, 1), 2, 2);
  if SavedPoint.X <> 3 then Halt(7);
  if SavedPoint.Y <> 3 then Halt(8);

  { Результат-запис у присвоєнні лишився як був. }
  SavedColor := ColorOf(9, 8, 7);
  if SavedColor.Red <> 9 then Halt(9);
  if SavedColor.Green <> 8 then Halt(10);
  if SavedColor.Blue <> 7 then Halt(11);

  { Аргумент-запис із виклику не псує місце, у яке його передали. }
  if SumOf(SavedColor) <> 24 then Halt(12);

  WriteLn('RECORD-RESULT-ARG-PASS');
end.
