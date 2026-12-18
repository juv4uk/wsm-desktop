{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Переглядач досл╕дних укра╖нських "з" на с╕тц╕ 16x16.
  Показу╓ координати, матриц╕, к╕льк╕сть п╕ксел╕в ╕ 4-зв'язн╕ компоненти.
  --selftest перев╕ря╓ геометр╕ю; --pbm FILE запису╓ контактний аркуш PBM.
}
program ukr_ze_16x16_render;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, ukr_ze_16x16_study;

const
  PanelWidth = 16;
  PanelGap = 1;
  PanelCount = 3;
  CanvasWidth = PanelWidth * PanelCount + PanelGap * (PanelCount - 1);

  BlankGlyph: TZeBitmap16 = (
    '................', '................', '................', '................',
    '................', '................', '................', '................',
    '................', '................', '................', '................',
    '................', '................', '................', '................'
  );

  SplitGlyph: TZeBitmap16 = (
    '#..............#', '................', '................', '................',
    '................', '................', '................', '................',
    '................', '................', '................', '................',
    '................', '................', '................', '................'
  );

  InvalidGlyph: TZeBitmap16 = (
    'x...............', '................', '................', '................',
    '................', '................', '................', '................',
    '................', '................', '................', '................',
    '................', '................', '................', '................'
  );

var
  Failures, Checks: LongInt;

procedure Check(const Name: string; Passed: Boolean);
begin
  Inc(Checks);
  if Passed then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn(ErrOutput, '  FAIL  ', Name);
  end;
end;

function GlyphAt(Panel: LongInt): TZeBitmap16;
begin
  case Panel of
    0: Result := ZeWave16;
    1: Result := ZeTailed16;
    2: Result := ZeDoubleHook16;
  else
    Result := BlankGlyph;
  end;
end;

