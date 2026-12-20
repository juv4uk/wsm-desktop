{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Екран: лог╕чне полотно й ц╕лий масштаб (ADR 0018).

  Полотно це розм╕р, у якому живуть в╕кна й меню (у лог╕чних п╕кселях). Масштаб це ц╕лий множник,
  на який оболонка зб╕льшу╓ полотно до справжн╕х п╕ксел╕в екрана. Обидва зада╓ людина: ╕нсталятор ╕
  в╕кно "Екран", а типове полотно зада╓ться зб╕ркою (-dVY_CANVAS_SMALL / -dVY_CANVAS_LARGE).
  Модуль чистий: н╕ екрана, н╕ файл╕в.
}
unit vy_screen;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

interface

const
  CanvasCount = 3;
  CanvasWidths: array[0..CanvasCount - 1] of LongInt = (480, 960, 1920);
  CanvasHeights: array[0..CanvasCount - 1] of LongInt = (270, 540, 1080);
  CanvasNames: array[0..CanvasCount - 1] of string = (
    '480 x 270 (крупно)', '960 x 540 (стандарт)', '1920 x 1080 (др╕бно)');
  ScaleAuto = 0;       { виб╕р масштабу: найб╕льший ц╕лий, що вм╕щу╓ться }
  ScaleMax = 4;
  ScaleSelCount = ScaleMax + 1;   { Авто, x1 .. x4 }
  ScreenConfirmSeconds = 10;      { ск╕льки секунд людина ма╓, щоб п╕дтвердити новий вигляд }

type
  TScreenCfg = record
    Canvas: LongInt;     { 0..CanvasCount-1 }
    ScaleSel: LongInt;   { ScaleAuto або 1..ScaleMax }
  end;

var
  ScreenCfg: TScreenCfg;

{ Полотно, яке зб╕рка вважа╓ типовим (стандарт 960 x 540, якщо не задано ╕накше). }
function ScreenDefaultCanvas: LongInt;
procedure ScreenCfgDefault(out Cfg: TScreenCfg);
{ Найб╕льший ц╕лий масштаб, при якому полотно вм╕щу╓ться в екран; 0, якщо не вм╕щу╓ться. }
function ScreenFitScale(Canvas, ScrW, ScrH: LongInt): LongInt;
{ Масштаб, який буде застосовано: "Авто" да╓ найб╕льший, примусовий N да╓ N, якщо вм╕щу╓ться,
  ╕накше найб╕льший. 0, якщо полотно не вм╕щу╓ться зовс╕м. }
function ScreenEffectiveScale(const Cfg: TScreenCfg; ScrW, ScrH: LongInt): LongInt;
{ Ск╕льки секунд лишилось до повернення попереднього вигляду (вгору до ц╕лого); 0, коли час вийшов. }
function ScreenRevertSeconds(NowMs, DeadlineMs: Int64): LongInt;
{ П╕дпис вибору масштабу для списку: "Авто", "x1" ... }
function ScaleSelName(Sel: LongInt): string;

implementation

uses vy_os;

function ScreenDefaultCanvas: LongInt;
begin
  {$IFDEF VY_CANVAS_SMALL}
  Result := 0;
  {$ELSE}
  {$IFDEF VY_CANVAS_LARGE}
  Result := 2;
  {$ELSE}
  Result := 1;
  {$ENDIF}
  {$ENDIF}
end;

procedure ScreenCfgDefault(out Cfg: TScreenCfg);
begin
  Cfg.Canvas := ScreenDefaultCanvas;
  Cfg.ScaleSel := ScaleAuto;
end;

function ScreenFitScale(Canvas, ScrW, ScrH: LongInt): LongInt;
var
  SX, SY: LongInt;
begin
  Result := 0;
  if (Canvas < 0) or (Canvas >= CanvasCount) then
    Exit;
  SX := ScrW div CanvasWidths[Canvas];
  SY := ScrH div CanvasHeights[Canvas];
  if SX < SY then
    Result := SX
  else
    Result := SY;
  if Result < 0 then
    Result := 0;
end;

function ScreenEffectiveScale(const Cfg: TScreenCfg; ScrW, ScrH: LongInt): LongInt;
var
  Fit: LongInt;
begin
  Fit := ScreenFitScale(Cfg.Canvas, ScrW, ScrH);
  if Fit > ScaleMax then
    Fit := ScaleMax;
  if (Cfg.ScaleSel = ScaleAuto) or (Cfg.ScaleSel > Fit) or (Cfg.ScaleSel < 1) then
    Result := Fit
  else
    Result := Cfg.ScaleSel;
end;

function ScreenRevertSeconds(NowMs, DeadlineMs: Int64): LongInt;
begin
  if NowMs >= DeadlineMs then
    Exit(0);
  Result := (DeadlineMs - NowMs + 999) div 1000;
end;

function ScaleSelName(Sel: LongInt): string;
begin
  if Sel = ScaleAuto then
    Result := 'Авто'
  else
    Result := 'x' + OsIntToStr(Sel);
end;

initialization
  ScreenCfgDefault(ScreenCfg);

end.
