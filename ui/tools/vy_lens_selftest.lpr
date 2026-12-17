{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_lens_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_card, vy_lens;

var
  Fails, Checks: LongInt;
  L: TLens;
  Card: TCard;
  Access: TProgramAccess;
  I: LongInt;
  R: TCardRight;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then
    WriteLn('  PASS  ', N)
  else
  begin
    WriteLn('  FAIL  ', N);
    Inc(Fails);
  end;
end;

procedure InitCard(var C: TCard; const Name: string);
var
  Right: TCardRight;
begin
  C.Id := Name;
  C.Title := Name;
  for Right := Low(TCardRight) to High(TCardRight) do
    C.Rights[Right] := 'none';
end;

begin
  Fails := 0;
  Checks := 0;
  WriteLn('== Чарівна лінза ==');

  { Пакетна лінза читає чинний контракт TCard, а не окрему схему прав. }
  InitCard(Card, 'тихий');
  L := LensForPackage(Card);
  Check('усі права none — джерело повне', L.Complete);
  Check('усі права none — небезпек не заявлено', not LensHasDanger(L));
  Check('усі права none — єдиний факт про відсутність додаткових прав',
    (L.Count = 1) and
    (L.Facts[0].Text = 'додаткових прав не заявлено'));
  Check('бейдж не називає пакет безпечним', LensBadge(L) = 'додаткових прав немає');
  Check('найгірший рівень відомої картки — обмежений',
    LensWorstLevel(L) = flSafe);

  { Перевіряємо кожне реальне значення TCard.Rights. }
  InitCard(Card, 'змішаний');
  Card.Rights[crScreen] := 'own-window';
  Card.Rights[crKeyboard] := 'when-focused';
  Card.Rights[crClock] := 'read';
  Card.Rights[crFiles] := 'own-folder';
  Card.Rights[crNet] := 'ask';
  L := LensForPackage(Card);
  Check('змішані права: джерело повне', L.Complete);
  Check('змішані права: п''ять фактів', L.Count = 5);
  Check('own-window і own-folder — обмежені права',
    LensCountLevel(L, flSafe) = 2);
  Check('keyboard, clock і net ask — видимі інформаційні факти',
    LensCountLevel(L, flInfo) = 3);
  Check('картка не вигадує небезпеку', not LensHasDanger(L));
  Check('бейдж показує наявність дозволів',
    LensBadge(L) = 'є дозволи, які варто знати');
  Check('найгірший рівень змішаної картки — інформаційний',
    LensWorstLevel(L) = flInfo);
  Check('факт про запит мережі не прихований',
    L.Facts[4].Text = 'перед доступом до мережі запитує дозвіл');

  { Невідоме значення не перетворюється на none або flSafe. }
  InitCard(Card, 'невідомий');
  Card.Rights[crNet] := 'unrestricted';
  L := LensForPackage(Card);
  Check('невідоме право робить джерело неповним', not L.Complete);
  Check('невідоме право має окремий рівень',
    LensCountLevel(L, flUnknown) = 1);
  Check('невідоме право не отримує безпечний бейдж',
    LensBadge(L) = 'не перевірено');
  Check('найгірший рівень невідомої картки',
    LensWorstLevel(L) = flUnknown);

  { Runtime-запис описує тільки файли, тому весь огляд неповний. }
  Access.ReadsFiles := True;
  Access.WritesFiles := False;
  Access.SeesHostFiles := False;
  L := LensForProgram('читач', Access);
  Check('огляд лише файлового доступу неповний', not L.Complete);
  Check('огляд лише файлового доступу не заявляє небезпек',
    not LensHasDanger(L));
  Check('огляд лише файлового доступу має unknown-факт',
    LensCountLevel(L, flUnknown) = 1);
  Check('неповний огляд не виглядає безпечним',
    (LensBadge(L) = 'не перевірено') and
    (LensWorstLevel(L) = flUnknown));

  Access.ReadsFiles := True;
  Access.WritesFiles := True;
  Access.SeesHostFiles := True;
  L := LensForProgram('всеїд', Access);
  Check('бачить host і пише — дві явні небезпеки',
    LensCountLevel(L, flDanger) = 2);
  Check('явні небезпеки видимі навіть у неповному огляді',
    (LensBadge(L) = '2 ризики') and
    (LensWorstLevel(L) = flDanger));

  { Дозволено рівно 16 фактів. Сімнадцятий не губиться як «безпечний». }
  LensInit(L, lkDevice, 'межа');
  for I := 1 to LensMaxFacts do
    Check('додається факт у межах ' + IntToStr(I),
      LensAdd(L, flSafe, 'обмежений факт'));
  Check('16 фактів збережено', L.Count = LensMaxFacts);
  Check('17-й факт відхилено', not LensAdd(L, flDanger, 'небезпека'));
  Check('переповнення не змінює Count', L.Count = LensMaxFacts);
  Check('переповнення робить модель неповною', not L.Complete);
  Check('відкинутий 17-й факт не дає зеленого стану',
    (LensBadge(L) = 'не перевірено') and
    (LensWorstLevel(L) = flUnknown));

  { Якщо явна небезпека вже записана, неповнота не повинна її приховати. }
  LensInit(L, lkDevice, 'небезпека на межі');
  for I := 1 to LensMaxFacts - 1 do
    LensAdd(L, flSafe, 'обмежений факт');
  Check('небезпечний 16-й факт зберігається',
    LensAdd(L, flDanger, 'небезпечна дія'));
  Check('переповнення після небезпечного факту не ховає його',
    not LensAdd(L, flInfo, 'зайвий факт'));
  Check('явна небезпека має пріоритет над неповнотою',
    (LensBadge(L) = '1 ризик') and
    (LensWorstLevel(L) = flDanger));

  { Пошкоджений Count відхиляється до будь-якої індексації масиву. }
  LensInit(L, lkDevice, 'від''ємний Count');
  L.Count := -1;
  Check('Count=-1 відхиляється при записі',
    not LensAdd(L, flDanger, 'небезпечна дія'));
  Check('Count=-1 дає sentinel -1',
    LensCountLevel(L, flDanger) = -1);
  Check('Count=-1 має невідомий рівень і помилковий бейдж',
    (LensWorstLevel(L) = flUnknown) and
    (LensBadge(L) = 'помилка даних'));

  LensInit(L, lkDevice, 'Count за межею');
  L.Count := LensMaxFacts + 1;
  Check('Count>LensMaxFacts відхиляється при записі',
    not LensAdd(L, flDanger, 'небезпечна дія'));
  Check('Count>LensMaxFacts не читає масив поза межею',
    (LensCountLevel(L, flDanger) = -1) and
    (LensWorstLevel(L) = flUnknown) and
    (LensBadge(L) = 'помилка даних'));

  LensInit(L, lkDevice, 'порожня лінза');
  Check('порожня лінза не є безпечною',
    (LensBadge(L) = 'не перевірено') and
    (LensWorstLevel(L) = flUnknown));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
