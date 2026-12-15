{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Системні знаки дій, окремі від предметних значків робочого столу.

  Контракт першої серії:
    * полотно 32×32 логічні пікселі;
    * один біт чорнила, решта прозора;
    * малювання цілочислове й детерміноване;
    * Inverse малює чорне поле з білим знаком для вибраного стану;
    * жодних сторонніх зображень або шрифтів.

  Це окремий словник дій: додавання символів не змінює IconCount,
  індекси програм, розкладку столу чи формат налаштувань desk.icons.
}
unit vy_symbols;

{$mode objfpc}{$H+}

interface

uses
  vy_frame;

const
  SymbolSize = 32;
  SymbolCount = 12;

  SymbolBack = 0;
  SymbolForward = 1;
  SymbolUp = 2;
  SymbolDown = 3;
  SymbolAccept = 4;
  SymbolCancel = 5;
  SymbolAdd = 6;
  SymbolRemove = 7;
  SymbolInfo = 8;
  SymbolWarning = 9;
  SymbolSearch = 10;
  SymbolRefresh = 11;

{ Українська назва дії; для індексу поза словником повертає порожній рядок. }
function SymbolName(Symbol: LongInt): string;

{ Кількість чорних пікселів у символі; для невідомого індексу повертає нуль. }
function SymbolInkCount(Symbol: LongInt): LongInt;

{ Малює знак у точці X,Y. Inverse=true заповнює квадрат 32×32 чорним
  і залишає сам знак білим. Повертає False, якщо індекс невідомий. }
function DrawSymbol(var F: TFrame; X, Y, Symbol: LongInt;
  Inverse: Boolean = False): Boolean;

implementation

procedure HStroke(var F: TFrame; X1, X2, Y: LongInt);
begin
  HLine(F, X1, X2 + 1, Y, True);
  HLine(F, X1, X2 + 1, Y + 1, True);
end;

procedure VStroke(var F: TFrame; X, Y1, Y2: LongInt);
begin
  VLine(F, X, Y1, Y2 + 1, True);
  VLine(F, X + 1, Y1, Y2 + 1, True);
end;

procedure ThickDiag(var F: TFrame; X1, Y1, X2, Y2, DX, DY: LongInt);
begin
  LineF(F, X1, Y1, X2, Y2, True);
  LineF(F, X1 + DX, Y1 + DY, X2 + DX, Y2 + DY, True);
end;

procedure Ring(var F: TFrame; CX, CY, Radius, Thickness: LongInt;
  OpenUpperRight: Boolean = False);
var
  X, Y, DX, DY, Distance2, Outer2, Inner2: LongInt;
begin
  Outer2 := Radius * Radius;
  Inner2 := (Radius - Thickness) * (Radius - Thickness);
  for Y := CY - Radius to CY + Radius do
    for X := CX - Radius to CX + Radius do
    begin
      DX := X - CX;
      DY := Y - CY;
      Distance2 := DX * DX + DY * DY;
      if (Distance2 > Outer2) or (Distance2 < Inner2) then
        Continue;
      if OpenUpperRight and (X > CX + 2) and (Y < CY - 2) then
        Continue;
      FrameSet(F, X, Y, True);
    end;
end;

procedure PaintBack(var F: TFrame);
begin
  HStroke(F, 8, 27, 15);
  ThickDiag(F, 5, 16, 15, 6, 1, 0);
  ThickDiag(F, 5, 16, 15, 26, 1, 0);
end;

procedure PaintForward(var F: TFrame);
begin
  HStroke(F, 4, 23, 15);
  ThickDiag(F, 17, 6, 27, 16, -1, 0);
  ThickDiag(F, 17, 26, 27, 16, -1, 0);
end;

procedure PaintUp(var F: TFrame);
begin
  VStroke(F, 15, 8, 27);
  ThickDiag(F, 16, 5, 6, 15, 0, 1);
  ThickDiag(F, 16, 5, 26, 15, 0, 1);
end;

procedure PaintDown(var F: TFrame);
begin
  VStroke(F, 15, 4, 23);
  ThickDiag(F, 6, 17, 16, 27, 0, -1);
  ThickDiag(F, 26, 17, 16, 27, 0, -1);
end;

