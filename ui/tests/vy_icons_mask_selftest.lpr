{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест DrawMaskedIcon: малюнок видно лише там, де в масці '#'. }
program vy_icons_mask_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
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
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Failures := 0;

  FrameInit(F, 32, 32);

  { 1. Маска звужує силует: кути прозорі, центр чорний. }
  DrawMaskedIcon(F, 0, 0, Art, Mask, False);
  Check(not FrameGet(F, 0, 0), 'лівий верхній кут прозорий (маска)');
  Check(not FrameGet(F, 3, 0), 'правий верхній кут прозорий (маска)');
  Check(not FrameGet(F, 0, 3), 'лівий нижній кут прозорий (маска)');
  Check(not FrameGet(F, 3, 3), 'правий нижній кут прозорий (маска)');
  Check(FrameGet(F, 1, 1), 'центр чорний (малюнок і маска)');

  { 2. Inverse міняє чорне на біле. }
  FrameInit(F, 32, 32);
  DrawMaskedIcon(F, 0, 0, Art, Mask, True);
  Check(not FrameGet(F, 1, 1), 'inverse: центр білий');

  { 3. Рядок 0 маски - ' ## ': видно лише стовпці 1 і 2. }
  FrameInit(F, 32, 32);
  DrawMaskedIcon(F, 0, 0, Art, Mask, False);
  Check(FrameGet(F, 1, 0), 'рядок 0, стовпець 1 видно');
  Check(FrameGet(F, 2, 0), 'рядок 0, стовпець 2 видно');
  Check(not FrameGet(F, 0, 0), 'рядок 0, стовпець 0 не видно');
  Check(not FrameGet(F, 3, 0), 'рядок 0, стовпець 3 не видно');

  WriteLn('vy_icons_mask selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
