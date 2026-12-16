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

type
  TPbmRow = array[0..CanvasWidth - 1] of Byte;

function NextPBMDataLine(var F: TextFile; out LineText: string): Boolean;
begin
  Result := False;
  while not EOF(F) do
  begin
    ReadLn(F, LineText);
    LineText := Trim(LineText);
    if (LineText <> '') and (LineText[1] <> '#') then
      Exit(True);
  end;
end;

function ParsePBMDimensions(const LineText: string;
  out WidthValue, HeightValue: LongInt): Boolean;
var
  S, LeftPart, RightPart: string;
  P, Code: LongInt;
begin
  Result := False;
  S := Trim(LineText);
  P := Pos(' ', S);
  if P = 0 then Exit;
  LeftPart := Trim(Copy(S, 1, P - 1));
  RightPart := Trim(Copy(S, P + 1, Length(S)));
  if (LeftPart = '') or (RightPart = '') or (Pos(' ', RightPart) > 0) then
    Exit;
  Val(LeftPart, WidthValue, Code);
  if Code <> 0 then Exit;
  Val(RightPart, HeightValue, Code);
  Result := Code = 0;
end;

function ParsePBMBits(const LineText: string; out Values: TPbmRow;
  out ValueCount: LongInt): Boolean;
var
  I, J: LongInt;
  Token: string;
begin
  Result := False;
  ValueCount := 0;
  I := 1;
  while I <= Length(LineText) do
  begin
    while (I <= Length(LineText)) and (LineText[I] in [' ', #9, #13]) do
      Inc(I);
    if I > Length(LineText) then Break;
    J := I;
    while (J <= Length(LineText)) and
      not (LineText[J] in [' ', #9, #13]) do
      Inc(J);
    Token := Copy(LineText, I, J - I);
    if ValueCount >= CanvasWidth then Exit;
    if Token = '0' then
      Values[ValueCount] := 0
    else if Token = '1' then
      Values[ValueCount] := 1
    else
      Exit;
    Inc(ValueCount);
    I := J;
  end;
  Result := True;
end;

procedure CheckPBM(const Path: string);
var
  F: TextFile;
  LineText: string;
  WidthValue, HeightValue, Y, X, Count: LongInt;
  Row: TPbmRow;
  PanelInk: array[0..2] of LongInt;
  OpenCode: LongInt;
begin
  AssignFile(F, Path);
  {$I-}
  Reset(F);
  OpenCode := IOResult;
  {$I+}
  if OpenCode <> 0 then
    raise Exception.Create('не вдалося відкрити PBM: ' + Path);
  try
    if not NextPBMDataLine(F, LineText) or (LineText <> 'P1') then
      raise Exception.Create('PBM має починатися з P1');
    if not NextPBMDataLine(F, LineText) or
       not ParsePBMDimensions(LineText, WidthValue, HeightValue) then
      raise Exception.Create('некоректний розмір PBM');
    if (WidthValue <> CanvasWidth) or (HeightValue <> ZeGridSize) then
      raise Exception.Create('очікується PBM 50x16, отримано ' +
        IntToStr(WidthValue) + 'x' + IntToStr(HeightValue));

    FillChar(PanelInk, SizeOf(PanelInk), 0);
    for Y := 0 to ZeGridSize - 1 do
    begin
      if not NextPBMDataLine(F, LineText) then
        raise Exception.Create('PBM містить менше 16 рядків');
      if not ParsePBMBits(LineText, Row, Count) or (Count <> CanvasWidth) then
        raise Exception.Create('рядок PBM ' + IntToStr(Y) +
          ' має неправильну кількість пікселів');
      if (Row[16] <> 0) or (Row[33] <> 0) then
        raise Exception.Create('роздільник панелей має бути білим');
      for X := 0 to 15 do
        Inc(PanelInk[0], Row[X]);
      for X := 17 to 32 do
        Inc(PanelInk[1], Row[X]);
      for X := 34 to 49 do
        Inc(PanelInk[2], Row[X]);
    end;
    if NextPBMDataLine(F, LineText) then
      raise Exception.Create('PBM містить зайві рядки після контактного аркуша');
    if (PanelInk[0] <> 65) or (PanelInk[1] <> 70) or
       (PanelInk[2] <> 83) then
      raise Exception.Create('кількість чорних пікселів не збігається: ' +
        IntToStr(PanelInk[0]) + ', ' + IntToStr(PanelInk[1]) + ', ' +
        IntToStr(PanelInk[2]));
  finally
    CloseFile(F);
  end;
  WriteLn('ZE_16X16_PBM_OK: 3 panels, 50x16, exact ink counts');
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
  begin
    try
      CheckPBM(ParamStr(2));
    except
      on E: Exception do
      begin
        WriteLn(ErrOutput, 'Перевірка PBM не пройдена: ', E.Message);
        Halt(1);
      end;
    end;
  end
  else
  begin
    WriteLn('Використання: ukr_ze_16x16_render [--selftest | --pbm FILE | --check-pbm FILE]');
    Halt(2);
  end;
end.
