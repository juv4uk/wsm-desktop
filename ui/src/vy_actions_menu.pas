{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Модель дій -> пункти меню.

  Місток між реєстром дій (#1698) і тим, що малює стрічку. Сам нічого
  не малює й не чіпає vy_wm: перетворює реєстр у впорядкований список
  пунктів для одного контексту.

  Правила:
    - показуємо лише дії, чий Contexts містить поточний контекст;
    - порядок - за Order, за рівних - за місцем у реєстрі;
    - недоступна дія ЛИШАЄТЬСЯ в списку, але позначена як вимкнена:
      ховати її означало б вдавати, що можливості немає взагалі. }

unit vy_actions_menu;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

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
    { Пункти, що не влізли в MenuMax. Мовчазне обрізання маскувало б
      їх: людина бачить 64 пункти й не знає, що решта існує. }
    Truncated: Boolean;
    Dropped: LongInt;
  end;

{ Текст скорочення: "Ctrl+Shift+A". Порожній рядок, якщо скорочення нема. }
function ShortcutToText(const S: TActionShortcut): TActionShortcutText;

{ Пункти меню для контексту, впорядковані за Order. }
function BuildMenu(const Registry: TActionRegistry;
  Context: TActionContext): TMenuModel;

implementation

function ShortcutToText(const S: TActionShortcut): TActionShortcutText;
begin
  ShortcutToText := '';
  if not S.Present then Exit;
  if (S.Modifiers and ActionModCtrl) <> 0 then ShortcutToText := ShortcutToText + 'Ctrl+';
  if (S.Modifiers and ActionModAlt) <> 0 then ShortcutToText := ShortcutToText + 'Alt+';
  if (S.Modifiers and ActionModShift) <> 0 then ShortcutToText := ShortcutToText + 'Shift+';
  if (S.Modifiers and ActionModSuper) <> 0 then ShortcutToText := ShortcutToText + 'Super+';
  if S.Key > 0 then
    ShortcutToText := ShortcutToText + Chr(S.Key);
end;

function BuildMenu(const Registry: TActionRegistry;
  Context: TActionContext): TMenuModel;
var
  I, J, N: LongInt;
  Tmp: TMenuEntry;
  E: TMenuEntry;
begin
  BuildMenu.Count := 0;
  BuildMenu.Truncated := False;
  BuildMenu.Dropped := 0;
  for I := 0 to Registry.Count - 1 do
  begin
    if not (Context in Registry.Items[I].Contexts) then Continue;
    if BuildMenu.Count >= MenuMax then
    begin
      { Рахуємо ВСЕ, що відсіяли, а не лише перший: інакше число
        применшує втрату. }
      BuildMenu.Truncated := True;
      Inc(BuildMenu.Dropped);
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

    BuildMenu.Entries[BuildMenu.Count] := E;
    Inc(BuildMenu.Count);
  end;

  { Вставками за Order, стабільно. }
  N := BuildMenu.Count;
  for I := 1 to N - 1 do
    for J := I downto 1 do
      if BuildMenu.Entries[J].Order < BuildMenu.Entries[J - 1].Order then
      begin
        Tmp := BuildMenu.Entries[J];
        BuildMenu.Entries[J] := BuildMenu.Entries[J - 1];
        BuildMenu.Entries[J - 1] := Tmp;
      end
      else
        Break;
end;

end.
