{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест ромб╕чних ╕конок: малюнок ╕ маска силуету. }
program vy_icons_rhombic_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Failures := 0;

  Check(RhombicIconCount = 2, 'дв╕ ╕конки');
  Check(RhombicIconSize = 32, 'розм╕р 32');
  Check(RhombicIcons[0].Name = 'Л╕с', 'перша - Л╕с');
  Check(RhombicIcons[1].Name = 'Мак', 'друга - Мак');

  for I := 0 to RhombicIconCount - 1 do
  begin
    ArtInk := 0;
    MaskInk := 0;

    { Кожен рядок малюнка ╕ маски - р╕вно 32 символи з дозволених. }
    for R := 0 to RhombicIconSize - 1 do
    begin
      RowOk := Length(RhombicIcons[I].Art[R]) = RhombicIconSize;
      Check(RowOk, 'рядок малюнка ' + IntToStr(R) + ' ма╓ 32 символи');
      for C := 1 to Length(RhombicIcons[I].Art[R]) do
      begin
        Ch := RhombicIcons[I].Art[R][C];
        if not (Ch in ['#', '.', ' ']) then
          Check(False, 'недозволений символ у малюнку');
        if Ch = '#' then
          Inc(ArtInk);
      end;

      Check(Length(RhombicIcons[I].Mask[R]) = RhombicIconSize,
        'рядок маски ' + IntToStr(R) + ' ма╓ 32 символи');
      for C := 1 to Length(RhombicIcons[I].Mask[R]) do
      begin
        Ch := RhombicIcons[I].Mask[R][C];
        if not (Ch in ['#', ' ']) then
          Check(False, 'маска м╕стить лише # ╕ проб╕л');
        if Ch = '#' then
          Inc(MaskInk);
      end;
    end;

    { Малюнок не порожн╕й. }
    Check(ArtInk > 0, 'малюнок ' + RhombicIcons[I].Name + ' не порожн╕й');

    { Маска - ромб: чверть площ╕ квадрата, тобто близько половини в╕д 1024. }
    Check((MaskInk > 400) and (MaskInk < 600),
      'маска ' + RhombicIcons[I].Name + ' за площею схожа на ромб');

    { Ромб: центральний рядок найширший, верхн╕й ╕ нижн╕й - найвужч╕. }
    Check(Pos('#', RhombicIcons[I].Mask[16]) > 0, 'центр маски заповнений');
    Check(RhombicIcons[I].Mask[0][1] = ' ', 'кут маски прозорий');
    Check(RhombicIcons[I].Mask[0][32] = ' ', 'правий кут маски прозорий');
    Check(RhombicIcons[I].Mask[31][1] = ' ', 'нижн╕й л╕вий кут прозорий');
    Check(RhombicIcons[I].Mask[31][32] = ' ', 'нижн╕й правий кут прозорий');
  end;

  WriteLn('vy_icons_rhombic selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
