{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Чарівна лінза: факти про об'єкт для візуального шару.

  Це модель, а не вікно: вона нічого не малює і не виконує.
  Для пакета читає саме TCard.Rights — другу схему прав не вводимо.
  Права картки є декларацією пакета, а не доказом підпису чи sandbox.

  flUnknown означає, що джерело неповне/невалідне. Відсутність
  небезпечного факту ніколи сама по собі не означає безпечний стан. }
unit vy_lens;

{$mode objfpc}{$H+}

interface

uses
  vy_card;

const
  LensMaxFacts = 16;
  LensTextMax = 95;

type
  TLensKind = (lkPackage, lkProgram, lkDevice);

  TFactLevel = (flUnknown, flInfo, flSafe, flDanger);

  TLensFact = record
    Level: TFactLevel;
    Text: string[LensTextMax];
  end;

  TLens = record
    Kind: TLensKind;
    Name: string[LensTextMax];
    Count: LongInt;
    Complete: Boolean;
    Facts: array[0..LensMaxFacts - 1] of TLensFact;
  end;

  { Доступ програми, підтверджений host-side перевіркою.
    Цей запис описує лише файли; інші можливості тут не представлені. }
  TProgramAccess = record
    ReadsFiles: Boolean;
    WritesFiles: Boolean;
    SeesHostFiles: Boolean;
  end;

procedure LensInit(var L: TLens; Kind: TLensKind; const Name: string);
{ False означає переповнення або пошкоджений Count; факт не додається. }
function LensAdd(var L: TLens; Level: TFactLevel; const Text: string): Boolean;

{ Показує рівно ті права, які картка пакета декларує в TCard.Rights. }
function LensForPackage(const Card: TCard): TLens;

{ Огляд доступу програми до файлів. Завжди позначений як неповний:
  цей запис не описує мережу, введення та інші можливості програми. }
function LensForProgram(const Name: string;
  const Access: TProgramAccess): TLens;

{ Чи є явний небезпечний факт. Для стану перевірки використовуйте LensWorstLevel. }
function LensHasDanger(const L: TLens): Boolean;

{ -1 означає пошкоджений Count; інакше кількість фактів цього рівня. }
function LensCountLevel(const L: TLens; Level: TFactLevel): LongInt;

{ Найгірший рівень; flUnknown для порожньої, пошкодженої або неповної лінзи. }
function LensWorstLevel(const L: TLens): TFactLevel;

{ Короткий підпис без хибного твердження про безпеку. }
function LensBadge(const L: TLens): string;

implementation

function LensCountValid(const L: TLens): Boolean;
begin
  Result := (L.Count >= 0) and (L.Count <= LensMaxFacts);
end;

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

function RiskWord(N: LongInt): string;
begin
  if N = 1 then Exit('ризик');
  if (N >= 2) and (N <= 4) then Exit('ризики');
  Result := 'ризиків';
end;

procedure LensInit(var L: TLens; Kind: TLensKind; const Name: string);
begin
  L.Kind := Kind;
  L.Name := Name;
  L.Count := 0;
  L.Complete := True;
end;

function LensAdd(var L: TLens; Level: TFactLevel; const Text: string): Boolean;
begin
  Result := False;
  if not LensCountValid(L) then
  begin
    L.Complete := False;
    Exit;
  end;
  if L.Count >= LensMaxFacts then
  begin
    L.Complete := False;
    Exit;
  end;
  L.Facts[L.Count].Level := Level;
  L.Facts[L.Count].Text := Text;
  Inc(L.Count);
  Result := True;
end;

function LensForPackage(const Card: TCard): TLens;
var
  R: TCardRight;
  Value, PackageName: string;
