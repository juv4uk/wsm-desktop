{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест модел╕ меню д╕й: текст скорочення, в╕дб╕р за контекстом,
  порядок пункт╕в ╕ перенесення стану. Без кадру - усе чистими
  функц╕ями над ре╓стром. }
program vy_actions_menu_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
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
  Check('без скорочення - порожньо',
    ShortcutToText(MkShortcut(False, Ord('A'), ActionModCtrl)) = '');

  Check('один модиф╕катор',
    ShortcutToText(MkShortcut(True, Ord('A'), ActionModCtrl)) = 'Ctrl+A');

  { Порядок модиф╕катор╕в ф╕ксований кодом: Ctrl, Alt, Shift, Super.
    ╤накше той самий наб╕р давав би р╕зн╕ п╕дписи. }
  Check('порядок модиф╕катор╕в',
    ShortcutToText(MkShortcut(True, Ord('A'),
      ActionModCtrl or ActionModAlt or ActionModShift or ActionModSuper))
    = 'Ctrl+Alt+Shift+Super+A');

  Check('без модиф╕катор╕в - сама л╕тера',
    ShortcutToText(MkShortcut(True, Ord('X'), 0)) = 'X');

  { Клав╕ша 0 - лише модиф╕катори, без хвоста. }
  Check('без клав╕ш╕ - лише модиф╕катори',
    ShortcutToText(MkShortcut(True, 0, ActionModShift)) = 'Shift+');
end;

procedure TestBuildMenu;
var
  R: TActionRegistry;
  M: TMenuModel;
begin
  ActionRegistryInit(R);
  M := BuildMenu(R, acDesk);
  Check('порожн╕й ре╓стр - порожн╓ меню', M.Count = 0);

  ActionRegistryInit(R);
  AddSpec(R, 'a', 'Перша', 10, [acDesk], aaEnabled);
  AddSpec(R, 'b', 'Друга', 20, [acWindow], aaEnabled);
  AddSpec(R, 'c', 'Третя', 5, [acDesk], aaDisabled);

  M := BuildMenu(R, acDesk);
  Check('контекст в╕дс╕ю╓ чуже', M.Count = 2);
  Check('порядок за Order: 5 перед 10',
    (M.Entries[0].Order = 5) and (M.Entries[1].Order = 10));

  M := BuildMenu(R, acWindow);
  Check('╕нший контекст - ╕нший наб╕р', M.Count = 1);
  Check('у в╕кн╕ саме друга', M.Entries[0].Caption = 'Друга');

  { Стан переноситься: вимкнене лиша╓ться вимкненим ╕з причиною. }
  ActionRegistryInit(R);
  AddSpec(R, 'd', 'Вимкнена', 1, [acDesk], aaDisabled);
  R.Items[0].DisabledReason := 'нема╓ зал╕за';
  M := BuildMenu(R, acDesk);
  Check('вимкнене лиша╓ться вимкненим', not M.Entries[0].Enabled);
  Check('причина перенесена', M.Entries[0].DisabledReason = 'нема╓ зал╕за');

  { Скорочення потрапля╓ в пункт як текст. }
  ActionRegistryInit(R);
  AddSpec(R, 'e', 'З╕ скороченням', 1, [acDesk], aaEnabled);
  R.Items[0].Shortcut := MkShortcut(True, Ord('S'), ActionModCtrl);
  M := BuildMenu(R, acDesk);
  Check('текст скорочення в пункт╕', M.Entries[0].ShortcutText = 'Ctrl+S');

  { Стаб╕льн╕сть: однаковий Order не переставля╓ пункти м╕ж собою. }
  ActionRegistryInit(R);
  AddSpec(R, 'f', 'Перша за порядком', 7, [acDesk], aaEnabled);
  AddSpec(R, 'g', 'Друга за порядком', 7, [acDesk], aaEnabled);
  M := BuildMenu(R, acDesk);
  Check('однаковий Order збер╕га╓ порядок ре╓стру',
    (M.Entries[0].Caption = 'Перша за порядком') and
    (M.Entries[1].Caption = 'Друга за порядком'));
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
    Cap := 'Пункт ' + IntToStr(I);
    AddSpec(R, Id, Cap, I, [acDesk], aaEnabled);
  end;
  M := BuildMenu(R, acDesk);
  Check('р╕вно MenuMax - усе вл╕зло', M.Count = MenuMax);
  Check('р╕вно MenuMax - не обр╕зано', not M.Truncated);
  Check('р╕вно MenuMax - н╕чого не втрачено', M.Dropped = 0);

  { На один б╕льше - обр╕зано, ╕ це ВИДНО. Мовчазне обр╕зання
    маскувало б пункт: людина бачить меню й не зна╓, що решта ╕сну╓. }
  ActionRegistryInit(R);
  for I := 0 to MenuMax do
  begin
    Id := 'b' + IntToStr(I);
    Cap := 'Пункт ' + IntToStr(I);
    AddSpec(R, Id, Cap, I, [acDesk], aaEnabled);
  end;
  M := BuildMenu(R, acDesk);
  Check('понад межу - обр╕зано', M.Truncated);
  Check('понад межу - р╕вно один зайвий', M.Dropped = 1);
  Check('понад межу - меню повне', M.Count = MenuMax);

  { В╕дс╕ян╕ контекстом НЕ рахуються як втрачен╕: вони не мали
    потрапити в це меню взагал╕. }
  ActionRegistryInit(R);
  for I := 0 to MenuMax - 1 do
  begin
    Id := 'c' + IntToStr(I);
    Cap := 'Пункт ' + IntToStr(I);
    AddSpec(R, Id, Cap, I, [acDesk], aaEnabled);
  end;
  AddSpec(R, 'd', 'Чужий контекст', 1, [acWindow], aaEnabled);
  M := BuildMenu(R, acDesk);
  Check('чужий контекст не раху╓ться втратою',
    (not M.Truncated) and (M.Dropped = 0));
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  WriteLn('== Модель меню д╕й ==');
  TestShortcutText;
  TestBuildMenu;
  TestTruncation;

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
