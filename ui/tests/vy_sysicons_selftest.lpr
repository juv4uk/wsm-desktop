{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест системних знаків 32×32: межі, унікальність, інверсія та масштаб. }
program vy_sysicons_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_sysicons;

var
  Failures: LongInt;
  F: TFrame;
  I, J, X, Y: LongInt;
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

begin
  Failures := 0;
  Check(SystemIconCount = Ord(High(TSystemIcon)) + 1, 'кількість відповідає переліку');

  for I := Ord(Low(TSystemIcon)) to Ord(High(TSystemIcon)) do
  begin
    Icon := TSystemIcon(I);
    Check(SystemIconName(Icon) <> '', 'кожен знак має українську назву');
    FrameInit(F, SystemIconSize, SystemIconSize);
    DrawSystemIcon(F, 0, 0, Icon, False);
    Check(BlackPixels(F) > 0, 'знак не порожній: ' + SystemIconName(Icon));
    Check(BlackPixels(F) = SystemIconInkCount(Icon), 'підрахунок штрихів: ' + SystemIconName(Icon));
    Signatures[Icon] := Signature(F);
  end;

  for I := Ord(Low(TSystemIcon)) to Ord(High(TSystemIcon)) do
    for J := I + 1 to Ord(High(TSystemIcon)) do
      Check(Signatures[TSystemIcon(I)] <> Signatures[TSystemIcon(J)],
        'знаки не дублюються: ' + SystemIconName(TSystemIcon(I)) + ' / ' +
        SystemIconName(TSystemIcon(J)));

  Check(SystemIconName(TSystemIcon(SystemIconCount)) = '', 'невідомий індекс не має назви');

  { Inverse мусить замінити кожен чорний штрих на білий, не змінюючи тло. }
  FrameInit(F, SystemIconSize, SystemIconSize);
  for Y := 0 to SystemIconSize - 1 do
    for X := 0 to SystemIconSize - 1 do
      FrameSet(F, X, Y, True);
  DrawSystemIcon(F, 0, 0, siClose, True);
  Check(BlackPixels(F) = SystemIconSize * SystemIconSize - SystemIconInkCount(siClose),
    'інверсія знака на темному тлі');

  { Масштаб 2× лишається тим самим логічним 32×32 знаком. }
  FrameInitScaled(F, SystemIconSize, SystemIconSize, 2);
  DrawSystemIcon(F, 0, 0, siPower, False);
  Check(FrameGet(F, 16, 10), 'масштабований знак живлення зберігає штрих');

  { Частково винесений за край знак відсікається кадровим буфером. }
  FrameInit(F, 10, 10);
  DrawSystemIcon(F, -4, -4, siMenu, False);
  Check(BlackPixels(F) > 0, 'частковий знак обрізається, а не зникає');

  WriteLn('vy_sysicons selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
