{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 VOLNOSTI authors }
{ Перевіряє малювальне ядро проти окремого замороженого піксельного еталона. }
program icon_generator_selftest;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  SysUtils, icon_generator_core;

{$I icon_generator_golden.inc}

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Condition: Boolean; const MessageText: string);
begin
  Inc(Checks);
  if not Condition then
  begin
    Inc(Failures);
    WriteLn('FAIL ', MessageText);
  end;
end;

procedure TestPythonRounding;
begin
  Check(PythonRoundEven(2.5) = 2, 'Python round: 2.5 → 2');
  Check(PythonRoundEven(3.5) = 4, 'Python round: 3.5 → 4');
  Check(PythonRoundEven(-2.5) = -2, 'Python round: -2.5 → -2');
  Check(PythonRoundEven(-3.5) = -4, 'Python round: -3.5 → -4');
  Check(PythonRoundEven(2.49) = 2, 'Python round: 2.49 → 2');
  Check(PythonRoundEven(2.51) = 3, 'Python round: 2.51 → 3');
end;

procedure TestPolicy;
var
  I: LongInt;
begin
  for I := 0 to IconCount - 1 do
    Check(IconDitherEnabled(I) = IconDitherEnabledGolden[I],
      'політика дизерингу: ' + IconTitle(I));
  Check(not IconDitherEnabled(-1), 'індекс політики -1 відхиляється');
  Check(not IconDitherEnabled(IconCount), 'індекс політики за межею відхиляється');
  Check(IconTitle(-1) = '', 'назва невідомого індексу порожня');
  Check(IconTitle(IconCount) = '', 'назва індексу за межею порожня');
end;

procedure TestRowsAgainstGolden;
var
  Flat, Mixed: TIconSet;
  I, Y, X: LongInt;
  FlatRow, MixedRow: string;
begin
  BuildIconSets(Flat, Mixed);
  for I := 0 to IconCount - 1 do
  begin
    Check(IconTitle(I) = GoldenIconNames[I],
      'порядок/назва значка ' + IntToStr(I));
    for Y := 0 to IconSize - 1 do
    begin
      FlatRow := Flat[I][Y];
      MixedRow := Mixed[I][Y];
      Check(Length(FlatRow) = IconSize,
        'плаский рядок має 32 пікселі: ' + IconTitle(I) + '/' + IntToStr(Y));
      Check(Length(MixedRow) = IconSize,
        'змішаний рядок має 32 пікселі: ' + IconTitle(I) + '/' + IntToStr(Y));
      Check(FlatRow = IconArtGolden[I, Y],
        'плаский еталон: ' + IconTitle(I) + '/' + IntToStr(Y));
      Check(MixedRow = IconArtDitherGolden[I, Y],
        'змішаний еталон: ' + IconTitle(I) + '/' + IntToStr(Y));
      for X := 1 to Length(FlatRow) do
        Check(FlatRow[X] in ['#', '.', ' '],
          'допустимий плаский символ: ' + IconTitle(I));
      for X := 1 to Length(MixedRow) do
        Check(MixedRow[X] in ['#', '.', ' '],
          'допустимий змішаний символ: ' + IconTitle(I));
    end;
  end;
end;

procedure TestFlatIconsUnchanged;
var
  Flat, Mixed: TIconSet;
  I, Y: LongInt;
begin
  BuildIconSets(Flat, Mixed);
  for I := 0 to IconCount - 1 do
    if not IconDitherEnabled(I) then
      for Y := 0 to IconSize - 1 do
        Check(Flat[I][Y] = Mixed[I][Y],
          'плаский значок не змінюється: ' + IconTitle(I));
end;

begin
  TestPythonRounding;
  TestPolicy;
  TestRowsAgainstGolden;
  TestFlatIconsUnchanged;
  if Failures <> 0 then
  begin
    WriteLn('FAIL: ', Failures, ' із ', Checks, ' перевірок');
    Halt(1);
  end;
  WriteLn('PASS: ', Checks, ' перевірок; 14 значків відповідають frozen golden');
end.
