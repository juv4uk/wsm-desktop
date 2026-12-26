{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Хвіст тексту: останні TailMax рядків і місце, з якого людина їх дивиться. }
unit vy_tail;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

interface

const
  TailMax = 500;

type
  TTail = record
    Lines: array[0..TailMax - 1] of string;
    Head, Count: LongInt;   { Head: де лежить найстаріший }
    Total: LongInt;         { скільки рядків було всього }
    Back: LongInt;          { на скільки рядків відгорнуто від кінця }
  end;

procedure TailClear(var T: TTail);
procedure TailAdd(var T: TTail; const Line: string);
{ Index 0: найстаріший зі збережених. }
function TailLine(const T: TTail; Index: LongInt): string;
{ Номер першого видимого рядка для вікна на Rows рядків. }
function TailFirst(const T: TTail; Rows: LongInt): LongInt;
{ Delta > 0: назад, до старіших. }
procedure TailScroll(var T: TTail; Delta, Rows: LongInt);

implementation

procedure TailClear(var T: TTail);
var
  I: LongInt;
begin
  for I := 0 to TailMax - 1 do
    T.Lines[I] := '';
  T.Head := 0;
  T.Count := 0;
  T.Total := 0;
  T.Back := 0;
end;

procedure TailAdd(var T: TTail; const Line: string);
begin
  T.Lines[(T.Head + T.Count) mod TailMax] := Line;
  if T.Count < TailMax then
    Inc(T.Count)
  else
    T.Head := (T.Head + 1) mod TailMax;
  Inc(T.Total);
  { відгорнуте не тікає з-під очей, коли приходить нове }
  if (T.Back > 0) and (T.Back < TailMax) then
    Inc(T.Back);
end;

function TailLine(const T: TTail; Index: LongInt): string;
begin
  if (Index < 0) or (Index >= T.Count) then
    Exit('');
  Result := T.Lines[(T.Head + Index) mod TailMax];
end;

function TailFirst(const T: TTail; Rows: LongInt): LongInt;
begin
  Result := T.Count - Rows - T.Back;
  if Result < 0 then
    Result := 0;
end;

procedure TailScroll(var T: TTail; Delta, Rows: LongInt);
var
  Max: LongInt;
begin
  Max := T.Count - Rows;
  if T.Back > Max then
    T.Back := Max;
  Inc(T.Back, Delta);
  if T.Back > Max then
    T.Back := Max;
  if T.Back < 0 then
    T.Back := 0;
end;

end.
