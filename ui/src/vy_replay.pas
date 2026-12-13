{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Журнал подій вказівника (віха M1, #948): записаний сеанс відтворюється до
  того самого кадру. Формат: по одному рядку, координати в пікселях кадру.
    m X Y   вказівник у точку
    d       кнопка натиснута (у поточній точці)
    u       кнопка відпущена
  Порожні рядки й рядки з # ігноруються.
}
unit vy_replay;

{$mode objfpc}{$H+}

interface

uses
  vy_region, vy_frame, vy_wm;

{ Виконує одну команду. Повертає '' або текст помилки. Перемальовує F по областях. }
function ReplayLine(var Wm: TWm; var F: TFrame; var PX, PY: LongInt; const Line: string): string;

implementation

uses
  SysUtils;

procedure Flush(const Wm: TWm; var F: TFrame; var Damage: TRegion);
begin
  if Length(Damage) > 0 then
  begin
    WmPaint(Wm, F, Damage);
    SetLength(Damage, 0);
  end;
end;

function ReplayLine(var Wm: TWm; var F: TFrame; var PX, PY: LongInt; const Line: string): string;
var
  S, A, B: string;
  P: LongInt;
  Damage: TRegion;
  X, Y: LongInt;
begin
  Result := '';
  S := Trim(Line);
  if (S = '') or (S[1] = '#') then
    Exit;
  SetLength(Damage, 0);
  if S = 'd' then
    WmPointerDown(Wm, PX, PY, Damage)
  else if S = 'u' then
    WmPointerUp(Wm)
  else if (Length(S) > 2) and (S[1] = 'm') and (S[2] = ' ') then
  begin
    S := Trim(Copy(S, 3, Length(S)));
    P := Pos(' ', S);
    if P = 0 then
      Exit('помилка в рядку: ' + Line);
    A := Copy(S, 1, P - 1);
    B := Trim(Copy(S, P + 1, Length(S)));
    X := StrToIntDef(A, MaxInt);
    Y := StrToIntDef(B, MaxInt);
    if (X = MaxInt) or (Y = MaxInt) then
      Exit('помилка в рядку: ' + Line);
    PX := X;
    PY := Y;
    WmPointerMove(Wm, PX, PY, Damage);
  end
  else
    Exit('невідома команда: ' + Line);
  Flush(Wm, F, Damage);
end;

end.
