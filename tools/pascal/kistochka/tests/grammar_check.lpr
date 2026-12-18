{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Зв╕рка: чи посилання в GRAMMAR.md ведуть на справжн╕ процедури розбору.
  Чита╓ tools/pascal/kistochka/GRAMMAR.md, витягу╓ пари
  `ParseX` (`kistochka_parser.pas:NNNN`) ╕ зв╕ря╓ з рядками, де насправд╕
  оголошен╕ ц╕ процедури. Код виходу 1, якщо хоч одне посилання хибне. }
program grammar_check;

{$mode objfpc}{$H+}

uses
  SysUtils;

const
  MaxBuffer = 1024 * 1024;

type
  TText = record
    Data: array[0..MaxBuffer - 1] of Char;
    Len: LongInt;
  end;

  TRef = record
    Name: ShortString;
    Line: LongInt;
  end;

var
  Grammar, Parser: TText;
  Refs: array[0..255] of TRef;
  RefCount: LongInt;
  Defs: array[0..255] of TRef;
  DefCount: LongInt;
  Bad: LongInt;

{ Шлях в╕д кореня репозитор╕ю або в╕д tools/pascal - дивлячись, зв╕дки
  запустили. Makefile кличе чекер ╕з tools/pascal, тому шлях мусить бути
  однаковий в обох випадках. }
function ExistingPath(const Path: string): string;
begin
  if FileExists(Path) then
    ExistingPath := Path
  else if FileExists('tools/pascal/' + Path) then
    ExistingPath := 'tools/pascal/' + Path
  else
    ExistingPath := Path;
end;

procedure Load(const Path: string; var T: TText);
var
  F: File;
  Got: LongInt;
