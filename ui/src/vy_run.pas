{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Інтерактивний цикл на фреймбуфері Linux (віхи M1 і M2, #948): менеджер вікон,
  миша й клавіатура з /dev/input, черга подій, малювання лише пошкоджених
  областей, курсор при поданні. Якщо задано файл журналу, кожна подія
  дописується в нього (формат vy_events), і сеанс можна відтворити
  (vyshnia-m0 --replay) до того самого кадру.
}
unit vy_run;

{$mode objfpc}{$H+}

interface

{ Працює, поки процес не зупинять. Повертає текст помилки, якщо не вдалося почати. }
{ Journal: файл для запису подій або порожній рядок. }
function RunDesktop(const Dev, Journal: string): string;

implementation

uses
  SysUtils, vy_region, vy_frame, vy_fb, vy_input, vy_wm, vy_scene, vy_events, vy_cmd, vy_core;

function RunDesktop(const Dev, Journal: string): string;
var
  Q: TEventQueue;
  Reg: TCmdRegistry;
  Ev1: TEvent;
  Jr: TextFile;
  JrOpen, PendMove: Boolean;
  PendX, PendY: LongInt;
  D: TFbDev;
  F, Tmp: TFrame;
  Wm: TWm;
  Inp: TInput;
  Ev: array[0..63] of TInEvent;
  Damage: TRegion;
  Scale, OffX, OffY, N, K, FX, FY, Devs: LongInt;
  Dirty: Boolean;

  procedure Present;
  begin
    FrameClone(F, Tmp);
    DrawCursor(Tmp, FX, FY);
    FbShow(D, Tmp);
  end;

  procedure JrWrite(const E: TEvent);
  begin
    if not JrOpen then
      Exit;
    if E.Kind = evMouseMove then
    begin
      PendMove := True;   { рухи зливаємо: пишемо лише останній перед іншою подією }
      PendX := E.X;
      PendY := E.Y;
      Exit;
    end;
    if PendMove then
    begin
      WriteLn(Jr, 'm ', PendX, ' ', PendY);
      PendMove := False;
    end;
    WriteLn(Jr, EventToLine(E));
    Flush(Jr);
  end;

  procedure ToFrame(PX, PY: LongInt);
  begin
    FX := (PX - OffX) div Scale;
    FY := (PY - OffY) div Scale;
    if FX < 0 then FX := 0;
    if FY < 0 then FY := 0;
    if FX >= F.Width then FX := F.Width - 1;
    if FY >= F.Height then FY := F.Height - 1;
  end;

begin
  Result := FbOpen(Dev, D);
  if Result <> '' then
    Exit;
  BuildShowcase(Wm, F);
  if not FbScale(D.Info, F, Scale, OffX, OffY) then
  begin
    FbClose(D);
    Exit('екран менший за кадр');
  end;
  RegInit(Reg);
  RegisterStandard(Reg);
  QueueInit(Q);
  JrOpen := False;
  PendMove := False;
  if Journal <> '' then
  begin
    AssignFile(Jr, Journal);
    {$I-}
    Append(Jr);
    if IOResult <> 0 then
      Rewrite(Jr);
    {$I+}
    JrOpen := IOResult = 0;
    if not JrOpen then
      WriteLn('журнал не відкрито: ', Journal);
  end;
  Devs := OpenInput(Inp, D.Info.Width, D.Info.Height);
  Inp.MinX := OffX; Inp.MaxX := OffX + F.Width * Scale - 1;
  Inp.MinY := OffY; Inp.MaxY := OffY + F.Height * Scale - 1;
  Inp.PX := (Inp.MinX + Inp.MaxX) div 2;
  Inp.PY := (Inp.MinY + Inp.MaxY) div 2;
  WriteLn('пристроїв введення: ', Devs, '; масштаб ', Scale, 'x');
  SetLength(Damage, 0);
  ToFrame(Inp.PX, Inp.PY);
  Present;
  while True do
  begin
    N := PollInput(Inp, Ev);
    Dirty := False;
    for K := 0 to N - 1 do
    begin
      ToFrame(Ev[K].X, Ev[K].Y);
      if Ev[K].Kind = 3 then
        QueuePush(Q, MakeKey(Ev[K].Key, Ev[K].Mods))
      else
        QueuePush(Q, MakeMouse(Ev[K].Kind, FX, FY));
    end;
    while QueuePop(Q, Ev1) do
    begin
      JrWrite(Ev1);
      CoreHandle(Wm, Reg, Ev1, Damage);
      Dirty := True;
    end;
    if Length(Damage) > 0 then
    begin
      WmPaint(Wm, F, Damage);
      SetLength(Damage, 0);
    end;
    if Dirty then
      Present;
    if Wm.QuitRequested then
      Break;
    Sleep(8);
  end;
  { чисте завершення: консоль повертається в текстовий режим, пристрої відпущено }
  WriteLn('вихід за командою «вийти»');
  if JrOpen then
    CloseFile(Jr);
  CloseInput(Inp);
  FbClose(D);
end;

end.
