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

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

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
      { Рахуємо ВСЕ, що відсіяли, а не лише перший: інакше число
        применшує втрату. }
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

  { Вставками за Order, стабільно. }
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
