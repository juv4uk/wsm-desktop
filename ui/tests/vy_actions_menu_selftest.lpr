{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест моделі меню дій: текст скорочення, відбір за контекстом,
  порядок пунктів і перенесення стану. Без кадру - усе чистими
  функціями над реєстром. }
program vy_actions_menu_selftest;
{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}
uses {$IFDEF UNIX}cwstring,{$ENDIF} SysUtils, vy_actions, vy_actions_menu;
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
  { Нема скорочення - нема тексту. Порожній рядок, а не "Ctrl+" чи
    щось вигадане: підпис мусить чесно мовчати. }
  Check('без скорочення - порожньо',
    ShortcutToText(MkShortcut(False, Ord('A'), ActionModCtrl)) = '');

  Check('один модифікатор',
    ShortcutToText(MkShortcut(True, Ord('A'), ActionModCtrl)) = 'Ctrl+A');

  { Порядок модифікаторів фіксований кодом: Ctrl, Alt, Shift, Super.
    Інакше той самий набір давав би різні підписи. }
  Check('порядок модифікаторів',
    ShortcutToText(MkShortcut(True, Ord('A'),
      ActionModCtrl or ActionModAlt or ActionModShift or ActionModSuper))
    = 'Ctrl+Alt+Shift+Super+A');

  Check('без модифікаторів - сама літера',
    ShortcutToText(MkShortcut(True, Ord('X'), 0)) = 'X');

  { Клавіша 0 - лише модифікатори, без хвоста. }
  Check('без клавіші - лише модифікатори',
    ShortcutToText(MkShortcut(True, 0, ActionModShift)) = 'Shift+');
end;

procedure TestBuildMenu;
var
  R: TActionRegistry;
  M: TMenuModel;
begin
  ActionRegistryInit(R);
  M := BuildMenu(R, acDesk);
  Check('порожній реєстр - порожнє меню', M.Count = 0);

  ActionRegistryInit(R);
  AddSpec(R, 'a', 'Перша', 10, [acDesk], aaEnabled);
  AddSpec(R, 'b', 'Друга', 20, [acWindow], aaEnabled);
  AddSpec(R, 'c', 'Третя', 5, [acDesk], aaDisabled);

  M := BuildMenu(R, acDesk);
  Check('контекст відсіює чуже', M.Count = 2);
  Check('порядок за Order: 5 перед 10',
    (M.Entries[0].Order = 5) and (M.Entries[1].Order = 10));

  M := BuildMenu(R, acWindow);
  Check('інший контекст - інший набір', M.Count = 1);
  Check('у вікні саме друга', M.Entries[0].Caption = 'Друга');

  { Стан переноситься: вимкнене лишається вимкненим із причиною. }
  ActionRegistryInit(R);
  AddSpec(R, 'd', 'Вимкнена', 1, [acDesk], aaDisabled);
  R.Items[0].DisabledReason := 'немає заліза';
  M := BuildMenu(R, acDesk);
  Check('вимкнене лишається вимкненим', not M.Entries[0].Enabled);
  Check('причина перенесена', M.Entries[0].DisabledReason = 'немає заліза');

  { Скорочення потрапляє в пункт як текст. }
  ActionRegistryInit(R);
  AddSpec(R, 'e', 'Зі скороченням', 1, [acDesk], aaEnabled);
  R.Items[0].Shortcut := MkShortcut(True, Ord('S'), ActionModCtrl);
  M := BuildMenu(R, acDesk);
  Check('текст скорочення в пункті', M.Entries[0].ShortcutText = 'Ctrl+S');

  { Стабільність: однаковий Order не переставляє пункти між собою. }
  ActionRegistryInit(R);
  AddSpec(R, 'f', 'Перша за порядком', 7, [acDesk], aaEnabled);
  AddSpec(R, 'g', 'Друга за порядком', 7, [acDesk], aaEnabled);
  M := BuildMenu(R, acDesk);
  Check('однаковий Order зберігає порядок реєстру',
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
  { Рівно на межі - не обрізано. }
  ActionRegistryInit(R);
  for I := 0 to MenuMax - 1 do
  begin
    Id := 'a' + IntToStr(I);
    Cap := 'Пункт ' + IntToStr(I);
    AddSpec(R, Id, Cap, I, [acDesk], aaEnabled);
  end;
  M := BuildMenu(R, acDesk);
  Check('рівно MenuMax - усе влізло', M.Count = MenuMax);
  Check('рівно MenuMax - не обрізано', not M.Truncated);
  Check('рівно MenuMax - нічого не втрачено', M.Dropped = 0);

  { На один більше - обрізано, і це ВИДНО. Мовчазне обрізання
    маскувало б пункт: людина бачить меню й не знає, що решта існує. }
  ActionRegistryInit(R);
  for I := 0 to MenuMax do
  begin
    Id := 'b' + IntToStr(I);
    Cap := 'Пункт ' + IntToStr(I);
    AddSpec(R, Id, Cap, I, [acDesk], aaEnabled);
  end;
  M := BuildMenu(R, acDesk);
  Check('понад межу - обрізано', M.Truncated);
  Check('понад межу - рівно один зайвий', M.Dropped = 1);
  Check('понад межу - меню повне', M.Count = MenuMax);

  { Відсіяні контекстом НЕ рахуються як втрачені: вони не мали
    потрапити в це меню взагалі. }
  ActionRegistryInit(R);
  for I := 0 to MenuMax - 1 do
  begin
    Id := 'c' + IntToStr(I);
    Cap := 'Пункт ' + IntToStr(I);
    AddSpec(R, Id, Cap, I, [acDesk], aaEnabled);
  end;
  AddSpec(R, 'd', 'Чужий контекст', 1, [acWindow], aaEnabled);
  M := BuildMenu(R, acDesk);
  Check('чужий контекст не рахується втратою',
    (not M.Truncated) and (M.Dropped = 0));
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  WriteLn('== Модель меню дій ==');
  TestShortcutText;
  TestBuildMenu;
  TestTruncation;

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
