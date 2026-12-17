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

procedure LensInit(var L: TLens; Kind: TLensKind; const Name: string);
procedure LensAdd(var L: TLens; Level: TFactLevel; const Text: string);

{ Лінза пакета: що він уміє і чого просить. }
function LensForPackage(const Name: string;
  const Rights: TPackageRights): TLens;

{ Чи є хоч один небезпечний факт. Саме це показує «рентген». }
function LensHasDanger(const L: TLens): Boolean;

{ Скільки фактів цього рівня. }
function LensCountLevel(const L: TLens; Level: TFactLevel): LongInt;

implementation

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

end.