begin
  T.Len := 0;
  Assign(F, Path);
  {$I-}
  Reset(F, 1);
  {$I+}
  if IOResult <> 0 then
  begin
    WriteLn('FAIL: '#$CE#$C5' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1' ', Path);
    Halt(1);
  end;
  BlockRead(F, T.Data, MaxBuffer, Got);
  Close(F);
  if Got < 0 then Got := 0;
  T.Len := Got;
end;

function At(const T: TText; I: LongInt): Char;
begin
  if (I >= 0) and (I < T.Len) then
    Result := T.Data[I]
  else
    Result := #0;
end;

function StartsAt(const T: TText; I: LongInt; const S: string): Boolean;
var
  K: LongInt;
begin
  Result := True;
  for K := 1 to Length(S) do
    if At(T, I + K - 1) <> S[K] then
    begin
      Result := False;
      Exit;
    end;
end;

function IsIdentChar(C: Char): Boolean;
begin
  Result := ((C >= 'A') and (C <= 'Z')) or ((C >= 'a') and (C <= 'z')) or
            ((C >= '0') and (C <= '9')) or (C = '_');
end;

function LineAt(const T: TText; Pos: LongInt): LongInt;
var
  I: LongInt;
begin
  Result := 1;
  for I := 0 to Pos - 1 do
    if T.Data[I] = #10 then
      Inc(Result);
end;

{ Посилання "`ParseX` (`kistochka_parser.pas:NNNN`)" у документ╕. }
procedure CollectRefs(const T: TText);
var
  I, J: LongInt;
  Name: ShortString;
  Num: LongInt;
begin
  RefCount := 0;
  I := 0;
  while I < T.Len - 1 do
  begin
    { ╕м'я в лапках: "`ParseX`" }
    if (At(T, I) = '`') and StartsAt(T, I + 1, 'Parse') then
    begin
      J := I + 1;
      Name := '';
      while IsIdentChar(At(T, J)) and (Length(Name) < 120) do
      begin
        Name := Name + At(T, J);
        Inc(J);
      end;
      { дал╕ - "` (`kistochka_parser.pas:NNNN`)" }
      while (J < T.Len) and ((At(T, J) = '`') or (At(T, J) = ' ')) do
        Inc(J);
      if At(T, J) = '(' then
        Inc(J);
      if At(T, J) = '`' then
        Inc(J);
      Num := 0;
      if StartsAt(T, J, 'kistochka_parser.pas:') then
      begin
        Inc(J, Length('kistochka_parser.pas:'));
        while (At(T, J) >= '0') and (At(T, J) <= '9') do
        begin
          Num := Num * 10 + (Ord(At(T, J)) - Ord('0'));
          Inc(J);
        end;
      end;
      if (Num > 0) and (Length(Name) > 5) then
      begin
        if RefCount <= High(Refs) then
        begin
          Refs[RefCount].Name := Name;
          Refs[RefCount].Line := Num;
          Inc(RefCount);
        end;
      end;
      I := J;
    end
    else
      Inc(I);
  end;
end;

{ Оголошення procedure ParseX у парсер╕. }
procedure CollectDefs(const T: TText);
var
  I, J: LongInt;
  Name: ShortString;
begin
  DefCount := 0;
  I := 0;
  while I < T.Len do
  begin
    if ((I = 0) or (At(T, I - 1) = #10)) and StartsAt(T, I, 'procedure Parse') then
    begin
      J := I + Length('procedure ');
      Name := '';
      while IsIdentChar(At(T, J)) and (Length(Name) < 120) do
      begin
        Name := Name + At(T, J);
        Inc(J);
      end;
      if DefCount <= High(Defs) then
      begin
        Defs[DefCount].Name := Name;
        Defs[DefCount].Line := LineAt(T, I);
        Inc(DefCount);
      end;
      I := J;
    end
    else
      Inc(I);
  end;
end;

function DefLine(const Name: ShortString): LongInt;
var
  K: LongInt;
begin
  Result := -1;
  { останн╓ оголошення - т╕ло процедури; попередн╓ може бути forward }
  for K := 0 to DefCount - 1 do
    if Defs[K].Name = Name then
      Result := Defs[K].Line;
end;

function RefCountOf(const Name: ShortString): LongInt;
var
  K: LongInt;
begin
  Result := 0;
  for K := 0 to RefCount - 1 do
    if Refs[K].Name = Name then
      Inc(Result);
end;

var
  K, Real: LongInt;
begin
  Load(ExistingPath('kistochka/GRAMMAR.md'), Grammar);
  Load(ExistingPath('kistochka/kistochka_parser.pas'), Parser);
  CollectRefs(Grammar);
  CollectDefs(Parser);

  if RefCount = 0 then
  begin
    WriteLn('FAIL: '#$D5' GRAMMAR.md '#$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' '#$D6#$CF#$C4#$CE#$CF#$C7#$CF' '#$D0#$CF#$D3#$C9#$CC#$C1#$CE#$CE#$D1);
    Halt(1);
  end;
  if DefCount = 0 then
  begin
    WriteLn('FAIL: '#$D5' '#$D0#$C1#$D2#$D3#$C5#$D2#$A6' '#$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' '#$D6#$CF#$C4#$CE#$CF#$C7#$CF' procedure Parse*');
    Halt(1);
  end;

  Bad := 0;
  for K := 0 to RefCount - 1 do
  begin
    Real := DefLine(Refs[K].Name);
    if Real < 0 then
    begin
      WriteLn('FAIL: ', Refs[K].Name, ' '#$2D' '#$D5' '#$D0#$C1#$D2#$D3#$C5#$D2#$A6' '#$D4#$C1#$CB#$CF#$A7' '#$D0#$D2#$CF#$C3#$C5#$C4#$D5#$D2#$C9' '#$CE#$C5#$CD#$C1#$A4);
      Inc(Bad);
    end
    else if Real <> Refs[K].Line then
    begin
      WriteLn('FAIL: ', Refs[K].Name, ' '#$2D' '#$C4#$CF#$CB#$D5#$CD#$C5#$CE#$D4' '#$CB#$C1#$D6#$C5' :', Refs[K].Line,
        ', '#$C1' '#$D7' '#$CB#$CF#$C4#$A6' :', Real);
      Inc(Bad);
    end;
  end;

  for K := 0 to DefCount - 1 do
    if RefCountOf(Defs[K].Name) = 0 then
    begin
      WriteLn('FAIL: ', Defs[K].Name, ' (:', Defs[K].Line, ') '#$2D' '#$CE#$C5#$CD#$C1#$A4' '#$D7' GRAMMAR.md');
      Inc(Bad);
    end;

  WriteLn('GRAMMAR_CHECK: '#$D0#$CF#$D3#$C9#$CC#$C1#$CE#$D8' ', RefCount, ', '#$D0#$D2#$CF#$C3#$C5#$C4#$D5#$D2' ', DefCount,
    ', '#$D2#$CF#$DA#$C2#$A6#$D6#$CE#$CF#$D3#$D4#$C5#$CA' ', Bad);
  if Bad > 0 then
    Halt(1);
end.
