{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
program vy_actions_package_selftest;
{$mode fpc}{$H+}{$CODEPAGE UTF8}
uses SysUtils, vy_actions, vy_actions_package, vy_card, vy_cmd, vy_events, cwstring;
var
  R: TActionRegistry;
  E: TActionError;
  Fails, Checks: LongInt;
  Specs: array[0..1] of TActionSpec;
  CardSpecs: array[0..CardActionMax - 1] of TActionSpec;
  SmallSpecs: array[0..1] of TActionSpec;
  CardCount, SmallCount: LongInt;
  SelId: string;
  Card: TCard;
  CE: string;
  CardText: string;
  Good: string;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

procedure MkSpec(var S: TActionSpec; const Id, Cap: string);
begin
  S.Identifier := Id; S.Caption := Cap;
  S.Shortcut.Present := False;
  S.Availability := aaEnabled; S.DisabledReason := '';
  S.Checked := False; S.Group := 'pkg'; S.Order := 0;
  S.Contexts := [acWindow];
end;



{ Читає текст файлу цілком; False, якщо файлу немає (тест тоді пропускає приклад). }
function ReadText(const Name: string; var Text2: string): Boolean;
var
  F: Text;
  Line: string;
begin
  Text2 := '';
  ReadText := False;
  if not FileExists(Name) then
    Exit;
  { Без try..finally: у FPC mode винятків немає (#3413), тож файл
    закривається просто після циклу. }
  Assign(F, Name);
  Reset(F);
  while not Eof(F) do
  begin
    ReadLn(F, Line);
    Text2 := Text2 + Line + #10;
  end;
  Close(F);
  ReadText := True;
end;

function Num(V: LongInt): string;
begin
  Num := IntToStr(V);
end;

{ Картка з тим самим заголовком, що й справжній пакет, і заданим текстом меню. }
function CardOf(const MenuText: string; var C: TCard; var Err: string): Boolean;
begin
  CardOf := CardParse(
    'card=1' + #10 + 'id=notes' + #10 + 'version=1.0' + #10 + 'title=Нотатки' + #10 +
    'licence=LicenseRef-VOLNOSTI' + #10 + 'system=0.1' + #10 + 'icon=i' + #10 + MenuText,
    C, Err);
end;

{ Картка з ItemCount діями без скорочень: потрібна, щоб дійти до стелі реєстру. }
function ManyActionsCard(ItemCount: LongInt): string;
var
  M, I, N: LongInt;
begin
  ManyActionsCard := '';
  N := 0;
  for M := 1 to 9 do
  begin
    ManyActionsCard := ManyActionsCard + 'menu.' + Num(M) + '.title=M' + Num(M) + #10;
    for I := 1 to 16 do
    begin
      Inc(N);
      if N > ItemCount then
        Break;
      ManyActionsCard := ManyActionsCard + 'menu.' + Num(M) + '.item.' + Num(I) + '=A||c' + Num(N) + #10;
    end;
    if N >= ItemCount then
      Break;
  end;
end;

begin
  Fails := 0; Checks := 0;
  WriteLn('== Дії пакета ==');

  ActionRegistryInit(R);
  MkSpec(Specs[0], 'open', 'Відкрити в пакеті');
  MkSpec(Specs[1], 'close', 'Закрити в пакеті');

  Check('реєстрація успішна',
    RegisterPackageActions(R, 'notes', Specs, E) and (E = ''));
  Check('дія отримала префікс',
    ActionRegistryFindId(R, 'pkg.notes.open') >= 0);
  Check('і друга теж',
    ActionRegistryFindId(R, 'pkg.notes.close') >= 0);

  Check('повторна реєстрація - відмова',
    not RegisterPackageActions(R, 'notes', Specs, E));
  Check('з причиною', E <> '');

  ActionRegistryInit(R);
  Check('порожній пакет - відмова',
    not RegisterPackageActions(R, '', Specs, E));

  ActionRegistryInit(R);
  MkSpec(Specs[0], 'system.shutdown', 'Підмінити систему');
  Check('зайняти system. не можна',
    not RegisterPackageActions(R, 'evil', Specs, E));
  Check('і причина згадує систему', Pos('систем', E) > 0);

  { --- меню картки стає діями моделі (#1702) --- }
  WriteLn('== Меню картки ==');
  Good := 'menu.1.title=Файл' + #10 +
          'menu.1.item.1=Відкрити|Ctrl+O|open' + #10 +
          'menu.1.item.2=-' + #10 +
          'menu.1.item.3=Зберегти|Ctrl+S|save' + #10 +
          'menu.2.title=Вигляд' + #10 +
          'menu.2.item.1=Оновити||refresh' + #10;
  Check('картка з меню розбирається', CardOf(Good, Card, CE));

  ActionRegistryInit(R);
  Check('пункти картки стають діями', CardMenuActionSpecs(Card, CardSpecs, CardCount, E) and (E = ''));
  Check('розділювач дією не став', CardCount = 3);
  Check('ідентифікатори - з команд картки',
    (CardSpecs[0].Identifier = 'open') and (CardSpecs[1].Identifier = 'save') and
    (CardSpecs[2].Identifier = 'refresh'));
  Check('підписи - з тексту пунктів',
    (CardSpecs[0].Caption = 'Відкрити') and (CardSpecs[2].Caption = 'Оновити'));
  Check('група дії - токен пакета',
    (CardSpecs[0].Group = 'notes') and (CardSpecs[2].Group = 'notes'));
  Check('заголовок меню лишається в картці',
    (Card.Menu[0].Title = 'Файл') and (Card.Menu[1].Title = 'Вигляд'));
  Check('порядок - місце пункту в меню',
    (CardSpecs[0].Order = 0) and (CardSpecs[1].Order = 2) and (CardSpecs[2].Order = 0));
  Check('скорочення взято з підказки',
    CardSpecs[0].Shortcut.Present and (CardSpecs[0].Shortcut.Key = Ord('o')) and
    (CardSpecs[0].Shortcut.Modifiers = modCtrl));
  Check('порожня підказка - без скорочення', not CardSpecs[2].Shortcut.Present);

  ActionRegistryInit(R);
  Check('реєстрація з картки успішна', CardMenuActionsRegister(R, Card, E) and (E = ''));
  Check('програма бачить лише свої ідентифікатори',
    (ActionRegistryFindId(R, 'pkg.notes.open') >= 0) and
    (ActionRegistryFindId(R, 'pkg.notes.save') >= 0) and
    (ActionRegistryFindId(R, 'open') < 0));
  Check('повторна реєстрація тієї самої картки - відмова',
    not CardMenuActionsRegister(R, Card, E) and (E <> ''));

  Check('вільне скорочення пакета приймається',
    CardOf('menu.1.title=Ф' + #10 + 'menu.1.item.1=A|Ctrl+1|a' + #10, Card, CE) and
    CardMenuActionSpecs(Card, CardSpecs, CardCount, E) and (CardCount = 1) and
    CardSpecs[0].Shortcut.Present and (CardSpecs[0].Shortcut.Modifiers = modCtrl));
  Check('те саме скорочення двічі в картці відхиляється',
    CardOf('menu.1.title=Ф' + #10 + 'menu.1.item.1=A|Ctrl+1|a' + #10 +
           'menu.1.item.2=B|Ctrl+1|b' + #10, Card, CE) and
    not CardMenuActionSpecs(Card, CardSpecs, CardCount, E) and
    (Pos('зайняте', E) > 0));
  Check('скорочення стандартної команди відхиляється',
    CardOf('menu.1.title=Ф' + #10 + 'menu.1.item.1=A|Alt+F4|a' + #10, Card, CE) and
    not CardMenuActionSpecs(Card, CardSpecs, CardCount, E) and
    (Pos('стандартн', E) > 0));
  Check('повтор команди в картці відхиляється',
    CardOf('menu.1.title=Ф' + #10 + 'menu.1.item.1=A||open' + #10 +
           'menu.1.item.2=B||open' + #10, Card, CE) and
    not CardMenuActionSpecs(Card, CardSpecs, CardCount, E) and
    (Pos('вже оголошена', E) > 0));
  Check('буфер, менший за оголошення, відхиляється',
    CardOf(Good, Card, CE) and
    not CardMenuActionSpecs(Card, SmallSpecs, SmallCount, E) and
    (Pos('буфер', E) > 0));
  Check('понад стелю реєстру відхиляється',
    CardOf(ManyActionsCard(CardActionMax + 1), Card, CE) and
    not CardMenuActionSpecs(Card, CardSpecs, CardCount, E) and
    (Pos('більше ніж', E) > 0));
  Check('рівно стеля реєстру приймається',
    CardOf(ManyActionsCard(CardActionMax), Card, CE) and
    CardMenuActionSpecs(Card, CardSpecs, CardCount, E) and (CardCount = CardActionMax));
  Check('картка без меню не дає дій',
    CardOf('', Card, CE) and CardMenuActionSpecs(Card, CardSpecs, CardCount, E) and
    (CardCount = 0));
  Check('і реєстрація такої картки - відмова з причиною',
    not CardMenuActionsRegister(R, Card, E) and (Pos('жодної', E) > 0));


  { Приклад із дерева: картка "Годинника" мусить проходити ці правила без правок.
    Читаємо справжній файл, якщо запуск іде з кореня репозиторію. }
  WriteLn('== Приклад із дерева ==');
  if ReadText('ui/packages/hodynnyk/package.card', CardText) then
  begin
    Check('картка Годинника розбирається', CardParse(CardText, Card, CE));
    Check('її меню стає трьома діями',
      CardMenuActionSpecs(Card, CardSpecs, CardCount, E) and (CardCount = 3));
    Check('розділювач у ній дією не став',
      (CardSpecs[0].Identifier = 'show.digital') and
      (CardSpecs[1].Identifier = 'show.analog') and
      (CardSpecs[2].Identifier = 'window.close'));
    Check('Ctrl+1 і Ctrl+2 прийняті, хоч їх немає в переліку вбудованих програм',
      CardSpecs[0].Shortcut.Present and CardSpecs[1].Shortcut.Present and
      (CardSpecs[0].Shortcut.Key = Ord('1')) and (CardSpecs[1].Shortcut.Key = Ord('2')));
    ActionRegistryInit(R);
    Check('її дії реєструються під префіксом пакета',
      CardMenuActionsRegister(R, Card, E) and
      (ActionRegistryFindId(R, 'pkg.hodynnyk.show.digital') >= 0) and
      (ActionRegistryFindId(R, 'pkg.hodynnyk.window.close') >= 0));
  end
  else
    WriteLn('  SKIP  картки Годинника немає в цій теці');

  { --- вибраний пункт доходить до програми лише ідентифікатором (#1702) --- }
  WriteLn('== Вибір пункту меню ==');
  if ReadText('ui/packages/hodynnyk/package.card', CardText) and
    CardParse(CardText, Card, CE) then
  begin
    ActionRegistryInit(R);
    Check('дії картки зареєстровано', CardMenuActionsRegister(R, Card, E));
    Check('вибір доходить до програми',
      PackageSelectedActionId(R, Card.Id, 'pkg.hodynnyk.show.digital', SelId, E) and
      (SelId = 'show.digital') and (E = ''));
    Check('чужий пакет не віддається',
      not PackageSelectedActionId(R, Card.Id, 'pkg.other.show.digital', SelId, E) and
      (SelId = '') and (Pos('не належить', E) > 0));
    Check('неоголошена дія не віддається',
      not PackageSelectedActionId(R, Card.Id, 'pkg.hodynnyk.nope', SelId, E) and
      (Pos('реєстр', E) > 0));
    Check('порожній вибір відхиляється',
      not PackageSelectedActionId(R, Card.Id, '', SelId, E) and (E <> ''));
  end
  else
    WriteLn('  SKIP  картки Годинника немає в цій теці');


  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
