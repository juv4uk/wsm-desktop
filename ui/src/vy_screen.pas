{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Екран: логічне полотно й цілий масштаб (ADR 0018).

  Полотно це розмір, у якому живуть вікна й меню (у логічних пікселях). Масштаб це цілий множник,
  на який оболонка збільшує полотно до справжніх пікселів екрана. Обидва задає людина: інсталятор і
  вікно "Екран", а типове полотно задається збіркою (-dVY_CANVAS_SMALL / -dVY_CANVAS_LARGE).
  Модуль чистий: ні екрана, ні файлів.
}
unit vy_screen;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  CanvasCount = 3;
  CanvasWidths: array[0..CanvasCount - 1] of LongInt = (480, 960, 1920);
  CanvasHeights: array[0..CanvasCount - 1] of LongInt = (270, 540, 1080);
  CanvasNames: array[0..CanvasCount - 1] of string = (
    '480 x 270 (крупно)', '960 x 540 (стандарт)', '1920 x 1080 (дрібно)');
  ScaleAuto = 0;       { вибір масштабу: найбільший цілий, що вміщується }
  ScaleMax = 4;
  ScaleSelCount = ScaleMax + 1;   { Авто, x1 .. x4 }
  ScreenConfirmSeconds = 10;      { скільки секунд людина має, щоб підтвердити новий вигляд }

type
  TScreenCfg = record
    Canvas: LongInt;     { 0..CanvasCount-1 }
    ScaleSel: LongInt;   { ScaleAuto або 1..ScaleMax }
  end;

var
  ScreenCfg: TScreenCfg;

{ Полотно, яке збірка вважає типовим (стандарт 960 x 540, якщо не задано інакше). }
function ScreenDefaultCanvas: LongInt;
procedure ScreenCfgDefault(var Cfg: TScreenCfg);
{ Найбільший цілий масштаб, при якому полотно вміщується в екран; 0, якщо не вміщується. }
function ScreenFitScale(Canvas, ScrW, ScrH: LongInt): LongInt;
{ Масштаб, який буде застосовано: "Авто" дає найбільший, примусовий N дає N, якщо вміщується,
  інакше найбільший. 0, якщо полотно не вміщується зовсім. }
function ScreenEffectiveScale(const Cfg: TScreenCfg; ScrW, ScrH: LongInt): LongInt;
{ Скільки секунд лишилось до повернення попереднього вигляду (вгору до цілого); 0, коли час вийшов. }
function ScreenRevertSeconds(NowMs, DeadlineMs: Int64): LongInt;
{ Підпис вибору масштабу для списку: "Авто", "x1" ... }
function ScaleSelName(Sel: LongInt): string;

implementation

uses vy_os;

function ScreenDefaultCanvas: LongInt;
begin
  {$IFDEF VY_CANVAS_SMALL}
  ScreenDefaultCanvas := 0;
  {$ELSE}
  {$IFDEF VY_CANVAS_LARGE}
  ScreenDefaultCanvas := 2;
  {$ELSE}
  ScreenDefaultCanvas := 1;
  {$ENDIF}
  {$ENDIF}
end;

procedure ScreenCfgDefault(var Cfg: TScreenCfg);
begin
  Cfg.Canvas := ScreenDefaultCanvas;
  Cfg.ScaleSel := ScaleAuto;
end;

function ScreenFitScale(Canvas, ScrW, ScrH: LongInt): LongInt;
var
  SX, SY: LongInt;
begin
  ScreenFitScale := 0;
  if (Canvas < 0) or (Canvas >= CanvasCount) then
    Exit;
  SX := ScrW div CanvasWidths[Canvas];
  SY := ScrH div CanvasHeights[Canvas];
  if SX < SY then
    ScreenFitScale := SX
  else
    ScreenFitScale := SY;
  if ScreenFitScale < 0 then
    ScreenFitScale := 0;
end;

function ScreenEffectiveScale(const Cfg: TScreenCfg; ScrW, ScrH: LongInt): LongInt;
var
  Fit: LongInt;
begin
  Fit := ScreenFitScale(Cfg.Canvas, ScrW, ScrH);
  if (Cfg.ScaleSel = ScaleAuto) or (Cfg.ScaleSel > Fit) or (Cfg.ScaleSel < 1) then
    ScreenEffectiveScale := Fit
  else
    ScreenEffectiveScale := Cfg.ScaleSel;
end;

function ScreenRevertSeconds(NowMs, DeadlineMs: Int64): LongInt;
begin
  if NowMs >= DeadlineMs then
    begin ScreenRevertSeconds := 0; Exit; end;
  ScreenRevertSeconds := (DeadlineMs - NowMs + 999) div 1000;
end;

function ScaleSelName(Sel: LongInt): string;
begin
  if Sel = ScaleAuto then
    ScaleSelName := 'Авто'
  else
    ScaleSelName := 'x' + OsIntToStr(Sel);
end;

initialization
  ScreenCfgDefault(ScreenCfg);

end.
