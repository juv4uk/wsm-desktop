{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 VOLNOSTI authors }
{
  Переглядач дослідних українських «з» на сітці 16×16.
  Показує координати, матриці, кількість пікселів і 4-зв'язні компоненти.
  --selftest перевіряє геометрію; --pbm FILE записує аркуш;
  --check-pbm FILE перевіряє точні пікселі, розмір і кількість чорних клітинок.
}
program ukr_ze_16x16_render;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  Classes, SysUtils, ukr_ze_16x16_study;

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

function NextPBMToken(const Content: AnsiString; var Cursor: SizeInt): AnsiString;
var
  TokenStart: SizeInt;
begin
  while Cursor <= Length(Content) do
  begin
    if Content[Cursor] in [#9, #10, #13, ' '] then
      Inc(Cursor)
    else if Content[Cursor] = '#' then
    begin
      while (Cursor <= Length(Content)) and
            not (Content[Cursor] in [#10, #13]) do
        Inc(Cursor);
    end
    else
      Break;
  end;

  TokenStart := Cursor;
  while (Cursor <= Length(Content)) and
        not (Content[Cursor] in [#9, #10, #13, ' ', '#']) do
    Inc(Cursor);
  Result := Copy(Content, TokenStart, Cursor - TokenStart);
end;

procedure CheckPBM(const Path: string);
const
  MaxPBMBytes = 65536;
  ExpectedInk: array[0..PanelCount - 1] of LongInt = (65, 70, 83);
var
  Stream: TFileStream;
  Content, Token: AnsiString;
  Cursor: SizeInt;
  Width, Height, X, Y, Panel, LocalX: LongInt;
  Glyph: TZeBitmap16;
  ExpectedPixel, ActualPixel: Boolean;
  Ink: array[0..PanelCount - 1] of LongInt;
begin
  Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    if (Stream.Size <= 0) or (Stream.Size > MaxPBMBytes) then
      raise Exception.Create('PBM file is empty or exceeds the 64 KiB limit');
    SetLength(Content, SizeInt(Stream.Size));
    Stream.ReadBuffer(Content[1], SizeInt(Stream.Size));
  finally
    Stream.Free;
  end;

  Cursor := 1;
  Token := NextPBMToken(Content, Cursor);
  if Token <> 'P1' then
    raise Exception.Create('PBM magic must be P1 (ASCII bitmap)');

  Token := NextPBMToken(Content, Cursor);
  if (not TryStrToInt(string(Token), Width)) or (Width <> CanvasWidth) then
    raise Exception.CreateFmt('PBM width must be %d', [CanvasWidth]);

  Token := NextPBMToken(Content, Cursor);
  if (not TryStrToInt(string(Token), Height)) or (Height <> ZeGridSize) then
    raise Exception.CreateFmt('PBM height must be %d', [ZeGridSize]);

  for Panel := 0 to PanelCount - 1 do
    Ink[Panel] := 0;

  for Y := 0 to ZeGridSize - 1 do
    for X := 0 to CanvasWidth - 1 do
    begin
      Token := NextPBMToken(Content, Cursor);
      if (Token <> '0') and (Token <> '1') then
        raise Exception.CreateFmt('invalid PBM pixel at (%d,%d)', [X, Y]);

      ActualPixel := Token = '1';
      Panel := X div (PanelWidth + PanelGap);
      LocalX := X mod (PanelWidth + PanelGap);
      if LocalX = PanelWidth then
        ExpectedPixel := False
      else
      begin
        Glyph := GlyphAt(Panel);
        ExpectedPixel := Glyph[Y][LocalX + 1] = '#';
      end;

      if ActualPixel <> ExpectedPixel then
        raise Exception.CreateFmt('PBM pixel mismatch at (%d,%d)', [X, Y]);

      if ActualPixel then
        Inc(Ink[Panel]);
    end;

  if NextPBMToken(Content, Cursor) <> '' then
    raise Exception.Create('PBM contains data after the expected pixel matrix');

  for Panel := 0 to PanelCount - 1 do
    if Ink[Panel] <> ExpectedInk[Panel] then
      raise Exception.CreateFmt('panel %d has %d ink pixels; expected %d',
        [Panel, Ink[Panel], ExpectedInk[Panel]]);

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
        WriteLn(ErrOutput, 'Некоректний PBM: ', E.Message);
        Halt(3);
      end;
    end;
  end
  else
  begin
    WriteLn('Використання: ukr_ze_16x16_render [--selftest | --pbm FILE | --check-pbm FILE]');
    Halt(2);
  end;
end.
