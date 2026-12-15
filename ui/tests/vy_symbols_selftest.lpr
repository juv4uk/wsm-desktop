{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Самотест системних знаків дій 32×32.
  Перевіряє реальне малювання, межі, інверсію та масштаб 2×.
}
program vy_symbols_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_symbols;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    Inc(Failures);
  end;
end;

function CountBlack(const F: TFrame): LongInt;
var
  X, Y: LongInt;
begin
  Result := 0;
  for Y := 0 to FrameH(F) - 1 do
    for X := 0 to FrameW(F) - 1 do
      if FrameGet(F, X, Y) then
        Inc(Result);
end;

procedure CheckOneSymbol(Symbol: LongInt);
var
  Plain, Inverse, Scaled: TFrame;
  X, Y, DX, DY: LongInt;
  Exact, Same: Boolean;
begin
  Check('символ ' + IntToStr(Symbol) + ' має чорнило',
    (SymbolInkCount(Symbol) >= 12) and
    (SymbolInkCount(Symbol) < SymbolSize * SymbolSize));

  FrameInit(Plain, SymbolSize, SymbolSize);
  Check('символ ' + IntToStr(Symbol) + ' малюється',
    DrawSymbol(Plain, 0, 0, Symbol, False));
  Check('символ ' + IntToStr(Symbol) + ' має очікувану кількість пікселів',
    CountBlack(Plain) = SymbolInkCount(Symbol));

  FrameInit(Inverse, SymbolSize, SymbolSize);
  Check('символ ' + IntToStr(Symbol) + ' підтримує інверсію',
    DrawSymbol(Inverse, 0, 0, Symbol, True));
  Same := True;
  for Y := 0 to SymbolSize - 1 do
    for X := 0 to SymbolSize - 1 do
      if FrameGet(Plain, X, Y) = FrameGet(Inverse, X, Y) then
        Same := False;
  Check('символ ' + IntToStr(Symbol) + ' має точну інверсію 32×32', Same);

  FrameInit(Scaled, SymbolSize, SymbolSize);
  FrameInitScaled(Scaled, SymbolSize, SymbolSize, 2);
  DrawSymbol(Scaled, 0, 0, Symbol, False);
  Exact := True;
  for Y := 0 to SymbolSize - 1 do
    for X := 0 to SymbolSize - 1 do
      for DY := 0 to 1 do
        for DX := 0 to 1 do
          if FrameGet(Plain, X, Y) <>
             FrameGetPhys(Scaled, X * 2 + DX, Y * 2 + DY) then
            Exact := False;
  Check('символ ' + IntToStr(Symbol) + ' зберігає пікселі при масштабі 2×', Exact);
end;

var
  I: LongInt;
  F: TFrame;
  BeforeCount: LongInt;
begin
  if (ParamCount <> 1) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_symbols_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Словник системних дій ==');
  Check('полотно має 32 пікселі', SymbolSize = 32);
  Check('перший знак — Назад', SymbolName(SymbolBack) = 'Назад');
  Check('останній знак — Оновити', SymbolName(SymbolRefresh) = 'Оновити');
  Check('межа кількості — 12', SymbolCount = 12);
  Check('індекс -1 не має назви', SymbolName(-1) = '');
  Check('індекс за словником не має назви', SymbolName(SymbolCount) = '');
  Check('невідомий символ не має чорнила', SymbolInkCount(SymbolCount) = 0);

  WriteLn('== Реальне малювання кожного знака ==');
  for I := 0 to SymbolCount - 1 do
  begin
    WriteLn('  ', SymbolName(I));
    CheckOneSymbol(I);
  end;

  WriteLn('== Межі кадру й відмова ==');
  FrameInit(F, 16, 16);
  Check('обрізання за межами кадру безпечне',
    DrawSymbol(F, -8, -8, SymbolBack, False));
  Check('обрізаний знак залишив видимі пікселі', CountBlack(F) > 0);

  FrameInit(F, 32, 32);
  BeforeCount := CountBlack(F);
  Check('невідомий індекс відхиляється',
    not DrawSymbol(F, 0, 0, SymbolCount, False));
  Check('відхилений знак не змінює кадр',
    CountBlack(F) = BeforeCount);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
