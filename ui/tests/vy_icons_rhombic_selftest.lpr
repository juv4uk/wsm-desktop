{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест ромбічних іконок: малюнок і маска силуету. }
program vy_icons_rhombic_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_icons_rhombic;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

var
  I, R, C: LongInt;
  ArtInk, MaskInk: LongInt;
  RowOk: Boolean;
  Ch: Char;
begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Failures := 0;

  Check(RhombicIconCount = 2, 'дві іконки');
  Check(RhombicIconSize = 32, 'розмір 32');
  Check(RhombicIcons[0].Name = 'Ліс', 'перша - Ліс');
  Check(RhombicIcons[1].Name = 'Мак', 'друга - Мак');

  for I := 0 to RhombicIconCount - 1 do
  begin
    ArtInk := 0;
    MaskInk := 0;

    { Кожен рядок малюнка і маски - рівно 32 символи з дозволених. }
    for R := 0 to RhombicIconSize - 1 do
    begin
      RowOk := Length(RhombicIcons[I].Art[R]) = RhombicIconSize;
      Check(RowOk, 'рядок малюнка ' + IntToStr(R) + ' має 32 символи');
      for C := 1 to Length(RhombicIcons[I].Art[R]) do
      begin
        Ch := RhombicIcons[I].Art[R][C];
        if not (Ch in ['#', '.', ' ']) then
          Check(False, 'недозволений символ у малюнку');
        if Ch = '#' then
          Inc(ArtInk);
      end;

      Check(Length(RhombicIcons[I].Mask[R]) = RhombicIconSize,
        'рядок маски ' + IntToStr(R) + ' має 32 символи');
      for C := 1 to Length(RhombicIcons[I].Mask[R]) do
      begin
        Ch := RhombicIcons[I].Mask[R][C];
        if not (Ch in ['#', ' ']) then
          Check(False, 'маска містить лише # і пробіл');
        if Ch = '#' then
          Inc(MaskInk);
      end;
    end;

    { Малюнок не порожній. }
    Check(ArtInk > 0, 'малюнок ' + RhombicIcons[I].Name + ' не порожній');

    { Маска - ромб: чверть площі квадрата, тобто близько половини від 1024. }
    Check((MaskInk > 400) and (MaskInk < 600),
      'маска ' + RhombicIcons[I].Name + ' за площею схожа на ромб');

    { Ромб: центральний рядок найширший, верхній і нижній - найвужчі. }
    Check(Pos('#', RhombicIcons[I].Mask[16]) > 0, 'центр маски заповнений');
    Check(RhombicIcons[I].Mask[0][1] = ' ', 'кут маски прозорий');
    Check(RhombicIcons[I].Mask[0][32] = ' ', 'правий кут маски прозорий');
    Check(RhombicIcons[I].Mask[31][1] = ' ', 'нижній лівий кут прозорий');
    Check(RhombicIcons[I].Mask[31][32] = ' ', 'нижній правий кут прозорий');
  end;

  WriteLn('vy_icons_rhombic selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
