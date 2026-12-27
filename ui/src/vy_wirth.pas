{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Синтаксичні діаграми Вірта для "Листочка".

  Редактор має показувати граматику тієї конструкції, на якій стоїть
  курсор, не відкриваючи документацію. Цей модуль - джерело цих
  діаграм: він будує їх із частин, а не з готових рядків, тож діаграма
  й правило не можуть розійтися.

  Позначення те саме, що в docs/PASCAL-SUBSET-DIAGRAMS.md:
    ── A ──        обов'язкове
    ──[ A ]──      необов'язкове
    ──⟨ A ⟩──      повторюється нуль або більше разів
    ──┬─ A ─┬──    розвилка
      └─ B ─┘

  Модуль чистий: без SysUtils, без класів, без керованих рядків у
  структурі - щоб його зібрала й Кісточка.
}
unit vy_wirth;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  WirthMaxRules = 40;

type
  { Правило граматики: ім'я ліворуч від "=", діаграма праворуч. }
  TWirthRule = record
    Name: string;
    Diagram: string;
  end;

  TWirthTable = record
    Rules: array[0..WirthMaxRules - 1] of TWirthRule;
    Count: LongInt;
  end;

{ Частини діаграми. Повертають готовий рядок у позначенні вище. }
function WirthSeq(const Parts: array of string): string;
function WirthChoice(const Parts: array of string): string;
function WirthOptional(const Part: string): string;
function WirthRepeat(const Part: string): string;

{ Повне правило: "ім'я = діаграма". }
function WirthRuleText(const Name, Diagram: string): string;

{ Таблиця правил підмножини Кісточки. }
procedure WirthInit(var Table: TWirthTable);
function WirthFind(const Table: TWirthTable; const Name: string): string;

{ Ім'я правила, до якого належить слово мови. Порожній рядок - не знали. }
function WirthRuleForKeyword(const Word: string): string;

implementation

function WirthSeq(const Parts: array of string): string;
var
  I: LongInt;
begin
  WirthSeq := '';
  for I := Low(Parts) to High(Parts) do
  begin
    if Parts[I] = '' then
      Continue;
    if WirthSeq <> '' then
      WirthSeq := WirthSeq + ' ── ';
    WirthSeq := WirthSeq + Parts[I];
  end;
end;

function WirthChoice(const Parts: array of string): string;
var
  I: LongInt;
begin
  WirthChoice := '';
  for I := Low(Parts) to High(Parts) do
  begin
    if Parts[I] = '' then
      Continue;
    if WirthChoice = '' then
      WirthChoice := '┬─ ' + Parts[I] + ' ─┬'
    else
      WirthChoice := WirthChoice + ' └─ ' + Parts[I] + ' ─┘';
    if I < High(Parts) then
      WirthChoice := WirthChoice + LineEnding + '  ';
  end;
end;

function WirthOptional(const Part: string): string;
begin
  WirthOptional := '[ ' + Part + ' ]';
end;

function WirthRepeat(const Part: string): string;
begin
  WirthRepeat := '{ ' + Part + ' }';
end;

function WirthRuleText(const Name, Diagram: string): string;
begin
  WirthRuleText := Name + ' = ── ' + Diagram + ' ──';
end;

procedure AddRule(var Table: TWirthTable; const Name, Diagram: string);
begin
  if Table.Count >= WirthMaxRules then
    Exit;
  Table.Rules[Table.Count].Name := Name;
  Table.Rules[Table.Count].Diagram := Diagram;
  Inc(Table.Count);
end;

procedure WirthInit(var Table: TWirthTable);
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
      WirthSeq(['"for"', 'ім''я', '":="', 'вираз', '"to"', 'вираз',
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
    WirthChoice(['ім''я', WirthSeq(['"^"', 'тип']),
      WirthSeq(['"array"', '"["', 'межі', '"]"', '"of"', 'тип']),
      WirthSeq(['"record"', WirthRepeat('поля'), '"end"']),
      WirthSeq(['"("', 'ім''я', WirthRepeat(WirthSeq(['","', 'ім''я'])), '")"'])]));

  { Решта правил підмножини - ті самі, що в документі. Тримаємо їх
    тут, а не в тексті, щоб вікно Листочка й документ не розійшлися. }
  AddRule(Table, 'програма',
    WirthSeq(['"program"', 'ім''я', '";"', WirthOptional('вживання'),
      'оголошення', 'складений', '"."']));
  AddRule(Table, 'модуль',
    WirthSeq(['"unit"', 'ім''я', '";"', '"interface"',
      WirthOptional('вживання'), 'оголошення', '"implementation"',
      WirthOptional('вживання'), 'оголошення', '"end"', '"."']));
  AddRule(Table, 'вживання',
    WirthSeq(['"uses"', 'ім''я', WirthRepeat(WirthSeq(['","', 'ім''я'])),
      '";"']));
  AddRule(Table, 'оголошення',
    WirthRepeat(WirthChoice(['розділ-сталих', 'розділ-типів',
      'розділ-змінних', 'підпрограма'])));
  AddRule(Table, 'підпрограма',
    WirthChoice([WirthSeq(['"procedure"', 'ім''я', WirthOptional('параметри'),
        '";"', 'тіло']),
      WirthSeq(['"function"', 'ім''я', WirthOptional('параметри'), '":"',
        'тип', '";"', 'тіло'])]));
  AddRule(Table, 'параметри',
    WirthSeq(['"("', WirthRepeat(WirthSeq(['ім''я', '":"', 'тип', '";"'])),
      '")"']));
  AddRule(Table, 'асемблер',
    WirthSeq(['"asm"', WirthRepeat('рядок'), '"end"']));
  AddRule(Table, 'розділ-сталих',
    WirthSeq(['"const"', WirthRepeat(WirthSeq(['ім''я', '"="', 'вираз',
      '";"']))]));
  AddRule(Table, 'розділ-типів',
    WirthSeq(['"type"', WirthRepeat(WirthSeq(['ім''я', '"="', 'тип',
      '";"']))]));
  AddRule(Table, 'розділ-змінних',
    WirthSeq(['"var"', WirthRepeat(WirthSeq(['ім''я', '":"', 'тип',
      '";"']))]));
  AddRule(Table, 'тіло',
    WirthChoice([WirthSeq(['"forward"', '";"']),
      WirthSeq(['"begin"', WirthRepeat('оператор'), '"end"', '";"'])]));
  AddRule(Table, 'рядок',
    WirthChoice(['місцева-мітка', WirthSeq(['інструкція', Operands])]));
  AddRule(Table, 'поля',
    WirthSeq(['ім''я', '":"', 'тип', '";"']));
  AddRule(Table, 'межі',
    WirthSeq(['вираз', '".."', 'вираз']));

  { Решта правил документа: без них вікно показувало 19 із 36, і
    "однакові діаграми" лишалися гаслом. }
  AddRule(Table, 'ім''я', 'ІДЕНТИФІКАТОР');
  AddRule(Table, 'складене-ім''я',
    WirthSeq(['ім''я', WirthRepeat(WirthSeq(['"."', 'ім''я']))]));
  AddRule(Table, 'сталий-вираз', 'вираз');
  AddRule(Table, 'назва-скаляра',
    WirthChoice(['"Byte"', '"Word"', '"LongWord"', '"LongInt"', '"Boolean"',
      '"Char"', '"Pointer"']));
  AddRule(Table, 'список-імен',
    WirthSeq(['ім''я', WirthRepeat(WirthSeq(['","', 'ім''я']))]));
  AddRule(Table, 'складений',
    WirthSeq(['"begin"', WirthRepeat('оператор'), '"end"']));
  AddRule(Table, 'виклик',
    WirthSeq(['"("', WirthOptional('вираз'), '")"']));
  AddRule(Table, 'вибірки',
    WirthRepeat(WirthChoice(['"^"', WirthSeq(['"."', 'ім''я']),
      WirthSeq(['"["', 'вираз', '"]"'])])));
  AddRule(Table, 'мітка', WirthSeq(['сталий-вираз',
    WirthOptional(WirthSeq(['".."', 'сталий-вираз']))]));
  AddRule(Table, 'мітки',
    WirthSeq(['мітка', WirthRepeat(WirthSeq(['","', 'мітка']))]));
  AddRule(Table, 'місцева-мітка', WirthSeq(['"@"', 'ім''я', '":"']));
  AddRule(Table, 'операнд',
    WirthChoice(['ім''я', 'число', 'пам''ять']));
  AddRule(Table, 'пам''ять',
    WirthSeq(['"["', 'ім''я', WirthOptional(WirthSeq(['"+"', 'ім''я'])),
      '"]"']));
  AddRule(Table, 'група',
    WirthSeq([WirthOptional(WirthChoice(['"var"', '"const"', '"out"'])),
      'список-імен', '":"', 'тип']));
  AddRule(Table, 'елемент',
    WirthSeq(['сталий-вираз',
      WirthOptional(WirthSeq(['".."', 'сталий-вираз']))]));
  AddRule(Table, 'належить',
    WirthSeq(['доданок', '"in"', '"["', 'елемент',
      WirthRepeat(WirthSeq(['","', 'елемент'])), '"]"']));
  AddRule(Table, 'чинник',
    WirthChoice(['число', 'символ', 'рядок', '"true"', '"false"', '"nil"',
      WirthSeq(['"not"', 'чинник']), WirthSeq(['"@"', 'ім''я']),
      WirthSeq(['ім''я', WirthOptional('виклик')]),
      WirthSeq(['"("', 'вираз', '")"'])]));
end;

function WirthFind(const Table: TWirthTable; const Name: string): string;
var
  I: LongInt;
begin
  WirthFind := '';
  for I := 0 to Table.Count - 1 do
    if Table.Rules[I].Name = Name then
    begin
      WirthFind := Table.Rules[I].Diagram;
      Exit;
    end;
end;

function WirthRuleForKeyword(const Word: string): string;
begin
  if (Word = 'if') or (Word = 'while') or (Word = 'for') or
     (Word = 'repeat') or (Word = 'case') or (Word = 'begin') then
  begin
    WirthRuleForKeyword := 'оператор';
    Exit;
  end;
  if Word = 'asm' then
  begin
    WirthRuleForKeyword := 'асемблер';
    Exit;
  end;
  if Word = 'program' then
  begin
    WirthRuleForKeyword := 'програма';
    Exit;
  end;
  if Word = 'unit' then
  begin
    WirthRuleForKeyword := 'модуль';
    Exit;
  end;
  if Word = 'uses' then
  begin
    WirthRuleForKeyword := 'вживання';
    Exit;
  end;
  if (Word = 'procedure') or (Word = 'function') or (Word = 'forward') then
  begin
    WirthRuleForKeyword := 'підпрограма';
    Exit;
  end;
  if (Word = 'const') or (Word = 'var') or (Word = 'type') then
  begin
    WirthRuleForKeyword := 'оголошення';
    Exit;
  end;
  if (Word = 'record') or (Word = 'array') or (Word = 'packed') then
  begin
    WirthRuleForKeyword := 'тип';
    Exit;
  end;
  if (Word = 'div') or (Word = 'mod') or (Word = 'shl') or (Word = 'shr') then
  begin
    WirthRuleForKeyword := 'множник';
    Exit;
  end;
  if (Word = 'or') or (Word = 'xor') then
  begin
    WirthRuleForKeyword := 'доданок';
    Exit;
  end;
  WirthRuleForKeyword := '';
end;

end.
