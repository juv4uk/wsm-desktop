{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Переглядач дослідних українських «з» на сітці 16×16.
  Показує координати, матриці, кількість пікселів і 4-зв'язні компоненти.
  --selftest перевіряє геометрію; --pbm FILE записує контактний аркуш PBM.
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
  Check('три авторські матриці мають 16×16 і різні форми', ZeStudy16SelfTest);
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
  WriteLn('Українська мала «з» — три варіанти, координати X зліва направо');
  WriteLn('A — хвиля; B — хвостатий рух; C — подвійний гак');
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
  WriteLn('  A — пікселів: ', ZeBitmap16InkCount(ZeWave16),
          '; окремих штрихів: ', ZeBitmap16ComponentCount(ZeWave16));
  WriteLn('  B — пікселів: ', ZeBitmap16InkCount(ZeTailed16),
          '; окремих штрихів: ', ZeBitmap16ComponentCount(ZeTailed16));
  WriteLn('  C — пікселів: ', ZeBitmap16InkCount(ZeDoubleHook16),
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

{ Звіряє записаний аркуш: P1 50×16, стовпці-проміжки порожні, точна кількість чорних
  пікселів у кожній із трьох панелей. }
procedure CheckPBM(const Name: string);
const
  Ink: array[0..2] of LongInt = (65, 70, 83);
var
  F: TextFile;
  Line, All: string;
  Values: array of LongInt;
  I, X, Y, Count, P: LongInt;
  Sum: array[0..2] of LongInt;

  procedure Fail(const Why: string);
  begin
    WriteLn(ErrOutput, 'ZE_16X16_PBM_FAIL: ', Why);
    Halt(1);
  end;

begin
  AssignFile(F, Name);
  Reset(F);
  All := '';
  try
    while not Eof(F) do
    begin
      ReadLn(F, Line);
      P := Pos('#', Line);
      if P > 0 then
        SetLength(Line, P - 1);
      All := All + ' ' + Line;
    end;
  finally
    CloseFile(F);
  end;
  All := Trim(All);
  if Copy(All, 1, 3) <> 'P1 ' then
    Fail('це не P1');
  Delete(All, 1, 3);
  SetLength(Values, 2 + 50 * 16 + 1);
  Count := 0;
  I := 1;
  while I <= Length(All) do
  begin
    if All[I] <= ' ' then
    begin
      Inc(I);
      Continue;
    end;
    P := I;
    while (I <= Length(All)) and (All[I] > ' ') do
      Inc(I);
    if (Count >= Length(Values)) or not TryStrToInt(Copy(All, P, I - P), Values[Count]) then
      Fail('зайві або нечислові значення');
    Inc(Count);
  end;
  if (Count <> 2 + 50 * 16) or (Values[0] <> 50) or (Values[1] <> 16) then
    Fail('розмір не 50x16');
  FillChar(Sum, SizeOf(Sum), 0);
  for Y := 0 to 15 do
    for X := 0 to 49 do
    begin
      P := Values[2 + Y * 50 + X];
      if (P < 0) or (P > 1) then
        Fail('піксель не 0 і не 1');
      if ((X = 16) or (X = 33)) then
      begin
        if P <> 0 then
          Fail('проміжок між панелями не порожній');
      end
      else
        Inc(Sum[X div 17], P);
    end;
  for I := 0 to 2 do
    if Sum[I] <> Ink[I] then
      Fail('кількість чорних пікселів не та');
  WriteLn('ZE_16X16_PBM_OK: 3 панелі, 50x16, точна кількість пікселів');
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
  else if (ParamCount = 2) and (ParamStr(1) = '--check-pbm') then
    CheckPBM(ParamStr(2))
  else
  begin
    WriteLn('Використання: ukr_ze_16x16_render [--selftest | --pbm FILE | --check-pbm FILE]');
    Halt(2);
  end;
end.
