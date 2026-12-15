{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Авторський пробний гліф української З для полотна 16x16.
  Це ізольований ескіз: чинний шрифт «Вишнева» не змінюється.
  Запуск: fpc ui/tools/glyph16_study.lpr
          ./ui/tools/glyph16_study [шлях/до/знака.pbm]
}
program glyph16_study;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  SysUtils;

const
  GridSize = 16;
  GlyphCode = $0417;
  GlyphName = 'З';

  { Рядок 0 — верх полотна; стовпець 0 — лівий край.
    Діагональний пояс і неоднакові завершення — свідомі риси цього ескізу. }
  GlyphRows: array[0..GridSize - 1] of ShortString = (
    '................',
    '.....#######....',
    '...##.......##..',
    '..............#.',
    '..............#.',
    '.............#..',
    '............##..',
    '.........###....',
    '.......##.......',
    '.........###....',
    '............##..',
    '..............#.',
    '..#...........#.',
    '...#.........#..',
    '....#########...',
    '................'
  );

var
  Failures: LongInt = 0;

procedure Check(const Description: string; Passed: Boolean);
begin
  if Passed then
    WriteLn('OK   ', Description)
  else
  begin
    Inc(Failures);
    WriteLn(ErrOutput, 'FAIL ', Description);
  end;
end;

function PixelAt(X, Y: LongInt): Boolean;
begin
  Result := GlyphRows[Y][X + 1] = '#';
end;

function RowInkCount(Y: LongInt): LongInt;
var
  X: LongInt;
begin
  Result := 0;
  for X := 0 to GridSize - 1 do
    if PixelAt(X, Y) then
      Inc(Result);
end;

function CountInk: LongInt;
var
  X, Y: LongInt;
begin
  Result := 0;
  for Y := 0 to GridSize - 1 do
    for X := 0 to GridSize - 1 do
      if PixelAt(X, Y) then
        Inc(Result);
end;

function CountComponents8: LongInt;
var
  Visited: array[0..GridSize - 1, 0..GridSize - 1] of Boolean;
  QueueX, QueueY: array[0..GridSize * GridSize - 1] of LongInt;
  ScanX, ScanY, CurrentX, CurrentY, NextX, NextY, DX, DY: LongInt;
  Head, Tail: LongInt;
begin
  FillChar(Visited, SizeOf(Visited), 0);
  Result := 0;

  for ScanY := 0 to GridSize - 1 do
    for ScanX := 0 to GridSize - 1 do
      if PixelAt(ScanX, ScanY) and not Visited[ScanY, ScanX] then
      begin
        Inc(Result);
        Head := 0;
        Tail := 1;
        QueueX[0] := ScanX;
        QueueY[0] := ScanY;
        Visited[ScanY, ScanX] := True;

        while Head < Tail do
        begin
          CurrentX := QueueX[Head];
          CurrentY := QueueY[Head];
          Inc(Head);

          for DY := -1 to 1 do
            for DX := -1 to 1 do
              if (DX <> 0) or (DY <> 0) then
              begin
                NextX := CurrentX + DX;
                NextY := CurrentY + DY;
                if (NextX >= 0) and (NextX < GridSize) and
                   (NextY >= 0) and (NextY < GridSize) and
                   PixelAt(NextX, NextY) and not Visited[NextY, NextX] then
                begin
                  Visited[NextY, NextX] := True;
                  QueueX[Tail] := NextX;
                  QueueY[Tail] := NextY;
                  Inc(Tail);
                end;
              end;
        end;
      end;
end;

function ValidateGlyph: Boolean;
var
  X, Y, Ink: LongInt;
  RowsValid: Boolean;
  Components: LongInt;
begin
  RowsValid := True;
  for Y := 0 to GridSize - 1 do
  begin
    if Length(GlyphRows[Y]) <> GridSize then
    begin
      Check('рядок ' + IntToStr(Y) + ' має рівно 16 клітин', False);
      RowsValid := False;
    end
    else
      for X := 1 to GridSize do
        if not (GlyphRows[Y][X] in ['#', '.']) then
        begin
          Check('полотно містить лише # та .', False);
          RowsValid := False;
          Break;
        end;
  end;

  Check('полотно має 16 рядків', Length(GlyphRows) = GridSize);
  if not RowsValid then
    Exit(False);

  Ink := CountInk;
  Check('гліф не порожній і не перетворений на суцільну пляму',
    (Ink >= 24) and (Ink <= 96));
  Check('верхній і нижній відступи збережені',
    (RowInkCount(0) = 0) and (RowInkCount(GridSize - 1) = 0));
  Check('діагональний пояс не згортається в горизонтальну риску',
    RowInkCount(8) = 2);

  Components := CountComponents8;
  Check('штрих має одну 8-зв’язну компоненту', Components = 1);
  Result := Failures = 0;
end;

procedure RenderGrid;
var
  X, Y: LongInt;
begin
  WriteLn(GlyphName, ' (U+', IntToHex(GlyphCode, 4), '), 16x16');
  Write('    ');
  for X := 0 to GridSize - 1 do
    Write(IntToHex(X, 1));
  WriteLn;

  for Y := 0 to GridSize - 1 do
  begin
    Write(IntToHex(Y, 1), '   ');
    for X := 0 to GridSize - 1 do
      if PixelAt(X, Y) then
        Write('#')
      else
        Write('.');
    WriteLn;
  end;
  WriteLn('Чорних пікселів: ', CountInk);
end;

procedure WritePBM(const Path: string);
var
  F: TextFile;
  X, Y: LongInt;
begin
  AssignFile(F, Path);
  Rewrite(F);
  try
    WriteLn(F, 'P1');
    WriteLn(F, '# U+', IntToHex(GlyphCode, 4), ' ', GlyphName, ' — авторський ескіз 16x16');
    WriteLn(F, GridSize, ' ', GridSize);
    for Y := 0 to GridSize - 1 do
    begin
      for X := 0 to GridSize - 1 do
      begin
        if PixelAt(X, Y) then
          Write(F, '1')
        else
          Write(F, '0');
        if X < GridSize - 1 then
          Write(F, ' ');
      end;
      WriteLn(F);
    end;
  finally
    CloseFile(F);
  end;
end;

var
  OutputPath: string;

begin
  if (ParamCount > 1) then
  begin
    WriteLn('Використання: glyph16_study [шлях/до/знака.pbm]');
    Halt(2);
  end;
  if (ParamCount = 1) and (ParamStr(1) = '--help') then
  begin
    WriteLn('Використання: glyph16_study [шлях/до/знака.pbm]');
    Halt(0);
  end;

  if ParamCount = 1 then
    OutputPath := ParamStr(1)
  else
    OutputPath := 'glyph-z-16.pbm';

  if not ValidateGlyph then
    Halt(1);

  RenderGrid;
  try
    WritePBM(OutputPath);
    WriteLn('Створено: ', OutputPath);
    WriteLn('GLYPH16_SELFTEST_OK');
  except
    on E: Exception do
    begin
      WriteLn(ErrOutput, 'Не вдалося записати PBM: ', E.Message);
      Halt(2);
    end;
  end;
end.
