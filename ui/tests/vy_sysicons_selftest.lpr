{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест системних знаків 32×32: межі, унікальність, прозорість, інверсія та масштаб. }
program vy_sysicons_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_sysicons;

var
  Failures: LongInt;
  F, Plain, Scaled, Inverse: TFrame;
  I, J: LongInt;
  Icon: TSystemIcon;
  Signatures: array[TSystemIcon] of string;
  
procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function BlackPixels(const Frame: TFrame): LongInt;
var
  PX, PY: LongInt;
begin
  Result := 0;
  for PY := 0 to FrameH(Frame) - 1 do
    for PX := 0 to FrameW(Frame) - 1 do
      if FrameGet(Frame, PX, PY) then
        Inc(Result);
end;

function Signature(const Frame: TFrame): string;
var
  PX, PY, At: LongInt;
begin
  SetLength(Result, FrameW(Frame) * FrameH(Frame));
  At := 1;
  for PY := 0 to FrameH(Frame) - 1 do
    for PX := 0 to FrameW(Frame) - 1 do
    begin
      if FrameGet(Frame, PX, PY) then
        Result[At] := '1'
      else
        Result[At] := '0';
      Inc(At);
    end;
end;

procedure CheckTransparentDrawing(Icon: TSystemIcon; const Glyph: TFrame);
var
  PX, PY: LongInt;
  Wanted: Boolean;
begin
  { Прозорі пікселі мусять зберігати шахівницю під знаком. }
  FrameInit(F, SystemIconSize, SystemIconSize);
  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
      FrameSet(F, PX, PY, ((PX + PY) mod 2) = 0);

  DrawSystemIcon(F, 0, 0, Icon, False);
  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
    begin
      Wanted := FrameGet(Glyph, PX, PY) or (((PX + PY) mod 2) = 0);
      Check(FrameGet(F, PX, PY) = Wanted,
        'прозорість збережена: ' + SystemIconName(Icon));
    end;
end;

procedure CheckInverseDrawing(Icon: TSystemIcon; const Glyph: TFrame);
var
  PX, PY: LongInt;
begin
  { На чорному тлі інверсія має змінити лише пікселі штриха. }
  FrameInit(Inverse, SystemIconSize, SystemIconSize);
  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
      FrameSet(Inverse, PX, PY, True);

  DrawSystemIcon(Inverse, 0, 0, Icon, True);
  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
      Check(FrameGet(Inverse, PX, PY) = (not FrameGet(Glyph, PX, PY)),
        'точна інверсія: ' + SystemIconName(Icon));
end;

procedure CheckScaledDrawing(Icon: TSystemIcon; const Glyph: TFrame);
var
  PX, PY, SX, SY: LongInt;
begin
  { Кожен логічний піксель мусить стати точним блоком 2×2. }
  FrameInitScaled(Scaled, SystemIconSize, SystemIconSize, 2);
  DrawSystemIcon(Scaled, 0, 0, Icon, False);
  for PY := 0 to SystemIconSize - 1 do
    for PX := 0 to SystemIconSize - 1 do
      for SY := 0 to 1 do
        for SX := 0 to 1 do
          Check(FrameGetPhys(Scaled, PX * 2 + SX, PY * 2 + SY) =
            FrameGet(Glyph, PX, PY),
            'точний масштаб 2×: ' + SystemIconName(Icon));
end;


{ Записує реальне полотно всіх знаків у PBM P1; порядок комірок збігається з TSystemIcon. }
procedure WritePreview(const Path: string);
const
  PreviewColumns = 3;
  PreviewRows = (SystemIconCount + PreviewColumns - 1) div PreviewColumns;
  PreviewGap = 4;
  PreviewWidth = PreviewColumns * SystemIconSize + (PreviewColumns - 1) * PreviewGap;
  PreviewHeight = PreviewRows * SystemIconSize + (PreviewRows - 1) * PreviewGap;
var
  Sheet: TFrame;
  PBM: TextFile;
  K, X, Y, OriginX, OriginY: LongInt;
begin
  FrameInit(Sheet, PreviewWidth, PreviewHeight);
  for K := 0 to SystemIconCount - 1 do
  begin
    OriginX := (K mod PreviewColumns) * (SystemIconSize + PreviewGap);
    OriginY := (K div PreviewColumns) * (SystemIconSize + PreviewGap);
    DrawSystemIcon(Sheet, OriginX, OriginY, TSystemIcon(K), False);
  end;

  AssignFile(PBM, Path);
  Rewrite(PBM);
  try
    Writeln(PBM, 'P1');
    Writeln(PBM, '# WSM system icons; each cell is 32x32; 3 columns; 4px gutters');
    for K := 0 to SystemIconCount - 1 do
      Writeln(PBM, '# ', K, ' ', SystemIconName(TSystemIcon(K)));
    Writeln(PBM, PreviewWidth, ' ', PreviewHeight);
    for Y := 0 to PreviewHeight - 1 do
    begin
      for X := 0 to PreviewWidth - 1 do
      begin
        if X > 0 then
          Write(PBM, ' ');
        if FrameGet(Sheet, X, Y) then
          Write(PBM, '1')
        else
          Write(PBM, '0');
      end;
      Writeln(PBM);
    end;
  finally
    CloseFile(PBM);
  end;
  WriteLn('Збережено контактний аркуш 32×32: ', Path);
end;

begin
  if (ParamCount = 2) and (ParamStr(1) = '--preview') then
  begin
    WritePreview(ParamStr(2));
    Halt(0);
  end;
  if (ParamCount <> 0) and
     not ((ParamCount = 1) and (ParamStr(1) = '--selftest')) then
  begin
    WriteLn('Використання: sysicons-selftest [--selftest | --preview PATH]');
    Halt(2);
  end;

  Failures := 0;
  Check(SystemIconCount = Ord(High(TSystemIcon)) + 1, 'кількість відповідає переліку');

  for I := Ord(Low(TSystemIcon)) to Ord(High(TSystemIcon)) do
  begin
    Icon := TSystemIcon(I);
    Check(SystemIconName(Icon) <> '', 'кожен знак має українську назву');

    FrameInit(Plain, SystemIconSize, SystemIconSize);
    DrawSystemIcon(Plain, 0, 0, Icon, False);
    Check(BlackPixels(Plain) > 0, 'знак не порожній: ' + SystemIconName(Icon));
    Check(BlackPixels(Plain) = SystemIconInkCount(Icon),
      'підрахунок штрихів: ' + SystemIconName(Icon));
    Signatures[Icon] := Signature(Plain);

    CheckTransparentDrawing(Icon, Plain);
    CheckInverseDrawing(Icon, Plain);
    CheckScaledDrawing(Icon, Plain);
  end;

  for I := Ord(Low(TSystemIcon)) to Ord(High(TSystemIcon)) do
    for J := I + 1 to Ord(High(TSystemIcon)) do
      Check(Signatures[TSystemIcon(I)] <> Signatures[TSystemIcon(J)],
        'знаки не дублюються: ' + SystemIconName(TSystemIcon(I)) + ' / ' +
        SystemIconName(TSystemIcon(J)));

  Check(SystemIconName(TSystemIcon(SystemIconCount)) = '', 'невідомий індекс не має назви');

  { Частково винесений за край знак відсікається кадровим буфером. }
  FrameInit(F, 10, 10);
  DrawSystemIcon(F, -4, -4, siMenu, False);
  Check(BlackPixels(F) > 0, 'частковий знак обрізається, а не зникає');

  WriteLn('vy_sysicons selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
