{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Чистий розбір S-виразів.
  Модуль не знає про Shepherd, сокети, файлову систему чи інтерфейс.
  Його використовують як мережевий клієнт служб, так і читач системних даних.
}
unit vy_sexpr;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  SxMaxText = 262144;
  SxMaxNodes = 20000;
  SxMaxDepth = 24;

  SxList = 0;
  SxAtom = 1;
  SxStr = 2;

type
  TSxNode = record
    Kind: Byte;
    Text: string;
    First, Next: LongInt;
  end;

  TSxTree = record
    Count: LongInt;
    N: array of TSxNode;
  end;

function SxBalanced(const S: string): Boolean;
function SxParse(const S: string; var T: TSxTree): string;
function SxChild(const T: TSxTree; Node: LongInt): LongInt;
function SxNextOf(const T: TSxTree; Node: LongInt): LongInt;
function SxFindList(const T: TSxTree; Node: LongInt; const Key: string): LongInt;

implementation

function IsSpace(C: Char): Boolean;
begin
  IsSpace := C in [#9, #10, #13, ' '];
end;

function SxBalanced(const S: string): Boolean;
var
  I, Depth: LongInt;
  InStr, Seen: Boolean;
begin
  Depth := 0;
  InStr := False;
  Seen := False;
  I := 1;
  while I <= Length(S) do
  begin
    if InStr then
    begin
      if S[I] = '\\' then
        Inc(I)
      else if S[I] = '"' then
        InStr := False;
    end
    else
      case S[I] of
        '"': begin InStr := True; Seen := True; end;
        '(': begin Inc(Depth); Seen := True; end;
        ')': Dec(Depth);
      else
        if not IsSpace(S[I]) then
          Seen := True;
      end;
    Inc(I);
  end;
  SxBalanced := Seen and (Depth <= 0) and (not InStr);
end;

function SxParse(const S: string; var T: TSxTree): string;
var
  P, Depth, Cur: LongInt;
  Par, Last: array[0..SxMaxDepth] of LongInt;
  Buf: string;

  function NewNode(AKind: Byte; const AText: string): LongInt;
  begin
    if T.Count >= SxMaxNodes then
      Exit(-1);
    if T.Count >= Length(T.N) then
      SetLength(T.N, Length(T.N) * 2 + 16);
    T.N[T.Count].Kind := AKind;
    T.N[T.Count].Text := AText;
    T.N[T.Count].First := -1;
    T.N[T.Count].Next := -1;
    NewNode := T.Count;
    Inc(T.Count);
    if Last[Depth] < 0 then
      T.N[Par[Depth]].First := NewNode
    else
      T.N[Last[Depth]].Next := NewNode;
    Last[Depth] := NewNode;
  end;

begin
  SxParse := '';
  T.Count := 0;
  SetLength(T.N, 0);
  if Length(S) > SxMaxText then
    Exit('відповідь завелика');
  SetLength(T.N, 16);
  T.N[0].Kind := SxList;
  T.N[0].Text := '';
  T.N[0].First := -1;
  T.N[0].Next := -1;
  T.Count := 1;
  Depth := 0;
  Par[0] := 0;
  Last[0] := -1;
  P := 1;
  while P <= Length(S) do
  begin
    if IsSpace(S[P]) then
      Inc(P)
    else if S[P] = '(' then
    begin
      if Depth >= SxMaxDepth then
        Exit('вирази вкладені надто глибоко');
      Cur := NewNode(SxList, '');
      if Cur < 0 then
        Exit('у відповіді надто багато елементів');
      Inc(Depth);
      Par[Depth] := Cur;
      Last[Depth] := -1;
      Inc(P);
    end
    else if S[P] = ')' then
    begin
      if Depth = 0 then
        Exit('зайва закривна дужка');
      Dec(Depth);
      Inc(P);
    end
    else if S[P] = '"' then
    begin
      Buf := '';
      Inc(P);
      while (P <= Length(S)) and (S[P] <> '"') do
      begin
        if (S[P] = '\\') and (P < Length(S)) then
        begin
          Inc(P);
          case S[P] of
            'n': Buf := Buf + #10;
            't': Buf := Buf + #9;
          else
            Buf := Buf + S[P];
          end;
        end
        else
          Buf := Buf + S[P];
        Inc(P);
      end;
      if P > Length(S) then
        Exit('рядок не закрито');
      Inc(P);
      if NewNode(SxStr, Buf) < 0 then
        Exit('у відповіді надто багато елементів');
    end
    else
    begin
      Buf := '';
      while (P <= Length(S)) and (not IsSpace(S[P])) and
            (not (S[P] in ['(', ')', '"'])) do
      begin
        Buf := Buf + S[P];
        Inc(P);
      end;
      if NewNode(SxAtom, Buf) < 0 then
        Exit('у відповіді надто багато елементів');
    end;
  end;
  if Depth <> 0 then
    Exit('вираз обірвано: дужки не закрито');
  if T.N[0].First < 0 then
    Exit('порожня відповідь');
end;

function SxChild(const T: TSxTree; Node: LongInt): LongInt;
begin
  if (Node < 0) or (Node >= T.Count) then
    Exit(-1);
  SxChild := T.N[Node].First;
end;

function SxNextOf(const T: TSxTree; Node: LongInt): LongInt;
begin
  if (Node < 0) or (Node >= T.Count) then
    Exit(-1);
  SxNextOf := T.N[Node].Next;
end;

function SxFindList(const T: TSxTree; Node: LongInt; const Key: string): LongInt;
var
  C, K: LongInt;
begin
  C := SxChild(T, Node);
  while C >= 0 do
  begin
    if T.N[C].Kind = SxList then
    begin
      K := SxChild(T, C);
      if (K >= 0) and (T.N[K].Kind = SxAtom) and (T.N[K].Text = Key) then
        Exit(C);
    end;
    C := SxNextOf(T, C);
  end;
  SxFindList := -1;
end;

end.
