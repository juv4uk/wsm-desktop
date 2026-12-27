{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Малий незалежний лексер Pascal для підсвічування в редакторі Вишні:
  ключові слова (латиниця й ALGO-лексеми), зведення UTF-8 слова до
  нижнього регістру й стан блочних коментарів між рядками.
  Виділено з vy_editor.pas за правилом 4 #3390 (один модуль - одна
  відповідальність): малювання рядка й вікно лишились у vy_editor.pas.
  Тіла перенесено дослівно, поведінка та сама.
}
unit vy_editor_lex;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_text;

function LowerAscii(const S: string): string;
function IsWordByte(C: Char): Boolean;
{ Зводить UTF-8 слово до нижнього регістру за кодовими точками. }
function LowerPascalToken(const S: string): string;
function EditorTokenIsKeyword(const Token: string): Boolean;
{ Стан блочного коментаря (1 = фігурні дужки, 2 = круглі з зірочкою) після рядка S. }
procedure ScanBlockState(const S: string; var State: LongInt);

implementation

function LowerAscii(const S: string): string;
var
  I: LongInt;
begin
  LowerAscii := S;
  for I := 1 to Length(LowerAscii) do
    if LowerAscii[I] in ['A'..'Z'] then
      LowerAscii[I] := Chr(Ord(LowerAscii[I]) + 32);
end;

function IsWordByte(C: Char): Boolean;
begin
  IsWordByte := (C in ['a'..'z', 'A'..'Z', '0'..'9', '_']) or (Ord(C) >= $80);
end;

{ Зводить UTF-8 слово до нижнього регістру за кодовими точками. }
function LowerPascalToken(const S: string): string;
var
  Start, Pos, Cp: LongInt;
begin
  LowerPascalToken := S;
  Pos := 1;
  while Pos <= Length(LowerPascalToken) do
  begin
    Start := Pos;
    Cp := NextCodePoint(LowerPascalToken, Pos);
    if (Cp >= Ord('A')) and (Cp <= Ord('Z')) then
      LowerPascalToken[Start] := AnsiChar(Cp + 32)
    else if (Cp >= $0410) and (Cp <= $041F) then
      LowerPascalToken[Start + 1] := AnsiChar(Ord(LowerPascalToken[Start + 1]) + $20)
    else if (Cp >= $0420) and (Cp <= $042F) then
    begin
      LowerPascalToken[Start] := AnsiChar(Ord(LowerPascalToken[Start]) + 1);
      LowerPascalToken[Start + 1] := AnsiChar(Ord(LowerPascalToken[Start + 1]) - $20);
    end
    else if (Cp >= $0400) and (Cp <= $040F) then
    begin
      LowerPascalToken[Start] := AnsiChar(Ord(LowerPascalToken[Start]) + 1);
      LowerPascalToken[Start + 1] := AnsiChar(Ord(LowerPascalToken[Start + 1]) + $10);
    end
    else if Cp = $0490 then
      LowerPascalToken[Start + 1] := AnsiChar(Ord(LowerPascalToken[Start + 1]) + 1);
  end;
end;
function EditorTokenIsKeyword(const Token: string): Boolean;
var
  W: string;
begin
  W := LowerPascalToken(Token);
  EditorTokenIsKeyword :=
    (W = 'absolute') or (W = 'abstract') or (W = 'and') or (W = 'array') or
    (W = 'as') or (W = 'asm') or (W = 'begin') or (W = 'case') or
    (W = 'class') or (W = 'const') or (W = 'constructor') or (W = 'destructor') or
    (W = 'dispinterface') or (W = 'div') or (W = 'do') or (W = 'downto') or
    (W = 'else') or (W = 'end') or (W = 'except') or (W = 'exports') or
    (W = 'external') or (W = 'file') or (W = 'finalization') or (W = 'finally') or
    (W = 'for') or (W = 'function') or (W = 'goto') or (W = 'if') or
    (W = 'implementation') or (W = 'in') or (W = 'inherited') or (W = 'initialization') or
    (W = 'inline') or (W = 'interface') or (W = 'is') or (W = 'label') or
    (W = 'library') or (W = 'mod') or (W = 'nil') or (W = 'not') or
    (W = 'object') or (W = 'of') or (W = 'on') or (W = 'operator') or
    (W = 'or') or (W = 'out') or (W = 'packed') or (W = 'procedure') or
    (W = 'program') or (W = 'property') or (W = 'raise') or (W = 'record') or
    (W = 'repeat') or (W = 'resourcestring') or (W = 'set') or (W = 'shl') or
    (W = 'shr') or (W = 'then') or (W = 'threadvar') or (W = 'to') or
    (W = 'try') or (W = 'type') or (W = 'unit') or (W = 'until') or
    (W = 'uses') or (W = 'var') or (W = 'while') or (W = 'with') or
    (W = 'xor') or
    { ALGO v2.0: українські лексеми з того самого словника, що й проєктор. }
    (W = 'та') or (W = 'масив') or (W = 'початок') or (W = 'випадок') or
    (W = 'константи') or (W = 'виконати') or (W = 'інакше') or (W = 'кінець') or
    (W = 'для') or (W = 'функція') or (W = 'якщо') or (W = 'не') or
    (W = 'із') or (W = 'або') or (W = 'процедура') or (W = 'програма') or
    (W = 'запис') or (W = 'повторювати') or (W = 'то') or (W = 'до') or
    (W = 'типи') or (W = 'покине') or (W = 'змінні') or (W = 'поки') or
    (W = 'мітки') or (W = 'рядки') or
    { Частини двослівних ALGO-лексем виділяються окремо. }
    (W = 'вниз') or (W = 'йти');
end;

procedure ScanBlockState(const S: string; var State: LongInt);
var
  P: LongInt;
begin
  P := 1;
  while P <= Length(S) do
  begin
    if State = 1 then
    begin
      if S[P] = '}' then
        State := 0;
      Inc(P);
    end
    else if State = 2 then
    begin
      if (P < Length(S)) and (S[P] = '*') and (S[P + 1] = ')') then
      begin
        State := 0;
        Inc(P, 2);
      end
      else
        Inc(P);
    end
    else if (S[P] = '/') and (P < Length(S)) and (S[P + 1] = '/') then
      Break
    else if S[P] = '{' then
    begin
      State := 1;
      Inc(P);
    end
    else if (S[P] = '(') and (P < Length(S)) and (S[P + 1] = '*') then
    begin
      State := 2;
      Inc(P, 2);
    end
    else if S[P] = '''' then
    begin
      Inc(P);
      while P <= Length(S) do
        if S[P] = '''' then
        begin
          Inc(P);
          if (P <= Length(S)) and (S[P] = '''') then
            Inc(P)
          else
            Break;
        end
        else
          Inc(P);
    end
    else
      NextCodePoint(S, P);
  end;
end;

end.
