{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  äÏÓÌ¦ÄÎ¦ ÎÁËÒÅÓÌÅÎÎÑ ÕËÒÁ§ÎÓØËÏ§ ÍÁÌÏ§ "Ú" ÎÁ Ó¦ÔÃ¦ 16x16.

  ãÅ ÏËÒÅÍÉÊ ÁÒËÕÛ ÐÏÛÕËÕ, îå ÞÁÓÔÉÎÁ ÒÏÂÏÞÏÇÏ ÛÒÉÆÔÕ "÷ÉÛÎÅ×Á":
  ui/fonts/vyshneva.txt ÔÁ vy_fontdata.pas ÎÅ ÚÍ¦ÎÀÀÔØÓÑ.

  ôÒÉ ×ÌÁÓÎ¦ ËÏÎÓÔÒÕËÃ¦§:
    ZeWave16       - È×ÉÌÑ Ú Ä×ÏÍÁ ÁÓÉÍÅÔÒÉÞÎÉÍÉ ÄÕÇÁÍÉ;
    ZeTailed16     - Ä¦ÁÇÏÎÁÌØÎÉÊ ÒÕÈ ¦Ú ÎÉÖÎ¦Í È×ÏÓÔÏÍ;
    ZeDoubleHook16 - ÐÏÄ×¦ÊÎÉÊ ÇÁË ¦Ú Ò¦ÚÎÉÍÉ ×ÅÒÈÎ¦Í ¦ ÎÉÖÎ¦Í ÐÒÏÓ×¦ÔÁÍÉ.

  ¶ÓÔÏÒÉÞÎÉÊ ËÏÎÔÅËÓÔ: ÍÁÌÁ U+A641 (U+A641) - ÚÁÓ×¦ÄÞÅÎÁ È×ÏÓÔÁÔÁ ÆÏÒÍÁ
  Ô¦¤§ ÓÁÍÏ§ Ì¦ÔÅÒÉ; ÄÉ×. Unicode Technical Note #41:
  https://www.unicode.org/notes/tn41/tn41-1.pdf

  ôÕÔ ÚÁÐÏÚÉÞÅÎÏ ÌÉÛÅ ÎÁÐÒÑÍ ÄÏÓÌ¦ÄÖÅÎÎÑ ÆÏÒÍÉ, ÎÅ ËÏÎÔÕÒÉ ÞÉ ÚÏÂÒÁÖÅÎÎÑ.
}
unit ukr_ze_16x16_study;

{$mode objfpc}{$H+}

interface

const
  ZeGridSize = 16;

type
  TZeBitmap16 = array[0..ZeGridSize - 1] of string[ZeGridSize];

