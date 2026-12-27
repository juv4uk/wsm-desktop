{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест діаграм Вірта: чи справді будуються, а не зшиті з рядків. }
program vy_wirth_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  vy_wirth;

var
  Failures: LongInt;

procedure Check(const What: string; Ok: Boolean);
begin
  if Ok then
    WriteLn('ok   ', What)
  else
  begin
    WriteLn('FAIL ', What);
    Inc(Failures);
  end;
end;

function HasText(const Haystack, Needle: string): Boolean;
begin
  Result := Pos(Needle, Haystack) > 0;
end;

var
  T: TWirthTable;
  S: string;
begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Failures := 0;

  Check('послідовність зшиває через ──',
    WirthSeq(['a', 'b']) = 'a ── b');
  Check('порожня частина не лишає зайвих рисок',
    WirthSeq(['a', '', 'b']) = 'a ── b');
  Check('необов''язкове в дужках',
    WirthOptional('x') = '[ x ]');
  Check('повторення у фігурних',
    WirthRepeat('x') = '{ x }');
  Check('розвилка має обидві гілки',
    HasText(WirthChoice(['a', 'b']), '┬─ a ─┬') and
    HasText(WirthChoice(['a', 'b']), '└─ b ─┘'));
  Check('правило має ім''я і діаграму',
    HasText(WirthRuleText('вираз', 'x'), 'вираз = ── x ──'));

  WirthInit(T);
  Check('таблиця не порожня', T.Count >= 5);

  S := WirthFind(T, 'оператор');
  Check('оператор знайдено', S <> '');
  Check('оператор знає if', HasText(S, '"if"'));
  Check('оператор знає while', HasText(S, '"while"'));
  Check('оператор знає for', HasText(S, '"for"'));
  Check('оператор знає repeat', HasText(S, '"repeat"'));

  S := WirthFind(T, 'вираз');
  Check('вираз знає порівняння', HasText(S, '"<="'));
  Check('вираз НЕ знає is', not HasText(S, '"is"'));
  Check('вираз НЕ знає in', not HasText(S, '"in"'));

  S := WirthFind(T, 'множник');
  Check('множник знає div', HasText(S, '"div"'));
  Check('множник НЕ знає похилого ділення', not HasText(S, '"/"'));

  Check('програма є в таблиці', WirthFind(T, 'програма') <> '');
  Check('програма знає program', HasText(WirthFind(T, 'програма'), '"program"'));
  Check('модуль знає interface',
    HasText(WirthFind(T, 'модуль'), '"interface"'));
  Check('вживання знає uses', HasText(WirthFind(T, 'вживання'), '"uses"'));
  Check('оголошення перелічує розділи',
    HasText(WirthFind(T, 'оголошення'), 'розділ-сталих'));
  Check('підпрограма знає function',
    HasText(WirthFind(T, 'підпрограма'), '"function"'));
  Check('параметри мають дужки',
    HasText(WirthFind(T, 'параметри'), '"("'));
  Check('асемблер знає asm', HasText(WirthFind(T, 'асемблер'), '"asm"'));
  Check('розділ-сталих знає const',
    HasText(WirthFind(T, 'розділ-сталих'), '"const"'));
  Check('розділ-типів знає type',
    HasText(WirthFind(T, 'розділ-типів'), '"type"'));
  Check('розділ-змінних знає var',
    HasText(WirthFind(T, 'розділ-змінних'), '"var"'));
  Check('тіло знає forward', HasText(WirthFind(T, 'тіло'), '"forward"'));
  Check('рядок знає інструкцію',
    HasText(WirthFind(T, 'рядок'), 'інструкція'));
  Check('поля мають двокрапку', HasText(WirthFind(T, 'поля'), '"^":') or
    HasText(WirthFind(T, 'поля'), '":"'));
  Check('межі мають діапазон', HasText(WirthFind(T, 'межі'), '".."'));
  Check('є правило імені', WirthFind(T, 'ім''я') <> '');
  Check('є складене ім''я', HasText(WirthFind(T, 'складене-ім''я'), '"."'));
  Check('є чинник', WirthFind(T, 'чинник') <> '');
  Check('є належить', HasText(WirthFind(T, 'належить'), '"in"'));
  Check('є пам''ять', HasText(WirthFind(T, 'пам''ять'), '"["'));
  Check('є мітки', WirthFind(T, 'мітки') <> '');
  Check('покриття документа: 36 правил', T.Count = 36);
  Check('таблиця не переповнена', T.Count <= WirthMaxRules);

  Check('невідоме правило дає порожньо', WirthFind(T, 'нема такого') = '');
  Check('if веде до оператора', WirthRuleForKeyword('if') = 'оператор');
  Check('asm веде до асемблера', WirthRuleForKeyword('asm') = 'асемблер');
  Check('program веде до програми', WirthRuleForKeyword('program') = 'програма');
  Check('unit веде до модуля', WirthRuleForKeyword('unit') = 'модуль');
  Check('procedure веде до підпрограми', WirthRuleForKeyword('procedure') = 'підпрограма');
  Check('const веде до оголошень', WirthRuleForKeyword('const') = 'оголошення');
  Check('record веде до типу', WirthRuleForKeyword('record') = 'тип');
  Check('div веде до множника', WirthRuleForKeyword('div') = 'множник');
  Check('звичайне слово нікуди не веде', WirthRuleForKeyword('кінь') = '');

  if Failures = 0 then
    WriteLn('vy_wirth: усі перевірки пройшли')
  else
  begin
    WriteLn('vy_wirth: ', Failures, ' невдач');
    Halt(1);
  end;
end.
