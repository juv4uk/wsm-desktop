{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Переглядач дослідних українських "з" на сітці 16x16.
  Показує координати, матриці, кількість пікселів і 4-зв'язні компоненти.
  --selftest перевіряє геометрію; --pbm FILE записує контактний аркуш PBM.
}
program ukr_ze_16x16_render;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  Check('три авторські матриці мають 16x16 і різні форми', ZeStudy16SelfTest);
  Check('порожня матриця структурно коректна, але має 0 пікселів',
        ZeBitmap16Valid(BlankGlyph) and
        (ZeBitmap16InkCount(BlankGlyph) = 0) and
        (ZeBitmap16ComponentCount(BlankGlyph) = 0));
  Check('розірваний штрих має дві компоненти',
        ZeBitmap16Valid(SplitGlyph) and
        (ZeBitmap16InkCount(SplitGlyph) = 2) and
        (ZeBitmap16ComponentCount(SplitGlyph) = 2));
  Check('сторонній символ відхиляється',
        (not ZeBitmap16Valid(InvalidGlyph)) and
        (ZeBitmap16InkCount(InvalidGlyph) = -1) and
        (ZeBitmap16ComponentCount(InvalidGlyph) = -1));
  WriteLn;
  WriteLn(Checks - Failures, ' з ', Checks, ' перевірок пройдено');
  if Failures > 0 then
    Halt(1);
  WriteLn('ZE_16X16_SELFTEST_OK');
end;

procedure PrintContactSheet;
var
  X, Y, Panel: LongInt;
  Glyph: TZeBitmap16;
begin
  WriteLn('Українська мала "з" - три варіанти, координати X зліва направо');
  WriteLn('A - хвиля; B - хвостатий рух; C - подвійний гак');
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
  WriteLn('Метрики:');
  WriteLn('  A - пікселів: ', ZeBitmap16InkCount(ZeWave16),
          '; окремих штрихів: ', ZeBitmap16ComponentCount(ZeWave16));
  WriteLn('  B - пікселів: ', ZeBitmap16InkCount(ZeTailed16),
          '; окремих штрихів: ', ZeBitmap16ComponentCount(ZeTailed16));
  WriteLn('  C - пікселів: ', ZeBitmap16InkCount(ZeDoubleHook16),
          '; окремих штрихів: ', ZeBitmap16ComponentCount(ZeDoubleHook16));
end;

procedure WritePBM(const Path: string);
var
  F: TextFile;
  X, Y, Panel: LongInt;
  Glyph: TZeBitmap16;
begin
  if FileExists(Path) then
    raise Exception.Create('файл уже існує, не перезаписую: ' + Path);
  AssignFile(F, Path);
  Rewrite(F);
  try
    WriteLn(F, 'P1');
    WriteLn(F, '# A=хвиля B=хвостатий-рух C=подвійний-гак; кожна панель 16x16');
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
    WriteLn(ErrOutput, 'Некоректна матриця: зупиняю перегляд.');
    Halt(1);
  end;

  if (ParamCount = 0) then
    PrintContactSheet
  else if (ParamCount = 2) and (ParamStr(1) = '--pbm') then
  begin
    try
      WritePBM(ParamStr(2));
      WriteLn('Створено контактний аркуш: ', ParamStr(2));
    except
      on E: Exception do
      begin
        WriteLn(ErrOutput, 'Не вдалося записати PBM: ', E.Message);
        Halt(2);
      end;
    end;
  end
  else
  begin
    WriteLn('÷икористання: ukr_ze_16x16_render [--selftest | --pbm FILE]');
    Halt(2);
  end;
end.
