{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест ромб╕чних ╕конок: малюнок ╕ маска силуету. }
program vy_icons_rhombic_selftest;

{$mode objfpc}{$H+}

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
  Failures := 0;

  Check(RhombicIconCount = 2, #$C4#$D7#$A6' '#$A6#$CB#$CF#$CE#$CB#$C9'');
  Check(RhombicIconSize = 32, #$D2#$CF#$DA#$CD#$A6#$D2' 32');
  Check(RhombicIcons[0].Name = #$EC#$A6#$D3'', #$D0#$C5#$D2#$DB#$C1' - '#$EC#$A6#$D3'');
  Check(RhombicIcons[1].Name = #$ED#$C1#$CB'', #$C4#$D2#$D5#$C7#$C1' - '#$ED#$C1#$CB'');

  for I := 0 to RhombicIconCount - 1 do
  begin
    ArtInk := 0;
    MaskInk := 0;

    { Кожен рядок малюнка ╕ маски - р╕вно 32 символи з дозволених. }
    for R := 0 to RhombicIconSize - 1 do
    begin
      RowOk := Length(RhombicIcons[I].Art[R]) = RhombicIconSize;
      Check(RowOk, #$D2#$D1#$C4#$CF#$CB' '#$CD#$C1#$CC#$C0#$CE#$CB#$C1' ' + IntToStr(R) + ' '#$CD#$C1#$A4' 32 '#$D3#$C9#$CD#$D7#$CF#$CC#$C9'');
      for C := 1 to Length(RhombicIcons[I].Art[R]) do
      begin
        Ch := RhombicIcons[I].Art[R][C];
        if not (Ch in ['#', '.', ' ']) then
          Check(False, #$CE#$C5#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$C9#$CA' '#$D3#$C9#$CD#$D7#$CF#$CC' '#$D5' '#$CD#$C1#$CC#$C0#$CE#$CB#$D5'');
        if Ch = '#' then
          Inc(ArtInk);
      end;

      Check(Length(RhombicIcons[I].Mask[R]) = RhombicIconSize,
        #$D2#$D1#$C4#$CF#$CB' '#$CD#$C1#$D3#$CB#$C9' ' + IntToStr(R) + ' '#$CD#$C1#$A4' 32 '#$D3#$C9#$CD#$D7#$CF#$CC#$C9'');
      for C := 1 to Length(RhombicIcons[I].Mask[R]) do
      begin
        Ch := RhombicIcons[I].Mask[R][C];
        if not (Ch in ['#', ' ']) then
          Check(False, #$CD#$C1#$D3#$CB#$C1' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$CC#$C9#$DB#$C5' # '#$A6' '#$D0#$D2#$CF#$C2#$A6#$CC'');
        if Ch = '#' then
          Inc(MaskInk);
      end;
    end;

    { Малюнок не порожн╕й. }
    Check(ArtInk > 0, #$CD#$C1#$CC#$C0#$CE#$CF#$CB' ' + RhombicIcons[I].Name + ' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'');

    { Маска - ромб: чверть площ╕ квадрата, тобто близько половини в╕д 1024. }
    Check((MaskInk > 400) and (MaskInk < 600),
      #$CD#$C1#$D3#$CB#$C1' ' + RhombicIcons[I].Name + ' '#$DA#$C1' '#$D0#$CC#$CF#$DD#$C5#$C0' '#$D3#$C8#$CF#$D6#$C1' '#$CE#$C1' '#$D2#$CF#$CD#$C2'');

    { Ромб: центральний рядок найширший, верхн╕й ╕ нижн╕й - найвужч╕. }
    Check(Pos('#', RhombicIcons[I].Mask[16]) > 0, #$C3#$C5#$CE#$D4#$D2' '#$CD#$C1#$D3#$CB#$C9' '#$DA#$C1#$D0#$CF#$D7#$CE#$C5#$CE#$C9#$CA'');
    Check(RhombicIcons[I].Mask[0][1] = ' ', #$CB#$D5#$D4' '#$CD#$C1#$D3#$CB#$C9' '#$D0#$D2#$CF#$DA#$CF#$D2#$C9#$CA'');
    Check(RhombicIcons[I].Mask[0][32] = ' ', #$D0#$D2#$C1#$D7#$C9#$CA' '#$CB#$D5#$D4' '#$CD#$C1#$D3#$CB#$C9' '#$D0#$D2#$CF#$DA#$CF#$D2#$C9#$CA'');
    Check(RhombicIcons[I].Mask[31][1] = ' ', #$CE#$C9#$D6#$CE#$A6#$CA' '#$CC#$A6#$D7#$C9#$CA' '#$CB#$D5#$D4' '#$D0#$D2#$CF#$DA#$CF#$D2#$C9#$CA'');
    Check(RhombicIcons[I].Mask[31][32] = ' ', #$CE#$C9#$D6#$CE#$A6#$CA' '#$D0#$D2#$C1#$D7#$C9#$CA' '#$CB#$D5#$D4' '#$D0#$D2#$CF#$DA#$CF#$D2#$C9#$CA'');
  end;

  WriteLn('vy_icons_rhombic selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7'');
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(Failures);
end.