const
  { ÷ÁÒ¦ÁÎÔ A: ÐÌÁ×ÎÉÊ ÒÕÈ, ÃÅÎÔÒÁÌØÎÅ Ú×ÕÖÅÎÎÑ, ÎÉÖÎ¦Ê Ú×ÏÒÏÔÎÉÊ ÇÁË. }
  ZeWave16: TZeBitmap16 = (
    '................',
    '......######....',
    '....########....',
    '...###..........',
    '...##...........',
    '...##...........',
    '...###..........',
    '...#####........',
    '.....######.....',
    '........####....',
    '..........##....',
    '...##.....###...',
    '...##.....##....',
    '...#########....',
    '.....######.....',
    '................'
  );

  { ÷ÁÒ¦ÁÎÔ B: ×ÉÒÁÚÎÁ Ä¦ÁÇÏÎÁÌØ ¦ È×¦ÓÔ; ÎÅ ÐÏ×ÔÏÒÀ¤ ÔÒÉ ÇÏÒÉÚÏÎÔÁÌ¦ ÃÉÆÒÉ 3. }
  ZeTailed16: TZeBitmap16 = (
    '................',
    '................',
    '....#######.....',
    '.....########...',
    '...........###..',
    '............###.',
    '..........####..',
    '.......######...',
    '.....######.....',
    '.....###........',
    '....##..........',
    '....##..........',
    '....###...####..',
    '.....#########..',
    '......####.####.',
    '............##..'
  );

  { ÷ÁÒ¦ÁÎÔ C: Ä×Á Ò¦ÚÎ¦ ÇÁËÉ, Ú'¤ÄÎÁÎ¦ ÚÍ¦ÝÅÎÏÀ ÛÉÊËÏÀ. }
  ZeDoubleHook16: TZeBitmap16 = (
    '................',
    '......######....',
    '....########....',
    '...###.....##...',
    '...##......##...',
    '...##......###..',
    '...####....##...',
    '....#########...',
    '......######....',
    '....#########...',
    '....##.....###..',
    '....##.....##...',
    '....#########...',
    '.....#######....',
    '................',
    '................'
  );

{ ðÅÒÅ×¦ÒÑ¤ ÒÏÚÍ¦Ò ÒÑÄË¦× ¦ ÄÏÐÕÓÔÉÍ¦ Ð¦ËÓÅÌ¦ ('#' ÔÁ '.'). }
function ZeBitmap16Valid(const Glyph: TZeBitmap16): Boolean;

{ ðÏ×ÅÒÔÁ¤ Ë¦ÌØË¦ÓÔØ ÚÁÆÁÒÂÏ×ÁÎÉÈ ËÌ¦ÔÉÎ; -1 ÄÌÑ ÎÅËÏÒÅËÔÎÏ§ ÍÁÔÒÉÃ¦. }
function ZeBitmap16InkCount(const Glyph: TZeBitmap16): LongInt;

{ ë¦ÌØË¦ÓÔØ 4-Ú×'ÑÚÎÉÈ ËÏÍÐÏÎÅÎÔ¦× ÛÔÒÉÈÁ; -1 ÄÌÑ ÎÅËÏÒÅËÔÎÏ§ ÍÁÔÒÉÃ¦. }
function ZeBitmap16ComponentCount(const Glyph: TZeBitmap16): LongInt;

{ óÁÍÏÐÅÒÅ×¦ÒËÁ ×Ó¦È ÔÒØÏÈ ×ÁÒ¦ÁÎÔ¦×, §ÈÎØÏ§ ×¦ÄÍ¦ÎÎÏÓÔ¦ Ê Ã¦Ì¦ÓÎÏÓÔ¦ ÛÔÒÉÈÁ. }
function ZeStudy16SelfTest: Boolean;

implementation

function ZeBitmap16Valid(const Glyph: TZeBitmap16): Boolean;
var
  X, Y: LongInt;
begin
  Result := False;
  for Y := 0 to ZeGridSize - 1 do
  begin
    if Length(Glyph[Y]) <> ZeGridSize then
      Exit;
    for X := 1 to ZeGridSize do
      if not (Glyph[Y][X] in ['#', '.']) then
        Exit;
  end;
  Result := True;
end;

function ZeBitmap16InkCount(const Glyph: TZeBitmap16): LongInt;
var
  X, Y: LongInt;
begin
  Result := -1;
  if not ZeBitmap16Valid(Glyph) then
    Exit;
  Result := 0;
  for Y := 0 to ZeGridSize - 1 do
    for X := 1 to ZeGridSize do
      if Glyph[Y][X] = '#' then
        Inc(Result);
end;

function ZeBitmap16ComponentCount(const Glyph: TZeBitmap16): LongInt;
var
  Visited: array[0..ZeGridSize - 1, 0..ZeGridSize - 1] of Boolean;
  QueueX, QueueY: array[0..ZeGridSize * ZeGridSize - 1] of LongInt;
  ScanX, ScanY, CurrentX, CurrentY, NextX, NextY, DX, DY: LongInt;
  Head, Tail: LongInt;
begin
  Result := -1;
  if not ZeBitmap16Valid(Glyph) then
    Exit;
  FillChar(Visited, SizeOf(Visited), 0);
  Result := 0;

  { 4-Ú×'ÑÚÎ¦ÓÔØ: ÄÏÔÉË ÌÉÛÅ ËÕÔÁÍÉ ÎÅ ÍÁÓËÕ¤ ÒÏÚÒÉ× ÛÔÒÉÈÁ. }
  for ScanY := 0 to ZeGridSize - 1 do
    for ScanX := 0 to ZeGridSize - 1 do
      if (Glyph[ScanY][ScanX + 1] = '#') and not Visited[ScanY, ScanX] then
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
              if (((DX = 0) and (DY <> 0)) or ((DY = 0) and (DX <> 0))) then
              begin
                NextX := CurrentX + DX;
                NextY := CurrentY + DY;
                if (NextX >= 0) and (NextX < ZeGridSize) and
                   (NextY >= 0) and (NextY < ZeGridSize) and
                   (Glyph[NextY][NextX + 1] = '#') and
                   not Visited[NextY, NextX] then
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

function SameGlyph16(const A, B: TZeBitmap16): Boolean;
var
  Y: LongInt;
begin
  for Y := 0 to ZeGridSize - 1 do
    if A[Y] <> B[Y] then
      Exit(False);
  Result := True;
end;

function ZeStudy16SelfTest: Boolean;
begin
  Result :=
    ZeBitmap16Valid(ZeWave16) and
    ZeBitmap16Valid(ZeTailed16) and
    ZeBitmap16Valid(ZeDoubleHook16) and
    (ZeBitmap16InkCount(ZeWave16) = 65) and
    (ZeBitmap16InkCount(ZeTailed16) = 70) and
    (ZeBitmap16InkCount(ZeDoubleHook16) = 83) and
    (ZeBitmap16ComponentCount(ZeWave16) = 1) and
    (ZeBitmap16ComponentCount(ZeTailed16) = 1) and
    (ZeBitmap16ComponentCount(ZeDoubleHook16) = 1) and
    (not SameGlyph16(ZeWave16, ZeTailed16)) and
    (not SameGlyph16(ZeWave16, ZeDoubleHook16)) and
    (not SameGlyph16(ZeTailed16, ZeDoubleHook16));
end;

end.
