{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест д╕аграм В╕рта: чи справд╕ будуються, а не зшит╕ з рядк╕в. }
program vy_wirth_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Failures := 0;

  Check('посл╕довн╕сть зшива╓ через ──',
    WirthSeq(['a', 'b']) = 'a ── b');
  Check('порожня частина не лиша╓ зайвих рисок',
    WirthSeq(['a', '', 'b']) = 'a ── b');
  Check('необов''язкове в дужках',
    WirthOptional('x') = '[ x ]');
  Check('повторення у ф╕гурних',
    WirthRepeat('x') = '{ x }');
  Check('розвилка ма╓ обидв╕ г╕лки',
    HasText(WirthChoice(['a', 'b']), '┬─ a ─┬') and
    HasText(WirthChoice(['a', 'b']), '└─ b ─┘'));
  Check('правило ма╓ ╕м''я ╕ д╕аграму',
    HasText(WirthRuleText('вираз', 'x'), 'вираз = ── x ──'));

  WirthInit(T);
  Check('таблиця не порожня', T.Count >= 5);

  S := WirthFind(T, 'оператор');
  Check('оператор знайдено', S <> '');
  Check('оператор зна╓ if', HasText(S, '"if"'));
  Check('оператор зна╓ while', HasText(S, '"while"'));
  Check('оператор зна╓ for', HasText(S, '"for"'));
  Check('оператор зна╓ repeat', HasText(S, '"repeat"'));

  S := WirthFind(T, 'вираз');
  Check('вираз зна╓ пор╕вняння', HasText(S, '"<="'));
  Check('вираз НЕ зна╓ is', not HasText(S, '"is"'));
  Check('вираз НЕ зна╓ in', not HasText(S, '"in"'));

  S := WirthFind(T, 'множник');
  Check('множник зна╓ div', HasText(S, '"div"'));
  Check('множник НЕ зна╓ похилого д╕лення', not HasText(S, '"/"'));

  Check('програма ╓ в таблиц╕', WirthFind(T, 'програма') <> '');
  Check('програма зна╓ program', HasText(WirthFind(T, 'програма'), '"program"'));
  Check('модуль зна╓ interface',
    HasText(WirthFind(T, 'модуль'), '"interface"'));
  Check('вживання зна╓ uses', HasText(WirthFind(T, 'вживання'), '"uses"'));
  Check('оголошення перел╕чу╓ розд╕ли',
    HasText(WirthFind(T, 'оголошення'), 'розд╕л-сталих'));
  Check('п╕дпрограма зна╓ function',
    HasText(WirthFind(T, 'п╕дпрограма'), '"function"'));
  Check('параметри мають дужки',
    HasText(WirthFind(T, 'параметри'), '"("'));
  Check('асемблер зна╓ asm', HasText(WirthFind(T, 'асемблер'), '"asm"'));
  Check('розд╕л-сталих зна╓ const',
    HasText(WirthFind(T, 'розд╕л-сталих'), '"const"'));
  Check('розд╕л-тип╕в зна╓ type',
    HasText(WirthFind(T, 'розд╕л-тип╕в'), '"type"'));
  Check('розд╕л-зм╕нних зна╓ var',
    HasText(WirthFind(T, 'розд╕л-зм╕нних'), '"var"'));
  Check('т╕ло зна╓ forward', HasText(WirthFind(T, 'т╕ло'), '"forward"'));
  Check('рядок зна╓ ╕нструкц╕ю',
    HasText(WirthFind(T, 'рядок'), '╕нструкц╕я'));
  Check('поля мають двокрапку', HasText(WirthFind(T, 'поля'), '"^":') or
    HasText(WirthFind(T, 'поля'), '":"'));
  Check('меж╕ мають д╕апазон', HasText(WirthFind(T, 'меж╕'), '".."'));
  Check('╓ правило ╕мен╕', WirthFind(T, '╕м''я') <> '');
  Check('╓ складене ╕м''я', HasText(WirthFind(T, 'складене-╕м''я'), '"."'));
  Check('╓ чинник', WirthFind(T, 'чинник') <> '');
  Check('╓ належить', HasText(WirthFind(T, 'належить'), '"in"'));
  Check('╓ пам''ять', HasText(WirthFind(T, 'пам''ять'), '"["'));
  Check('╓ м╕тки', WirthFind(T, 'м╕тки') <> '');
  Check('покриття документа: 36 правил', T.Count = 36);
  Check('таблиця не переповнена', T.Count <= WirthMaxRules);

  Check('нев╕доме правило да╓ порожньо', WirthFind(T, 'нема такого') = '');
  Check('if веде до оператора', WirthRuleForKeyword('if') = 'оператор');
  Check('asm веде до асемблера', WirthRuleForKeyword('asm') = 'асемблер');
  Check('program веде до програми', WirthRuleForKeyword('program') = 'програма');
  Check('unit веде до модуля', WirthRuleForKeyword('unit') = 'модуль');
  Check('procedure веде до п╕дпрограми', WirthRuleForKeyword('procedure') = 'п╕дпрограма');
  Check('const веде до оголошень', WirthRuleForKeyword('const') = 'оголошення');
  Check('record веде до типу', WirthRuleForKeyword('record') = 'тип');
  Check('div веде до множника', WirthRuleForKeyword('div') = 'множник');
  Check('звичайне слово н╕куди не веде', WirthRuleForKeyword('к╕нь') = '');

  if Failures = 0 then
    WriteLn('vy_wirth: ус╕ перев╕рки пройшли')
  else
  begin
    WriteLn('vy_wirth: ', Failures, ' невдач');
    Halt(1);
  end;
end.
