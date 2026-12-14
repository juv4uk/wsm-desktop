{ SPDX-License-Identifier: LicenseRef-Volnist }
{ Екран кроку інсталятора на модулях Вишні.

  Інсталятор не має власного вікна: він ДОДАЄ вікно через WmAdd і
  малює через DrawText у спільний TFrame. Власного циклу подій немає —
  події приводить Вишня, інсталятор лише малює свій вміст.

  Залежності: vy_wm, vy_frame, vy_text, vy_region, inst_steps.
  ADR 0012. }

unit inst_screen;

{$mode objfpc}{$H+}

interface

uses
  vy_wm, vy_frame, vy_text, vy_region, vy_cmd, inst_steps, inst_cmds;

type
  TInstScreen = record
    Wm: TWm;
    Win: LongInt;      { індекс вікна інсталятора у Wm, -1 якщо не створене }
    State: TInstallerState;
  end;

{ Створити екран інсталятора: одне вікно у спільному менеджері вікон. }
function ScreenInit(var S: TInstScreen; AWidth, AHeight: LongInt): Boolean;

{ Намалювати вміст кроку. Damage — регіон, який треба перемалювати. }
procedure ScreenPaint(var S: TInstScreen; var F: TFrame; const Damage: TRegion);

{ Оновити стан і перемалювати все (після зміни кроку). }
procedure ScreenSetState(var S: TInstScreen; const AState: TInstallerState;
  var F: TFrame);

implementation

const
  PadX = 8;
  LineH = 10;

function ScreenInit(var S: TInstScreen; AWidth, AHeight: LongInt): Boolean;
begin
  WmInit(S.Wm, AWidth, AHeight);
  { Вікно інсталятора — звичайне вікно Вишні. Kind 0 — звичайне.
    WmAdd повертає Boolean, а не індекс: індекс нового вікна —
    Wm.Count - 1 після успішного додавання. }
  Result := WmAdd(S.Wm, 0, 0, AWidth, AHeight, 0, 'Встановлення WSM');
  if Result then
    S.Win := S.Wm.Count - 1
  else
    S.Win := -1;
  S.State.Step := stWelcome;
  S.State.HasProfile := False;
  S.State.ProfileHasEvidence := False;
  S.State.EvidenceLevel := elNone;
  S.State.ApplyInProgress := False;
  S.State.PlanAvailable := False;
end;

procedure DrawCommands(var F: TFrame; Y: LongInt; const AState: TInstallerState);
var
  avail: TCommandSet;
  c: TCommandId;
  X: LongInt;
  mark: string;
begin
  avail := AvailableCommands(AState);
  X := PadX;
  for c := Low(TCommandId) to High(TCommandId) do
  begin
    { Недоступна команда не малюється як доступна: це обіцянка,
      яку система не виконає. }
    if c in avail then
      mark := '[ ' + CommandTitle(c) + ' ]'
    else
      mark := '(' + CommandTitle(c) + ')';
    X := X + DrawText(F, X, Y, mark, c in avail) + 4;
  end;
end;

procedure DrawProfileLine(var F: TFrame; Y: LongInt; const AState: TInstallerState);
var
  s: string;
begin
  if not AState.HasProfile then
    s := 'Профіль: не обрано — лише попередній перегляд'
  else if not AState.ProfileHasEvidence then
    s := 'Профіль: без доказів — лише попередній перегляд'
  else
    s := 'Профіль: підтверджено доказами';
  DrawText(F, PadX, Y, s, True);
end;

procedure ScreenPaint(var S: TInstScreen; var F: TFrame; const Damage: TRegion);
var
  Y: LongInt;
begin
  { Малюємо лише те, що в регіоні пошкодження. Порожній регіон —
    нічого не малюємо: це не помилка, це «нічого не змінилося». }
  if Length(Damage) = 0 then
    Exit;

  Y := PadX;
  DrawText(F, PadX, Y, StepTitle(S.State.Step), True);
  Y := Y + LineH + 4;
  DrawProfileLine(F, Y, S.State);
  Y := Y + LineH + 6;
  DrawCommands(F, Y, S.State);
end;

procedure ScreenSetState(var S: TInstScreen; const AState: TInstallerState;
  var F: TFrame);
var
  all: TRegion;
begin
  S.State := AState;
  SetLength(all, 1);
  all[0] := MakeRect(0, 0, F.Width, F.Height);
  ScreenPaint(S, F, all);
end;

end.
