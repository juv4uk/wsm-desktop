{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Модель д╕й -> пункти меню.

  М╕сток м╕ж ре╓стром д╕й (#1698) ╕ тим, що малю╓ стр╕чку. Сам н╕чого
  не малю╓ й не ч╕па╓ vy_wm: перетворю╓ ре╓стр у впорядкований список
  пункт╕в для одного контексту.

  Правила:
    - показу╓мо лише д╕╖, чий Contexts м╕стить поточний контекст;
    - порядок - за Order, за р╕вних - за м╕сцем у ре╓стр╕;
    - недоступна д╕я ЛИША╢ТЬСЯ в списку, але позначена як вимкнена:
      ховати ╖╖ означало б вдавати, що можливост╕ нема╓ взагал╕. }

unit vy_actions_menu;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  vy_actions;

const
  MenuMax = 64;

type
  TMenuEntry = record
    ActionIndex: LongInt;
    Caption: TActionCaption;
    Group: TActionGroup;
    Order: LongInt;
    Enabled: Boolean;
    Checked: Boolean;
    DisabledReason: TActionReason;
    ShortcutText: TActionShortcutText;
  end;

  TMenuModel = record
    Count: LongInt;
    Entries: array[0..MenuMax - 1] of TMenuEntry;
    { Пункти, що не вл╕зли в MenuMax. Мовчазне обр╕зання маскувало б
      ╖х: людина бачить 64 пункти й не зна╓, що решта ╕сну╓. }
    Truncated: Boolean;
    Dropped: LongInt;
  end;

{ Текст скорочення: "Ctrl+Shift+A". Порожн╕й рядок, якщо скорочення нема. }
function ShortcutToText(const S: TActionShortcut): TActionShortcutText;

{ Пункти меню для контексту, впорядкован╕ за Order. }
function BuildMenu(const Registry: TActionRegistry;
  Context: TActionContext): TMenuModel;

implementation

function ShortcutToText(const S: TActionShortcut): TActionShortcutText;
begin
  Result := '';
  if not S.Present then Exit;
  if (S.Modifiers and ActionModCtrl) <> 0 then Result := Result + 'Ctrl+';
  if (S.Modifiers and ActionModAlt) <> 0 then Result := Result + 'Alt+';
  if (S.Modifiers and ActionModShift) <> 0 then Result := Result + 'Shift+';
  if (S.Modifiers and ActionModSuper) <> 0 then Result := Result + 'Super+';
  if S.Key > 0 then
    Result := Result + Chr(S.Key);
end;

function BuildMenu(const Registry: TActionRegistry;
  Context: TActionContext): TMenuModel;
var
  I, J, N: LongInt;
  Tmp: TMenuEntry;
  E: TMenuEntry;
begin
  Result.Count := 0;
  Result.Truncated := False;
  Result.Dropped := 0;
  for I := 0 to Registry.Count - 1 do
  begin
    if not (Context in Registry.Items[I].Contexts) then Continue;
    if Result.Count >= MenuMax then
    begin
      { Раху╓мо ВСЕ, що в╕дс╕яли, а не лише перший: ╕накше число
        применшу╓ втрату. }
      Result.Truncated := True;
      Inc(Result.Dropped);
      Continue;
    end;

    E.ActionIndex := I;
    E.Caption := Registry.Items[I].Caption;
    E.Group := Registry.Items[I].Group;
    E.Order := Registry.Items[I].Order;
    E.Enabled := Registry.Items[I].Availability = aaEnabled;
    E.Checked := Registry.Items[I].Checked;
    E.DisabledReason := Registry.Items[I].DisabledReason;
    E.ShortcutText := ShortcutToText(Registry.Items[I].Shortcut);

    Result.Entries[Result.Count] := E;
    Inc(Result.Count);
  end;

  { Вставками за Order, стаб╕льно. }
  N := Result.Count;
  for I := 1 to N - 1 do
    for J := I downto 1 do
      if Result.Entries[J].Order < Result.Entries[J - 1].Order then
      begin
        Tmp := Result.Entries[J];
        Result.Entries[J] := Result.Entries[J - 1];
        Result.Entries[J - 1] := Tmp;
      end
      else
        Break;
end;

end.