begin
  PackageName := Card.Title;
  if PackageName = '' then
    PackageName := Card.Id;
  LensInit(Result, lkPackage, PackageName);
  if PackageName = '' then
  begin
    Result.Complete := False;
    LensAdd(Result, flUnknown, 'назву пакета не визначено');
  end;

  for R := Low(TCardRight) to High(TCardRight) do
  begin
    Value := Card.Rights[R];
    if not CardRightAllowed(R, Value) then
    begin
      Result.Complete := False;
      LensAdd(Result, flUnknown, 'невідомий запит: ' + CardRightName(R));
      Continue;
    end;

    case R of
      crScreen:
        if Value = 'own-window' then
          LensAdd(Result, flSafe, 'має лише власне вікно');
      crKeyboard:
        if Value = 'when-focused' then
          LensAdd(Result, flInfo, 'отримує клавіші лише коли вікно активне');
      crClock:
        if Value = 'read' then
          LensAdd(Result, flInfo, 'читає системний час');
      crFiles:
        if Value = 'own-folder' then
          LensAdd(Result, flSafe, 'працює лише з файлами власної теки')
        else if Value = 'ask' then
          LensAdd(Result, flInfo, 'перед доступом до файлів запитує дозвіл');
      crNet:
        if Value = 'ask' then
          LensAdd(Result, flInfo, 'перед доступом до мережі запитує дозвіл');
    end;
  end;

  if Result.Count = 0 then
    LensAdd(Result, flSafe, 'додаткових прав не заявлено');
end;

function LensForProgram(const Name: string;
  const Access: TProgramAccess): TLens;
begin
  LensInit(Result, lkProgram, Name);

  if Access.SeesHostFiles then
    LensAdd(Result, flDanger, 'бачить файли системи, не лише своєї теки')
  else
    LensAdd(Result, flSafe, 'не бачить файлів поза своєю текою');

  if Access.WritesFiles then
  begin
    if Access.SeesHostFiles then
      LensAdd(Result, flDanger, 'може змінювати файли системи')
    else
      LensAdd(Result, flInfo, 'може змінювати файли власної теки');
  end
  else
    LensAdd(Result, flSafe, 'не змінює файли');

  if not Access.ReadsFiles then
    LensAdd(Result, flInfo, 'не читає файлів');

  { Доступ до файлів — лише частина повної моделі можливостей програми. }
  LensAdd(Result, flUnknown, 'інші можливості програми тут не перевірені');
  Result.Complete := False;
end;

function LensHasDanger(const L: TLens): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if not LensCountValid(L) then
    Exit;
  for I := 0 to L.Count - 1 do
    if L.Facts[I].Level = flDanger then Exit(True);
end;

function LensCountLevel(const L: TLens; Level: TFactLevel): LongInt;
var
  I: LongInt;
begin
  Result := -1;
  if not LensCountValid(L) then
    Exit;
  Result := 0;
  for I := 0 to L.Count - 1 do
    if L.Facts[I].Level = Level then Inc(Result);
end;

function LensWorstLevel(const L: TLens): TFactLevel;
begin
  Result := flUnknown;
  if not LensCountValid(L) then
    Exit;
  if LensCountLevel(L, flDanger) > 0 then
    Exit(flDanger);
  if (not L.Complete) or (L.Count = 0) then
    Exit(flUnknown);
  if LensCountLevel(L, flInfo) > 0 then
    Exit(flInfo);
  if LensCountLevel(L, flSafe) > 0 then
    Exit(flSafe);
end;

function LensBadge(const L: TLens): string;
var
  N: LongInt;
begin
  if not LensCountValid(L) then
    Exit('помилка даних');

  N := LensCountLevel(L, flDanger);
  if N > 0 then
    Exit(SmallIntToStr(N) + ' ' + RiskWord(N));

  if (not L.Complete) or (L.Count = 0) then
    Exit('не перевірено');

  if LensCountLevel(L, flInfo) > 0 then
    Exit('є дозволи, які варто знати');

  if (L.Kind = lkPackage) and (LensCountLevel(L, flSafe) = 1) and
     (L.Facts[0].Text = 'додаткових прав не заявлено') then
    Exit('додаткових прав немає');

  if LensCountLevel(L, flSafe) > 0 then
    Exit('обмежений доступ');

  Result := 'не перевірено';
end;

end.