procedure PaintAccept(var F: TFrame);
begin
  ThickDiag(F, 5, 17, 13, 25, 0, -1);
  ThickDiag(F, 13, 25, 27, 7, 1, 0);
end;

procedure PaintCancel(var F: TFrame);
begin
  ThickDiag(F, 7, 7, 25, 25, 1, 0);
  ThickDiag(F, 25, 7, 7, 25, 1, 0);
end;

procedure PaintAdd(var F: TFrame);
begin
  HStroke(F, 6, 25, 15);
  VStroke(F, 15, 6, 25);
end;

procedure PaintRemove(var F: TFrame);
begin
  HStroke(F, 6, 25, 15);
end;

procedure PaintInfo(var F: TFrame);
begin
  Ring(F, 16, 16, 12, 2);
  HStroke(F, 15, 16, 8);
  VStroke(F, 15, 13, 24);
  HStroke(F, 12, 19, 24);
end;

procedure PaintWarning(var F: TFrame);
begin
  ThickDiag(F, 16, 4, 28, 26, 1, 0);
  ThickDiag(F, 28, 26, 4, 26, 0, -1);
  ThickDiag(F, 4, 26, 16, 4, -1, 0);
  VStroke(F, 15, 11, 19);
  HStroke(F, 15, 16, 23);
end;

procedure PaintSearch(var F: TFrame);
begin
  Ring(F, 13, 13, 9, 2);
  ThickDiag(F, 19, 19, 28, 28, 0, 1);
end;

procedure PaintRefresh(var F: TFrame);
begin
  Ring(F, 16, 16, 11, 2, True);
  { Відкрита дуга завершується виразною стрілкою за годинниковою стрілкою. }
  ThickDiag(F, 19, 5, 27, 5, 0, 1);
  ThickDiag(F, 27, 5, 23, 12, -1, 0);
end;

procedure PaintSymbol(var F: TFrame; Symbol: LongInt);
begin
  case Symbol of
    SymbolBack: PaintBack(F);
    SymbolForward: PaintForward(F);
    SymbolUp: PaintUp(F);
    SymbolDown: PaintDown(F);
    SymbolAccept: PaintAccept(F);
    SymbolCancel: PaintCancel(F);
    SymbolAdd: PaintAdd(F);
    SymbolRemove: PaintRemove(F);
    SymbolInfo: PaintInfo(F);
    SymbolWarning: PaintWarning(F);
    SymbolSearch: PaintSearch(F);
    SymbolRefresh: PaintRefresh(F);
  end;
end;

function SymbolName(Symbol: LongInt): string;
const
  Names: array[0..SymbolCount - 1] of string = (
    'Назад', 'Далі', 'Вгору', 'Вниз',
    'Підтвердити', 'Скасувати', 'Додати', 'Вилучити',
    'Інформація', 'Увага', 'Пошук', 'Оновити'
  );
begin
  if (Symbol < 0) or (Symbol >= SymbolCount) then
    Exit('');
  Result := Names[Symbol];
end;

function SymbolInkCount(Symbol: LongInt): LongInt;
var
  Art: TFrame;
  X, Y: LongInt;
begin
  Result := 0;
  if (Symbol < 0) or (Symbol >= SymbolCount) then
    Exit;
  FrameInit(Art, SymbolSize, SymbolSize);
  PaintSymbol(Art, Symbol);
  for Y := 0 to SymbolSize - 1 do
    for X := 0 to SymbolSize - 1 do
      if FrameGet(Art, X, Y) then
        Inc(Result);
end;

function DrawSymbol(var F: TFrame; X, Y, Symbol: LongInt;
  Inverse: Boolean): Boolean;
var
  Art: TFrame;
  Col, Row: LongInt;
  Black: Boolean;
begin
  Result := (Symbol >= 0) and (Symbol < SymbolCount);
  if not Result then
    Exit;

  FrameInit(Art, SymbolSize, SymbolSize);
  PaintSymbol(Art, Symbol);
  for Row := 0 to SymbolSize - 1 do
    for Col := 0 to SymbolSize - 1 do
    begin
      Black := FrameGet(Art, Col, Row);
      if Inverse then
        FrameSet(F, X + Col, Y + Row, not Black)
      else if Black then
        FrameSet(F, X + Col, Y + Row, True);
    end;
end;

end.