procedure RunSelfTest;
begin
  Failures := 0;
  Checks := 0;
  Check(#$D4#$D2#$C9' '#$C1#$D7#$D4#$CF#$D2#$D3#$D8#$CB#$A6' '#$CD#$C1#$D4#$D2#$C9#$C3#$A6' '#$CD#$C1#$C0#$D4#$D8' 16'#$78'16 '#$A6' '#$D2#$A6#$DA#$CE#$A6' '#$C6#$CF#$D2#$CD#$C9, ZeStudy16SelfTest);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$CD#$C1#$D4#$D2#$C9#$C3#$D1' '#$D3#$D4#$D2#$D5#$CB#$D4#$D5#$D2#$CE#$CF' '#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C1', '#$C1#$CC#$C5' '#$CD#$C1#$A4' 0 '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7,
        ZeBitmap16Valid(BlankGlyph) and
        (ZeBitmap16InkCount(BlankGlyph) = 0) and
        (ZeBitmap16ComponentCount(BlankGlyph) = 0));
  Check(#$D2#$CF#$DA#$A6#$D2#$D7#$C1#$CE#$C9#$CA' '#$DB#$D4#$D2#$C9#$C8' '#$CD#$C1#$A4' '#$C4#$D7#$A6' '#$CB#$CF#$CD#$D0#$CF#$CE#$C5#$CE#$D4#$C9,
        ZeBitmap16Valid(SplitGlyph) and
        (ZeBitmap16InkCount(SplitGlyph) = 2) and
        (ZeBitmap16ComponentCount(SplitGlyph) = 2));
  Check(#$D3#$D4#$CF#$D2#$CF#$CE#$CE#$A6#$CA' '#$D3#$C9#$CD#$D7#$CF#$CC' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1,
        (not ZeBitmap16Valid(InvalidGlyph)) and
        (ZeBitmap16InkCount(InvalidGlyph) = -1) and
        (ZeBitmap16ComponentCount(InvalidGlyph) = -1));
  WriteLn;
  WriteLn(Checks - Failures, ' '#$DA' ', Checks, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF);
  if Failures > 0 then
    Halt(1);
  WriteLn('ZE_16X16_SELFTEST_OK');
end;

procedure PrintContactSheet;
var
  X, Y, Panel: LongInt;
  Glyph: TZeBitmap16;
begin
  WriteLn(#$F5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$C1' '#$CD#$C1#$CC#$C1' '#$22#$DA#$22' '#$2D' '#$D4#$D2#$C9' '#$D7#$C1#$D2#$A6#$C1#$CE#$D4#$C9', '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$C9' X '#$DA#$CC#$A6#$D7#$C1' '#$CE#$C1#$D0#$D2#$C1#$D7#$CF);
  WriteLn('A '#$2D' '#$C8#$D7#$C9#$CC#$D1'; B '#$2D' '#$C8#$D7#$CF#$D3#$D4#$C1#$D4#$C9#$CA' '#$D2#$D5#$C8'; C '#$2D' '#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C9#$CA' '#$C7#$C1#$CB);
  WriteLn('Y');
  Write('   ');
  for Panel := 0 to PanelCount - 1 do
    Write('0123456789ABCDEF ');
  WriteLn;
  for Y := 0 to ZeGridSize - 1 do
  begin
    Write(IntToHex(Y, 1), '  ');
    for Panel := 0 to PanelCount - 1 do
    begin
      Glyph := GlyphAt(Panel);
      for X := 1 to ZeGridSize do
        Write(Glyph[Y][X]);
      if Panel < PanelCount - 1 then
        Write(' ');
    end;
    WriteLn;
  end;
  WriteLn;
  WriteLn(#$ED#$C5#$D4#$D2#$C9#$CB#$C9':');
  WriteLn('  A '#$2D' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7': ', ZeBitmap16InkCount(ZeWave16),
          '; '#$CF#$CB#$D2#$C5#$CD#$C9#$C8' '#$DB#$D4#$D2#$C9#$C8#$A6#$D7': ', ZeBitmap16ComponentCount(ZeWave16));
  WriteLn('  B '#$2D' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7': ', ZeBitmap16InkCount(ZeTailed16),
          '; '#$CF#$CB#$D2#$C5#$CD#$C9#$C8' '#$DB#$D4#$D2#$C9#$C8#$A6#$D7': ', ZeBitmap16ComponentCount(ZeTailed16));
  WriteLn('  C '#$2D' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7': ', ZeBitmap16InkCount(ZeDoubleHook16),
          '; '#$CF#$CB#$D2#$C5#$CD#$C9#$C8' '#$DB#$D4#$D2#$C9#$C8#$A6#$D7': ', ZeBitmap16ComponentCount(ZeDoubleHook16));
end;

procedure WritePBM(const Path: string);
var
  F: TextFile;
  X, Y, Panel: LongInt;
  Glyph: TZeBitmap16;
begin
  if FileExists(Path) then
    raise Exception.Create(#$C6#$C1#$CA#$CC' '#$D5#$D6#$C5' '#$A6#$D3#$CE#$D5#$A4', '#$CE#$C5' '#$D0#$C5#$D2#$C5#$DA#$C1#$D0#$C9#$D3#$D5#$C0': ' + Path);
  AssignFile(F, Path);
  Rewrite(F);
  try
    WriteLn(F, 'P1');
    WriteLn(F, '# A='#$C8#$D7#$C9#$CC#$D1' B='#$C8#$D7#$CF#$D3#$D4#$C1#$D4#$C9#$CA'-'#$D2#$D5#$C8' C='#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C9#$CA'-'#$C7#$C1#$CB'; '#$CB#$CF#$D6#$CE#$C1' '#$D0#$C1#$CE#$C5#$CC#$D8' 16x16');
    WriteLn(F, CanvasWidth, ' ', ZeGridSize);
    for Y := 0 to ZeGridSize - 1 do
    begin
      for Panel := 0 to PanelCount - 1 do
      begin
        Glyph := GlyphAt(Panel);
        for X := 1 to ZeGridSize do
        begin
          if Glyph[Y][X] = '#' then
            Write(F, '1 ')
          else
            Write(F, '0 ');
        end;
        if Panel < PanelCount - 1 then
          Write(F, '0 ');
      end;
      WriteLn(F);
    end;
  finally
    CloseFile(F);
  end;
end;

begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
  begin
    RunSelfTest;
    Halt(0);
  end;

  if not ZeStudy16SelfTest then
  begin
    WriteLn(ErrOutput, #$EE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C1' '#$CD#$C1#$D4#$D2#$C9#$C3#$D1': '#$DA#$D5#$D0#$C9#$CE#$D1#$C0' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4'.');
    Halt(1);
  end;

  if (ParamCount = 0) then
    PrintContactSheet
  else if (ParamCount = 2) and (ParamStr(1) = '--pbm') then
  begin
    try
      WritePBM(ParamStr(2));
      WriteLn(#$F3#$D4#$D7#$CF#$D2#$C5#$CE#$CF' '#$CB#$CF#$CE#$D4#$C1#$CB#$D4#$CE#$C9#$CA' '#$C1#$D2#$CB#$D5#$DB': ', ParamStr(2));
    except
      on E: Exception do
      begin
        WriteLn(ErrOutput, #$EE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$DA#$C1#$D0#$C9#$D3#$C1#$D4#$C9' PBM: ', E.Message);
        Halt(2);
      end;
    end;
  end
  else
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': ukr_ze_16x16_render [--selftest | --pbm FILE]');
    Halt(2);
  end;
end.
