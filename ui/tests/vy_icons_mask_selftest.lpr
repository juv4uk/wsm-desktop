{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест DrawMaskedIcon: малюнок видно лише там, де в масц╕ '#'. }
program vy_icons_mask_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_frame, vy_icons;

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

const
  Art: array[0..3] of string = (
    '####',
    '####',
    '####',
    '####');
  Mask: array[0..3] of string = (
    ' ## ',
    '####',
    '####',
    ' ## ');

var
  F: TFrame;
  R, C: LongInt;
begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Failures := 0;

  FrameInit(F, 32, 32);

  { 1. Маска звужу╓ силует: кути прозор╕, центр чорний. }
  DrawMaskedIcon(F, 0, 0, Art, Mask, False);
  Check(not FrameGet(F, 0, 0), 'л╕вий верхн╕й кут прозорий (маска)');
  Check(not FrameGet(F, 3, 0), 'правий верхн╕й кут прозорий (маска)');
  Check(not FrameGet(F, 0, 3), 'л╕вий нижн╕й кут прозорий (маска)');
  Check(not FrameGet(F, 3, 3), 'правий нижн╕й кут прозорий (маска)');
  Check(FrameGet(F, 1, 1), 'центр чорний (малюнок ╕ маска)');

  { 2. Inverse м╕ня╓ чорне на б╕ле. }
  FrameInit(F, 32, 32);
  DrawMaskedIcon(F, 0, 0, Art, Mask, True);
  Check(not FrameGet(F, 1, 1), 'inverse: центр б╕лий');

  { 3. Рядок 0 маски - ' ## ': видно лише стовпц╕ 1 ╕ 2. }
  FrameInit(F, 32, 32);
  DrawMaskedIcon(F, 0, 0, Art, Mask, False);
  Check(FrameGet(F, 1, 0), 'рядок 0, стовпець 1 видно');
  Check(FrameGet(F, 2, 0), 'рядок 0, стовпець 2 видно');
  Check(not FrameGet(F, 0, 0), 'рядок 0, стовпець 0 не видно');
  Check(not FrameGet(F, 3, 0), 'рядок 0, стовпець 3 не видно');

  WriteLn('vy_icons_mask selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
