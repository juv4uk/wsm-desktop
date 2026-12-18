{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест модел╕ меню д╕й: текст скорочення, в╕дб╕р за контекстом,
  порядок пункт╕в ╕ перенесення стану. Без кадру - усе чистими
  функц╕ями над ре╓стром. }
program vy_actions_menu_selftest;
{$mode objfpc}{$H+}
uses SysUtils, vy_actions, vy_actions_menu;
var Fails, Checks: LongInt;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

function MkShortcut(APresent: Boolean; AKey, AMods: LongInt): TActionShortcut;
begin
  Result.Present := APresent;
  Result.Key := AKey;
  Result.Modifiers := AMods;
end;

procedure AddSpec(var R: TActionRegistry; const Id, Cap: string;
  Order: LongInt; Ctx: TActionContexts; Avail: TActionAvailability);
begin
  R.Items[R.Count].Identifier := Id;
  R.Items[R.Count].Caption := Cap;
  R.Items[R.Count].Order := Order;
  R.Items[R.Count].Contexts := Ctx;
  R.Items[R.Count].Availability := Avail;
  Inc(R.Count);
end;

procedure TestShortcutText;
begin
  { Нема скорочення - нема тексту. Порожн╕й рядок, а не "Ctrl+" чи
    щось вигадане: п╕дпис мусить чесно мовчати. }
  Check(#$C2#$C5#$DA' '#$D3#$CB#$CF#$D2#$CF#$DE#$C5#$CE#$CE#$D1' - '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF'',
    ShortcutToText(MkShortcut(False, Ord('A'), ActionModCtrl)) = '');

  Check(#$CF#$C4#$C9#$CE' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2'',
    ShortcutToText(MkShortcut(True, Ord('A'), ActionModCtrl)) = 'Ctrl+A');

  { Порядок модиф╕катор╕в ф╕ксований кодом: Ctrl, Alt, Shift, Super.
    ╤накше той самий наб╕р давав би р╕зн╕ п╕дписи. }
  Check(#$D0#$CF#$D2#$D1#$C4#$CF#$CB' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$A6#$D7'',
    ShortcutToText(MkShortcut(True, Ord('A'),
      ActionModCtrl or ActionModAlt or ActionModShift or ActionModSuper))
    = 'Ctrl+Alt+Shift+Super+A');

  Check(#$C2#$C5#$DA' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$A6#$D7' - '#$D3#$C1#$CD#$C1' '#$CC#$A6#$D4#$C5#$D2#$C1'',
    ShortcutToText(MkShortcut(True, Ord('X'), 0)) = 'X');

  { Клав╕ша 0 - лише модиф╕катори, без хвоста. }
  Check(#$C2#$C5#$DA' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' - '#$CC#$C9#$DB#$C5' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$C9'',
    ShortcutToText(MkShortcut(True, 0, ActionModShift)) = 'Shift+');
end;

procedure TestBuildMenu;
var
  R: TActionRegistry;
  M: TMenuModel;
