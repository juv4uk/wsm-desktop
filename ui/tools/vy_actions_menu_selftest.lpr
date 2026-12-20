{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_actions_menu_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
uses SysUtils, vy_actions, vy_actions_menu;
var R: TActionRegistry; E: TActionError; Fails, Checks: LongInt; M: TMenuModel; Sc: TActionShortcut;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

procedure Add(const Id, Cap, Grp: string; Ord_: LongInt;
  Ctx: TActionContexts; Avail: TActionAvailability; Reason: string);
var S: TActionSpec;
begin
  S.Identifier := Id; S.Caption := Cap; S.Group := Grp; S.Order := Ord_;
  S.Shortcut.Present := False; S.Shortcut.Key := 0;
  S.Shortcut.Modifiers := 0; S.Checked := False;
  S.Availability := Avail; S.DisabledReason := Reason; S.Contexts := Ctx;
  ActionRegistryRegister(R, S, E);
end;

begin
  Fails := 0; Checks := 0;
  WriteLn('== Меню з моделі дій ==');
  ActionRegistryInit(R);
  Add('b.second', 'Друга', 'file', 20, [acDesk], aaEnabled, '');
  Add('a.first', 'Перша', 'file', 10, [acDesk], aaEnabled, '');
  Add('c.window', '÷іконна', 'win', 5, [acWindow], aaEnabled, '');
  Add('d.off', '÷имкнена', 'sys', 30, [acDesk], aaDisabled, 'немає ядра');

  M := BuildMenu(R, acDesk);
  Check('у контексті столу - три дії', M.Count = 3);
  Check('порядок за Order', (M.Entries[0].Caption = 'Перша') and
    (M.Entries[1].Caption = 'Друга') and (M.Entries[2].Caption = '÷имкнена'));
  Check('віконна дія не потрапила', M.Entries[0].Caption <> '÷іконна');
  Check('вимкнена лишилась у списку', M.Entries[2].Caption = '÷имкнена');
  Check('і позначена вимкненою', not M.Entries[2].Enabled);
  Check('з причиною', M.Entries[2].DisabledReason = 'немає ядра');

  M := BuildMenu(R, acWindow);
  Check('у контексті вікна - одна', M.Count = 1);
  Check('саме віконна', M.Entries[0].Caption = '÷іконна');

  Sc.Present := True; Sc.Key := Ord('A'); Sc.Modifiers := 0;
  Check('скорочення без модифікаторів', ShortcutToText(Sc) = 'A');
  Sc.Modifiers := ActionModCtrl or ActionModShift;
  Check('Ctrl+Shift', ShortcutToText(Sc) = 'Ctrl+Shift+A');

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
