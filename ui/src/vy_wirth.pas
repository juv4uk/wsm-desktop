{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Синтаксичн╕ д╕аграми В╕рта для "Листочка".

  Редактор ма╓ показувати граматику т╕╓╖ конструкц╕╖, на як╕й сто╖ть
  курсор, не в╕дкриваючи документац╕ю. Цей модуль - джерело цих
  д╕аграм: в╕н буду╓ ╖х ╕з частин, а не з готових рядк╕в, тож д╕аграма
  й правило не можуть роз╕йтися.

  Позначення те саме, що в docs/PASCAL-SUBSET-DIAGRAMS.md:
    ── A ──        обов'язкове
    ──[ A ]──      необов'язкове
    ──{ A }──      повторю╓ться нуль або б╕льше раз╕в
    ──┬─ A ─┬──    розвилка
      └─ B ─┘

  Модуль чистий: без SysUtils, без клас╕в, без керованих рядк╕в у
  структур╕ - щоб його з╕брала й К╕сточка.
}
unit vy_wirth;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

const
  WirthMaxRules = 40;

type
  { Правило граматики: ╕м'я л╕воруч в╕д "=", д╕аграма праворуч. }
  TWirthRule = record
    Name: string;
    Diagram: string;
  end;

  TWirthTable = record
    Rules: array[0..WirthMaxRules - 1] of TWirthRule;
    Count: LongInt;
  end;

{ Частини д╕аграми. Повертають готовий рядок у позначенн╕ вище. }
function WirthSeq(const Parts: array of string): string;
function WirthChoice(const Parts: array of string): string;
function WirthOptional(const Part: string): string;
function WirthRepeat(const Part: string): string;

{ Повне правило: "╕м'я = д╕аграма". }
function WirthRuleText(const Name, Diagram: string): string;

{ Таблиця правил п╕дмножини К╕сточки. }
procedure WirthInit(out Table: TWirthTable);
function WirthFind(const Table: TWirthTable; const Name: string): string;

{ ╤м'я правила, до якого належить слово мови. Порожн╕й рядок - не знали. }
function WirthRuleForKeyword(const Word: string): string;

implementation

function WirthSeq(const Parts: array of string): string;
var
  I: LongInt;
begin
  Result := '';
  for I := Low(Parts) to High(Parts) do
  begin
    if Parts[I] = '' then
      Continue;
    if Result <> '' then
      Result := Result + ' ── ';
    Result := Result + Parts[I];
  end;
end;

function WirthChoice(const Parts: array of string): string;
var
  I: LongInt;
begin
  Result := '';
  for I := Low(Parts) to High(Parts) do
  begin
    if Parts[I] = '' then
      Continue;
    if Result = '' then
      Result := '┬─ ' + Parts[I] + ' ─┬'
    else
      Result := Result + ' └─ ' + Parts[I] + ' ─┘';
    if I < High(Parts) then
      Result := Result + LineEnding + '  ';
  end;
end;

function WirthOptional(const Part: string): string;
begin
  Result := '[ ' + Part + ' ]';
end;

function WirthRepeat(const Part: string): string;
begin
  Result := '{ ' + Part + ' }';
end;

function WirthRuleText(const Name, Diagram: string): string;
begin
  Result := Name + ' = ── ' + Diagram + ' ──';
end;

procedure AddRule(var Table: TWirthTable; const Name, Diagram: string);
begin
  if Table.Count >= WirthMaxRules then
    Exit;
  Table.Rules[Table.Count].Name := Name;
  Table.Rules[Table.Count].Diagram := Diagram;
  Inc(Table.Count);
end;

procedure WirthInit(out Table: TWirthTable);
var
  Operands: string;
begin
  Table.Count := 0;
  Operands := WirthOptional(WirthRepeat(WirthSeq(['операнд', '","'])));
  AddRule(Table, 'оператор',
    WirthChoice(['складений',
      WirthSeq(['"if"', 'вираз', '"then"', 'оператор',
        WirthOptional(WirthSeq(['"else"', 'оператор']))]),
      WirthSeq(['"while"', 'вираз', '"do"', 'оператор']),
      WirthSeq(['"for"', '╕м''я', '":="', 'вираз', '"to"', 'вираз',
        '"do"', 'оператор']),
      WirthSeq(['"repeat"', WirthRepeat('оператор'), '"until"', 'вираз'])]));
  AddRule(Table, 'вираз',
    WirthSeq(['доданок',
      WirthRepeat(WirthSeq([WirthChoice(['"="', '"<>"', '"<"', '">"',
        '"<="', '">="']), 'доданок']))]));
  AddRule(Table, 'доданок',
    WirthSeq(['множник',
      WirthRepeat(WirthSeq([WirthChoice(['"+"', '"-"', '"or"', '"xor"']),
        'множник']))]));
  AddRule(Table, 'множник',
    WirthSeq(['чинник',
      WirthRepeat(WirthSeq([WirthChoice(['"*"', '"div"', '"mod"',
        '"and"', '"shl"', '"shr"']), 'чинник']))]));
  AddRule(Table, 'тип',
    WirthChoice(['╕м''я', WirthSeq(['"^"', 'тип']),
      WirthSeq(['"array"', '"["', 'меж╕', '"]"', '"of"', 'тип']),
      WirthSeq(['"record"', WirthRepeat('поля'), '"end"']),
      WirthSeq(['"("', '╕м''я', WirthRepeat(WirthSeq(['","', '╕м''я'])), '")"'])]));

  { Решта правил п╕дмножини - т╕ сам╕, що в документ╕. Трима╓мо ╖х
    тут, а не в текст╕, щоб в╕кно Листочка й документ не роз╕йшлися. }
  AddRule(Table, 'програма',
    WirthSeq(['"program"', '╕м''я', '";"', WirthOptional('вживання'),
      'оголошення', 'складений', '"."']));
  AddRule(Table, 'модуль',
    WirthSeq(['"unit"', '╕м''я', '";"', '"interface"',
      WirthOptional('вживання'), 'оголошення', '"implementation"',
      WirthOptional('вживання'), 'оголошення', '"end"', '"."']));
  AddRule(Table, 'вживання',
    WirthSeq(['"uses"', '╕м''я', WirthRepeat(WirthSeq(['","', '╕м''я'])),
      '";"']));
  AddRule(Table, 'оголошення',
    WirthRepeat(WirthChoice(['розд╕л-сталих', 'розд╕л-тип╕в',
      'розд╕л-зм╕нних', 'п╕дпрограма'])));
  AddRule(Table, 'п╕дпрограма',
    WirthChoice([WirthSeq(['"procedure"', '╕м''я', WirthOptional('параметри'),
        '";"', 'т╕ло']),
      WirthSeq(['"function"', '╕м''я', WirthOptional('параметри'), '":"',
        'тип', '";"', 'т╕ло'])]));
  AddRule(Table, 'параметри',
    WirthSeq(['"("', WirthRepeat(WirthSeq(['╕м''я', '":"', 'тип', '";"'])),
      '")"']));
  AddRule(Table, 'асемблер',
    WirthSeq(['"asm"', WirthRepeat('рядок'), '"end"']));
  AddRule(Table, 'розд╕л-сталих',
    WirthSeq(['"const"', WirthRepeat(WirthSeq(['╕м''я', '"="', 'вираз',
      '";"']))]));
  AddRule(Table, 'розд╕л-тип╕в',
    WirthSeq(['"type"', WirthRepeat(WirthSeq(['╕м''я', '"="', 'тип',
      '";"']))]));
  AddRule(Table, 'розд╕л-зм╕нних',
    WirthSeq(['"var"', WirthRepeat(WirthSeq(['╕м''я', '":"', 'тип',
      '";"']))]));
  AddRule(Table, 'т╕ло',
    WirthChoice([WirthSeq(['"forward"', '";"']),
      WirthSeq(['"begin"', WirthRepeat('оператор'), '"end"', '";"'])]));
  AddRule(Table, 'рядок',
    WirthChoice(['м╕сцева-м╕тка', WirthSeq(['╕нструкц╕я', Operands])]));
  AddRule(Table, 'поля',
    WirthSeq(['╕м''я', '":"', 'тип', '";"']));
  AddRule(Table, 'меж╕',
    WirthSeq(['вираз', '".."', 'вираз']));

  { Решта правил документа: без них в╕кно показувало 19 ╕з 36, ╕
    "однаков╕ д╕аграми" лишалися гаслом. }
  AddRule(Table, '╕м''я', '╤ДЕНТИФ╤КАТОР');
  AddRule(Table, 'складене-╕м''я',
    WirthSeq(['╕м''я', WirthRepeat(WirthSeq(['"."', '╕м''я']))]));
  AddRule(Table, 'сталий-вираз', 'вираз');
  AddRule(Table, 'назва-скаляра',
    WirthChoice(['"Byte"', '"Word"', '"LongWord"', '"LongInt"', '"Boolean"',
      '"Char"', '"Pointer"']));
  AddRule(Table, 'список-╕мен',
    WirthSeq(['╕м''я', WirthRepeat(WirthSeq(['","', '╕м''я']))]));
  AddRule(Table, 'складений',
    WirthSeq(['"begin"', WirthRepeat('оператор'), '"end"']));
  AddRule(Table, 'виклик',
    WirthSeq(['"("', WirthOptional('вираз'), '")"']));
  AddRule(Table, 'виб╕рки',
    WirthRepeat(WirthChoice(['"^"', WirthSeq(['"."', '╕м''я']),
      WirthSeq(['"["', 'вираз', '"]"'])])));
  AddRule(Table, 'м╕тка', WirthSeq(['сталий-вираз',
    WirthOptional(WirthSeq(['".."', 'сталий-вираз']))]));
  AddRule(Table, 'м╕тки',
    WirthSeq(['м╕тка', WirthRepeat(WirthSeq(['","', 'м╕тка']))]));
  AddRule(Table, 'м╕сцева-м╕тка', WirthSeq(['"@"', '╕м''я', '":"']));
  AddRule(Table, 'операнд',
    WirthChoice(['╕м''я', 'число', 'пам''ять']));
  AddRule(Table, 'пам''ять',
    WirthSeq(['"["', '╕м''я', WirthOptional(WirthSeq(['"+"', '╕м''я'])),
      '"]"']));
  AddRule(Table, 'група',
    WirthSeq([WirthOptional(WirthChoice(['"var"', '"const"', '"out"'])),
      'список-╕мен', '":"', 'тип']));
  AddRule(Table, 'елемент',
    WirthSeq(['сталий-вираз',
      WirthOptional(WirthSeq(['".."', 'сталий-вираз']))]));
  AddRule(Table, 'належить',
    WirthSeq(['доданок', '"in"', '"["', 'елемент',
      WirthRepeat(WirthSeq(['","', 'елемент'])), '"]"']));
  AddRule(Table, 'чинник',
    WirthChoice(['число', 'символ', 'рядок', '"true"', '"false"', '"nil"',
      WirthSeq(['"not"', 'чинник']), WirthSeq(['"@"', '╕м''я']),
      WirthSeq(['╕м''я', WirthOptional('виклик')]),
      WirthSeq(['"("', 'вираз', '")"'])]));
end;

function WirthFind(const Table: TWirthTable; const Name: string): string;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to Table.Count - 1 do
    if Table.Rules[I].Name = Name then
      Exit(Table.Rules[I].Diagram);
end;

function WirthRuleForKeyword(const Word: string): string;
begin
  if (Word = 'if') or (Word = 'while') or (Word = 'for') or
     (Word = 'repeat') or (Word = 'case') or (Word = 'begin') then
    Exit('оператор');
  if Word = 'asm' then
    Exit('асемблер');
  if Word = 'program' then
    Exit('програма');
  if Word = 'unit' then
    Exit('модуль');
  if Word = 'uses' then
    Exit('вживання');
  if (Word = 'procedure') or (Word = 'function') or (Word = 'forward') then
    Exit('п╕дпрограма');
  if (Word = 'const') or (Word = 'var') or (Word = 'type') then
    Exit('оголошення');
  if (Word = 'record') or (Word = 'array') or (Word = 'packed') then
    Exit('тип');
  if (Word = 'div') or (Word = 'mod') or (Word = 'shl') or (Word = 'shr') then
    Exit('множник');
  if (Word = 'or') or (Word = 'xor') then
    Exit('доданок');
  Result := '';
end;

end.