begin
  ActionRegistryInit(R);
  M := BuildMenu(R, acDesk);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$C5#$A4#$D3#$D4#$D2' - '#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$CD#$C5#$CE#$C0'', M.Count = 0);

  ActionRegistryInit(R);
  AddSpec(R, 'a', #$F0#$C5#$D2#$DB#$C1'', 10, [acDesk], aaEnabled);
  AddSpec(R, 'b', #$E4#$D2#$D5#$C7#$C1'', 20, [acWindow], aaEnabled);
  AddSpec(R, 'c', #$F4#$D2#$C5#$D4#$D1'', 5, [acDesk], aaDisabled);

  M := BuildMenu(R, acDesk);
  Check(#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4' '#$D7#$A6#$C4#$D3#$A6#$C0#$A4' '#$DE#$D5#$D6#$C5'', M.Count = 2);
  Check(#$D0#$CF#$D2#$D1#$C4#$CF#$CB' '#$DA#$C1' Order: 5 '#$D0#$C5#$D2#$C5#$C4' 10',
    (M.Entries[0].Order = 5) and (M.Entries[1].Order = 10));

  M := BuildMenu(R, acWindow);
  Check(#$A6#$CE#$DB#$C9#$CA' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4' - '#$A6#$CE#$DB#$C9#$CA' '#$CE#$C1#$C2#$A6#$D2'', M.Count = 1);
  Check(#$D5' '#$D7#$A6#$CB#$CE#$A6' '#$D3#$C1#$CD#$C5' '#$C4#$D2#$D5#$C7#$C1'', M.Entries[0].Caption = #$E4#$D2#$D5#$C7#$C1'');

  { Стан переноситься: вимкнене лиша╓ться вимкненим ╕з причиною. }
  ActionRegistryInit(R);
  AddSpec(R, 'd', #$F7#$C9#$CD#$CB#$CE#$C5#$CE#$C1'', 1, [acDesk], aaDisabled);
  R.Items[0].DisabledReason := #$CE#$C5#$CD#$C1#$A4' '#$DA#$C1#$CC#$A6#$DA#$C1'';
  M := BuildMenu(R, acDesk);
  Check(#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C5' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C9#$CD'', not M.Entries[0].Enabled);
  Check(#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$C1'', M.Entries[0].DisabledReason = #$CE#$C5#$CD#$C1#$A4' '#$DA#$C1#$CC#$A6#$DA#$C1'');

  { Скорочення потрапля╓ в пункт як текст. }
  ActionRegistryInit(R);
  AddSpec(R, 'e', #$FA#$A6' '#$D3#$CB#$CF#$D2#$CF#$DE#$C5#$CE#$CE#$D1#$CD'', 1, [acDesk], aaEnabled);
  R.Items[0].Shortcut := MkShortcut(True, Ord('S'), ActionModCtrl);
  M := BuildMenu(R, acDesk);
  Check(#$D4#$C5#$CB#$D3#$D4' '#$D3#$CB#$CF#$D2#$CF#$DE#$C5#$CE#$CE#$D1' '#$D7' '#$D0#$D5#$CE#$CB#$D4#$A6'', M.Entries[0].ShortcutText = 'Ctrl+S');

  { Стаб╕льн╕сть: однаковий Order не переставля╓ пункти м╕ж собою. }
  ActionRegistryInit(R);
  AddSpec(R, 'f', #$F0#$C5#$D2#$DB#$C1' '#$DA#$C1' '#$D0#$CF#$D2#$D1#$C4#$CB#$CF#$CD'', 7, [acDesk], aaEnabled);
  AddSpec(R, 'g', #$E4#$D2#$D5#$C7#$C1' '#$DA#$C1' '#$D0#$CF#$D2#$D1#$C4#$CB#$CF#$CD'', 7, [acDesk], aaEnabled);
  M := BuildMenu(R, acDesk);
  Check(#$CF#$C4#$CE#$C1#$CB#$CF#$D7#$C9#$CA' Order '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$D0#$CF#$D2#$D1#$C4#$CF#$CB' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5'',
    (M.Entries[0].Caption = #$F0#$C5#$D2#$DB#$C1' '#$DA#$C1' '#$D0#$CF#$D2#$D1#$C4#$CB#$CF#$CD'') and
    (M.Entries[1].Caption = #$E4#$D2#$D5#$C7#$C1' '#$DA#$C1' '#$D0#$CF#$D2#$D1#$C4#$CB#$CF#$CD''));
end;

procedure TestTruncation;
var
  R: TActionRegistry;
  M: TMenuModel;
  I: LongInt;
  Id, Cap: string;
begin
  { Р╕вно на меж╕ - не обр╕зано. }
  ActionRegistryInit(R);
  for I := 0 to MenuMax - 1 do
  begin
    Id := 'a' + IntToStr(I);
    Cap := #$F0#$D5#$CE#$CB#$D4' ' + IntToStr(I);
    AddSpec(R, Id, Cap, I, [acDesk], aaEnabled);
  end;
  M := BuildMenu(R, acDesk);
  Check(#$D2#$A6#$D7#$CE#$CF' MenuMax - '#$D5#$D3#$C5' '#$D7#$CC#$A6#$DA#$CC#$CF'', M.Count = MenuMax);
  Check(#$D2#$A6#$D7#$CE#$CF' MenuMax - '#$CE#$C5' '#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CF'', not M.Truncated);
  Check(#$D2#$A6#$D7#$CE#$CF' MenuMax - '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D7#$D4#$D2#$C1#$DE#$C5#$CE#$CF'', M.Dropped = 0);

  { На один б╕льше - обр╕зано, ╕ це ВИДНО. Мовчазне обр╕зання
    маскувало б пункт: людина бачить меню й не зна╓, що решта ╕сну╓. }
  ActionRegistryInit(R);
  for I := 0 to MenuMax do
  begin
    Id := 'b' + IntToStr(I);
    Cap := #$F0#$D5#$CE#$CB#$D4' ' + IntToStr(I);
    AddSpec(R, Id, Cap, I, [acDesk], aaEnabled);
  end;
  M := BuildMenu(R, acDesk);
  Check(#$D0#$CF#$CE#$C1#$C4' '#$CD#$C5#$D6#$D5' - '#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CF'', M.Truncated);
  Check(#$D0#$CF#$CE#$C1#$C4' '#$CD#$C5#$D6#$D5' - '#$D2#$A6#$D7#$CE#$CF' '#$CF#$C4#$C9#$CE' '#$DA#$C1#$CA#$D7#$C9#$CA'', M.Dropped = 1);
  Check(#$D0#$CF#$CE#$C1#$C4' '#$CD#$C5#$D6#$D5' - '#$CD#$C5#$CE#$C0' '#$D0#$CF#$D7#$CE#$C5'', M.Count = MenuMax);

  { В╕дс╕ян╕ контекстом НЕ рахуються як втрачен╕: вони не мали
    потрапити в це меню взагал╕. }
  ActionRegistryInit(R);
  for I := 0 to MenuMax - 1 do
  begin
    Id := 'c' + IntToStr(I);
    Cap := #$F0#$D5#$CE#$CB#$D4' ' + IntToStr(I);
    AddSpec(R, Id, Cap, I, [acDesk], aaEnabled);
  end;
  AddSpec(R, 'd', #$FE#$D5#$D6#$C9#$CA' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4'', 1, [acWindow], aaEnabled);
  M := BuildMenu(R, acDesk);
  Check(#$DE#$D5#$D6#$C9#$CA' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4' '#$CE#$C5' '#$D2#$C1#$C8#$D5#$A4#$D4#$D8#$D3#$D1' '#$D7#$D4#$D2#$C1#$D4#$CF#$C0'',
    (not M.Truncated) and (M.Dropped = 0));
end;

begin
  WriteLn('== '#$ED#$CF#$C4#$C5#$CC#$D8' '#$CD#$C5#$CE#$C0' '#$C4#$A6#$CA' ==');
  TestShortcutText;
  TestBuildMenu;
  TestTruncation;

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL'); Halt(1); end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
