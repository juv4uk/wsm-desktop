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

{$mode objfpc}{$H+}

interface

const
  WirthMaxRules = 40;
  WirthMaxParts = 8;
  WirthLineLen = 160;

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
      Result := Result + ' '#$80#$80' ';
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
      Result := #$88#$80' ' + Parts[I] + ' '#$80#$88''
    else
      Result := Result + ' '#$84#$80' ' + Parts[I] + ' '#$80#$85'';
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
  Result := Name + ' = '#$80#$80' ' + Diagram + ' '#$80#$80'';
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
  Operands := WirthOptional(WirthRepeat(WirthSeq([#$CF#$D0#$C5#$D2#$C1#$CE#$C4'', '","'])));
  AddRule(Table, #$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2'',
    WirthChoice([#$D3#$CB#$CC#$C1#$C4#$C5#$CE#$C9#$CA'',
      WirthSeq(['"if"', #$D7#$C9#$D2#$C1#$DA'', '"then"', #$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2'',
        WirthOptional(WirthSeq(['"else"', #$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2'']))]),
      WirthSeq(['"while"', #$D7#$C9#$D2#$C1#$DA'', '"do"', #$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2'']),
      WirthSeq(['"for"', #$A6#$CD''''#$D1'', '":="', #$D7#$C9#$D2#$C1#$DA'', '"to"', #$D7#$C9#$D2#$C1#$DA'',
        '"do"', #$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2'']),
      WirthSeq(['"repeat"', WirthRepeat(#$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2''), '"until"', #$D7#$C9#$D2#$C1#$DA''])]));
  AddRule(Table, #$D7#$C9#$D2#$C1#$DA'',
    WirthSeq([#$C4#$CF#$C4#$C1#$CE#$CF#$CB'',
      WirthRepeat(WirthSeq([WirthChoice(['"="', '"<>"', '"<"', '">"',
        '"<="', '">="']), #$C4#$CF#$C4#$C1#$CE#$CF#$CB'']))]));
  AddRule(Table, #$C4#$CF#$C4#$C1#$CE#$CF#$CB'',
    WirthSeq([#$CD#$CE#$CF#$D6#$CE#$C9#$CB'',
      WirthRepeat(WirthSeq([WirthChoice(['"+"', '"-"', '"or"', '"xor"']),
        #$CD#$CE#$CF#$D6#$CE#$C9#$CB'']))]));
  AddRule(Table, #$CD#$CE#$CF#$D6#$CE#$C9#$CB'',
    WirthSeq([#$DE#$C9#$CE#$CE#$C9#$CB'',
      WirthRepeat(WirthSeq([WirthChoice(['"*"', '"div"', '"mod"',
        '"and"', '"shl"', '"shr"']), #$DE#$C9#$CE#$CE#$C9#$CB'']))]));
  AddRule(Table, #$D4#$C9#$D0'',
    WirthChoice([#$A6#$CD''''#$D1'', WirthSeq(['"^"', #$D4#$C9#$D0'']),
      WirthSeq(['"array"', '"["', #$CD#$C5#$D6#$A6'', '"]"', '"of"', #$D4#$C9#$D0'']),
      WirthSeq(['"record"', WirthRepeat(#$D0#$CF#$CC#$D1''), '"end"']),
      WirthSeq(['"("', #$A6#$CD''''#$D1'', WirthRepeat(WirthSeq(['","', #$A6#$CD''''#$D1''])), '")"'])]));

  { Решта правил п╕дмножини - т╕ сам╕, що в документ╕. Трима╓мо ╖х
    тут, а не в текст╕, щоб в╕кно Листочка й документ не роз╕йшлися. }
  AddRule(Table, #$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1'',
    WirthSeq(['"program"', #$A6#$CD''''#$D1'', '";"', WirthOptional(#$D7#$D6#$C9#$D7#$C1#$CE#$CE#$D1''),
      #$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CE#$D1'', #$D3#$CB#$CC#$C1#$C4#$C5#$CE#$C9#$CA'', '"."']));
  AddRule(Table, #$CD#$CF#$C4#$D5#$CC#$D8'',
    WirthSeq(['"unit"', #$A6#$CD''''#$D1'', '";"', '"interface"',
      WirthOptional(#$D7#$D6#$C9#$D7#$C1#$CE#$CE#$D1''), #$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CE#$D1'', '"implementation"',
      WirthOptional(#$D7#$D6#$C9#$D7#$C1#$CE#$CE#$D1''), #$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CE#$D1'', '"end"', '"."']));
  AddRule(Table, #$D7#$D6#$C9#$D7#$C1#$CE#$CE#$D1'',
    WirthSeq(['"uses"', #$A6#$CD''''#$D1'', WirthRepeat(WirthSeq(['","', #$A6#$CD''''#$D1''])),
      '";"']));
  AddRule(Table, #$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CE#$D1'',
    WirthRepeat(WirthChoice([#$D2#$CF#$DA#$C4#$A6#$CC'-'#$D3#$D4#$C1#$CC#$C9#$C8'', #$D2#$CF#$DA#$C4#$A6#$CC'-'#$D4#$C9#$D0#$A6#$D7'',
      #$D2#$CF#$DA#$C4#$A6#$CC'-'#$DA#$CD#$A6#$CE#$CE#$C9#$C8'', #$D0#$A6#$C4#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1''])));
  AddRule(Table, #$D0#$A6#$C4#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1'',
    WirthChoice([WirthSeq(['"procedure"', #$A6#$CD''''#$D1'', WirthOptional(#$D0#$C1#$D2#$C1#$CD#$C5#$D4#$D2#$C9''),
        '";"', #$D4#$A6#$CC#$CF'']),
      WirthSeq(['"function"', #$A6#$CD''''#$D1'', WirthOptional(#$D0#$C1#$D2#$C1#$CD#$C5#$D4#$D2#$C9''), '":"',
        #$D4#$C9#$D0'', '";"', #$D4#$A6#$CC#$CF''])]));
  AddRule(Table, #$D0#$C1#$D2#$C1#$CD#$C5#$D4#$D2#$C9'',
    WirthSeq(['"("', WirthRepeat(WirthSeq([#$A6#$CD''''#$D1'', '":"', #$D4#$C9#$D0'', '";"'])),
      '")"']));
  AddRule(Table, #$C1#$D3#$C5#$CD#$C2#$CC#$C5#$D2'',
    WirthSeq(['"asm"', WirthRepeat(#$D2#$D1#$C4#$CF#$CB''), '"end"']));
  AddRule(Table, #$D2#$CF#$DA#$C4#$A6#$CC'-'#$D3#$D4#$C1#$CC#$C9#$C8'',
    WirthSeq(['"const"', WirthRepeat(WirthSeq([#$A6#$CD''''#$D1'', '"="', #$D7#$C9#$D2#$C1#$DA'',
      '";"']))]));
  AddRule(Table, #$D2#$CF#$DA#$C4#$A6#$CC'-'#$D4#$C9#$D0#$A6#$D7'',
    WirthSeq(['"type"', WirthRepeat(WirthSeq([#$A6#$CD''''#$D1'', '"="', #$D4#$C9#$D0'',
      '";"']))]));
  AddRule(Table, #$D2#$CF#$DA#$C4#$A6#$CC'-'#$DA#$CD#$A6#$CE#$CE#$C9#$C8'',
    WirthSeq(['"var"', WirthRepeat(WirthSeq([#$A6#$CD''''#$D1'', '":"', #$D4#$C9#$D0'',
      '";"']))]));
  AddRule(Table, #$D4#$A6#$CC#$CF'',
    WirthChoice([WirthSeq(['"forward"', '";"']),
      WirthSeq(['"begin"', WirthRepeat(#$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2''), '"end"', '";"'])]));
  AddRule(Table, #$D2#$D1#$C4#$CF#$CB'',
    WirthChoice([#$CD#$A6#$D3#$C3#$C5#$D7#$C1'-'#$CD#$A6#$D4#$CB#$C1'', WirthSeq([#$A6#$CE#$D3#$D4#$D2#$D5#$CB#$C3#$A6#$D1'', Operands])]));
  AddRule(Table, #$D0#$CF#$CC#$D1'',
    WirthSeq([#$A6#$CD''''#$D1'', '":"', #$D4#$C9#$D0'', '";"']));
  AddRule(Table, #$CD#$C5#$D6#$A6'',
    WirthSeq([#$D7#$C9#$D2#$C1#$DA'', '".."', #$D7#$C9#$D2#$C1#$DA'']));

  { Решта правил документа: без них в╕кно показувало 19 ╕з 36, ╕
    "однаков╕ д╕аграми" лишалися гаслом. }
  AddRule(Table, #$A6#$CD''''#$D1'', #$B6#$E4#$E5#$EE#$F4#$E9#$E6#$B6#$EB#$E1#$F4#$EF#$F2'');
  AddRule(Table, #$D3#$CB#$CC#$C1#$C4#$C5#$CE#$C5'-'#$A6#$CD''''#$D1'',
    WirthSeq([#$A6#$CD''''#$D1'', WirthRepeat(WirthSeq(['"."', #$A6#$CD''''#$D1'']))]));
  AddRule(Table, #$D3#$D4#$C1#$CC#$C9#$CA'-'#$D7#$C9#$D2#$C1#$DA'', #$D7#$C9#$D2#$C1#$DA'');
  AddRule(Table, #$CE#$C1#$DA#$D7#$C1'-'#$D3#$CB#$C1#$CC#$D1#$D2#$C1'',
    WirthChoice(['"Byte"', '"Word"', '"LongWord"', '"LongInt"', '"Boolean"',
      '"Char"', '"Pointer"']));
  AddRule(Table, #$D3#$D0#$C9#$D3#$CF#$CB'-'#$A6#$CD#$C5#$CE'',
    WirthSeq([#$A6#$CD''''#$D1'', WirthRepeat(WirthSeq(['","', #$A6#$CD''''#$D1'']))]));
  AddRule(Table, #$D3#$CB#$CC#$C1#$C4#$C5#$CE#$C9#$CA'',
    WirthSeq(['"begin"', WirthRepeat(#$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2''), '"end"']));
  AddRule(Table, #$D7#$C9#$CB#$CC#$C9#$CB'',
    WirthSeq(['"("', WirthOptional(#$D7#$C9#$D2#$C1#$DA''), '")"']));
  AddRule(Table, #$D7#$C9#$C2#$A6#$D2#$CB#$C9'',
    WirthRepeat(WirthChoice(['"^"', WirthSeq(['"."', #$A6#$CD''''#$D1'']),
      WirthSeq(['"["', #$D7#$C9#$D2#$C1#$DA'', '"]"'])])));
  AddRule(Table, #$CD#$A6#$D4#$CB#$C1'', WirthSeq([#$D3#$D4#$C1#$CC#$C9#$CA'-'#$D7#$C9#$D2#$C1#$DA'',
    WirthOptional(WirthSeq(['".."', #$D3#$D4#$C1#$CC#$C9#$CA'-'#$D7#$C9#$D2#$C1#$DA'']))]));
  AddRule(Table, #$CD#$A6#$D4#$CB#$C9'',
    WirthSeq([#$CD#$A6#$D4#$CB#$C1'', WirthRepeat(WirthSeq(['","', #$CD#$A6#$D4#$CB#$C1'']))]));
  AddRule(Table, #$CD#$A6#$D3#$C3#$C5#$D7#$C1'-'#$CD#$A6#$D4#$CB#$C1'', WirthSeq(['"@"', #$A6#$CD''''#$D1'', '":"']));
  AddRule(Table, #$CF#$D0#$C5#$D2#$C1#$CE#$C4'',
    WirthChoice([#$A6#$CD''''#$D1'', #$DE#$C9#$D3#$CC#$CF'', #$D0#$C1#$CD''''#$D1#$D4#$D8'']));
  AddRule(Table, #$D0#$C1#$CD''''#$D1#$D4#$D8'',
    WirthSeq(['"["', #$A6#$CD''''#$D1'', WirthOptional(WirthSeq(['"+"', #$A6#$CD''''#$D1''])),
      '"]"']));
  AddRule(Table, #$C7#$D2#$D5#$D0#$C1'',
    WirthSeq([WirthOptional(WirthChoice(['"var"', '"const"', '"out"'])),
      #$D3#$D0#$C9#$D3#$CF#$CB'-'#$A6#$CD#$C5#$CE'', '":"', #$D4#$C9#$D0'']));
  AddRule(Table, #$C5#$CC#$C5#$CD#$C5#$CE#$D4'',
    WirthSeq([#$D3#$D4#$C1#$CC#$C9#$CA'-'#$D7#$C9#$D2#$C1#$DA'',
      WirthOptional(WirthSeq(['".."', #$D3#$D4#$C1#$CC#$C9#$CA'-'#$D7#$C9#$D2#$C1#$DA'']))]));
  AddRule(Table, #$CE#$C1#$CC#$C5#$D6#$C9#$D4#$D8'',
    WirthSeq([#$C4#$CF#$C4#$C1#$CE#$CF#$CB'', '"in"', '"["', #$C5#$CC#$C5#$CD#$C5#$CE#$D4'',
      WirthRepeat(WirthSeq(['","', #$C5#$CC#$C5#$CD#$C5#$CE#$D4''])), '"]"']));
  AddRule(Table, #$DE#$C9#$CE#$CE#$C9#$CB'',
    WirthChoice([#$DE#$C9#$D3#$CC#$CF'', #$D3#$C9#$CD#$D7#$CF#$CC'', #$D2#$D1#$C4#$CF#$CB'', '"true"', '"false"', '"nil"',
      WirthSeq(['"not"', #$DE#$C9#$CE#$CE#$C9#$CB'']), WirthSeq(['"@"', #$A6#$CD''''#$D1'']),
      WirthSeq([#$A6#$CD''''#$D1'', WirthOptional(#$D7#$C9#$CB#$CC#$C9#$CB'')]),
      WirthSeq(['"("', #$D7#$C9#$D2#$C1#$DA'', '")"'])]));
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
    Exit(#$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2'');
  if Word = 'asm' then
    Exit(#$C1#$D3#$C5#$CD#$C2#$CC#$C5#$D2'');
  if Word = 'program' then
    Exit(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1'');
  if Word = 'unit' then
    Exit(#$CD#$CF#$C4#$D5#$CC#$D8'');
  if Word = 'uses' then
    Exit(#$D7#$D6#$C9#$D7#$C1#$CE#$CE#$D1'');
  if (Word = 'procedure') or (Word = 'function') or (Word = 'forward') then
    Exit(#$D0#$A6#$C4#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1'');
  if (Word = 'const') or (Word = 'var') or (Word = 'type') then
    Exit(#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CE#$D1'');
  if (Word = 'record') or (Word = 'array') or (Word = 'packed') then
    Exit(#$D4#$C9#$D0'');
  if (Word = 'div') or (Word = 'mod') or (Word = 'shl') or (Word = 'shr') then
    Exit(#$CD#$CE#$CF#$D6#$CE#$C9#$CB'');
  if (Word = 'or') or (Word = 'xor') then
    Exit(#$C4#$CF#$C4#$C1#$CE#$CF#$CB'');
  Result := '';
end;

end.
