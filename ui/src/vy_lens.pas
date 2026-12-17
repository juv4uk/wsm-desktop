{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Чарівна лінза: що показує наведення на обʼєкт.

  Лінза — це не вікно й не меню. Це набір ФАКТІВ про обʼєкт, які
  інтерфейс показує шаром поверх нього. Тому цей модуль нічого не
  малює й не знає про вікна: він перетворює дані, які в системі вже є,
  у короткі твердження зрозумілою мовою.

  Правило: факт або безпечний, або небезпечний, або нейтральний.
  Небезпечний факт не ховається — на ньому й тримається весь сенс
  лінзи. }

unit vy_lens;

{$mode objfpc}{$H+}

interface

const
  LensMaxFacts = 16;
  LensTextMax = 95;

type
  TLensKind = (lkPackage, lkProgram, lkDevice);

  TFactLevel = (flInfo, flSafe, flDanger);

  TLensFact = record
    Level: TFactLevel;
    Text: string[LensTextMax];
  end;

  TLens = record
    Kind: TLensKind;
    Name: string[LensTextMax];
    Count: LongInt;
    Facts: array[0..LensMaxFacts - 1] of TLensFact;
  end;

{ Права, які пакет просить у картці. }
  TPackageRights = record
    ReadsFiles: Boolean;
    WritesFiles: Boolean;
    UsesNetwork: Boolean;
    RunsOtherPrograms: Boolean;
  end;

{ Доступ програми до файлів — те, що хост уже перевірив.
  FPC не парсить JSON: сюди приходить готовий запис. }
  TProgramAccess = record
    ReadsFiles: Boolean;
    WritesFiles: Boolean;
    SeesHostFiles: Boolean;
  end;

procedure LensInit(var L: TLens; Kind: TLensKind; const Name: string);
procedure LensAdd(var L: TLens; Level: TFactLevel; const Text: string);

{ Лінза програми: що вона бачить і чи може змінити. }
function LensForProgram(const Name: string;
  const Access: TProgramAccess): TLens;

{ Лінза пакета: що він уміє і чого просить. }
function LensForPackage(const Name: string;
  const Rights: TPackageRights): TLens;

{ Чи є хоч один небезпечний факт. Саме це показує «рентген». }
function LensHasDanger(const L: TLens): Boolean;

{ Скільки фактів цього рівня. }
function LensCountLevel(const L: TLens; Level: TFactLevel): LongInt;

{ Найгірший рівень у лінзі: за ним інтерфейс вибирає колір. }
function LensWorstLevel(const L: TLens): TFactLevel;

{ Один рядок для тісного місця: «безпечний», «1 небезпека»,
  «3 небезпеки». Саме це видно, коли лінза ще не розгорнута. }
function LensBadge(const L: TLens): string;

implementation

{ Без SysUtils: модуль спільний для хоста й ядра, а тягнути туди
  цілу бібліотеку заради одного перетворення числа — зайве. }
function SmallIntToStr(V: LongInt): string;
var
  Buf: array[0..11] of Char;
  N: LongInt;
  T: Char;
  I, J: LongInt;
begin
  if V = 0 then Exit('0');
  N := 0;
  while (V > 0) and (N <= 11) do
  begin
    Buf[N] := Chr(Ord('0') + (V mod 10));
    V := V div 10;
    Inc(N);
  end;
  for I := 0 to (N div 2) - 1 do
  begin
    J := N - 1 - I;
    T := Buf[I]; Buf[I] := Buf[J]; Buf[J] := T;
  end;
  Result := '';
  for I := 0 to N - 1 do
    Result := Result + Buf[I];
end;

procedure LensInit(var L: TLens; Kind: TLensKind; const Name: string);
begin
  L.Kind := Kind;
  L.Name := Name;
  L.Count := 0;
end;

procedure LensAdd(var L: TLens; Level: TFactLevel; const Text: string);
begin
  if L.Count >= LensMaxFacts then Exit;
  L.Facts[L.Count].Level := Level;
  L.Facts[L.Count].Text := Text;
  Inc(L.Count);
end;

function LensForProgram(const Name: string;
  const Access: TProgramAccess): TLens;
begin
  LensInit(Result, lkProgram, Name);

  if Access.SeesHostFiles then
    LensAdd(Result, flDanger, 'бачить файли системи, не лише своєї теки')
  else
    LensAdd(Result, flSafe, 'бачить лише файли у своїй теці');

  if Access.WritesFiles then
    LensAdd(Result, flDanger, 'може змінити файли')
  else
    LensAdd(Result, flSafe, 'нічого не змінює');

  if not Access.ReadsFiles then
    LensAdd(Result, flInfo, 'не читає файлів узагалі');
end;

function LensForPackage(const Name: string;
  const Rights: TPackageRights): TLens;
begin
  LensInit(Result, lkPackage, Name);

  if Rights.ReadsFiles then
    LensAdd(Result, flInfo, 'читає файли у виданій теці');
  if Rights.WritesFiles then
    LensAdd(Result, flDanger, 'пише у файли — може змінити ваші дані');
  if Rights.UsesNetwork then
    LensAdd(Result, flDanger, 'виходить у мережу');
  if Rights.RunsOtherPrograms then
    LensAdd(Result, flDanger, 'запускає інші програми');

  if not (Rights.WritesFiles or Rights.UsesNetwork or
          Rights.RunsOtherPrograms) then
    LensAdd(Result, flSafe, 'нічого не змінює поза своєю текою');
end;

function LensHasDanger(const L: TLens): Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := 0 to L.Count - 1 do
    if L.Facts[I].Level = flDanger then Exit(True);
end;

function LensCountLevel(const L: TLens; Level: TFactLevel): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to L.Count - 1 do
    if L.Facts[I].Level = Level then Inc(Result);
end;

function LensWorstLevel(const L: TLens): TFactLevel;
begin
  if LensCountLevel(L, flDanger) > 0 then Exit(flDanger);
  if LensCountLevel(L, flInfo) > 0 then Exit(flInfo);
  Result := flSafe;
end;

function LensBadge(const L: TLens): string;
var
  N: LongInt;
begin
  N := LensCountLevel(L, flDanger);
  if N = 0 then Exit('безпечний');
  if N = 1 then Exit('1 небезпека');
  Result := SmallIntToStr(N) + ' небезпеки';
end;

end.
