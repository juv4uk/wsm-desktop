{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Оптичний купол — перша програма на спільному каркасі vy_app (#948, ADR 0035).

  Це детермінований ідеальний еталон п'яти осьових каналів верхньої півсфери.
  Кожний канал бачить додатну проєкцію напряму на власну вісь:
    +X, -X, +Y, -Y, +Z.
  Вектор відновлюється різницею протилежних каналів. Тут немає шуму,
  калібрування, оптичних втрат або реальних вимірів фотодатчика.

  Увесь розрахунок — цілі числа; програма лише малює модель у TCellGrid.
}
unit vy_optical_dome;

{$mode objfpc}{$H+}

interface

uses
  vy_cells, vy_app;

const
  OpticalDomeScale = 10;
  OpticalDomeDirectionCount = 17;
  OpticalDomeChannelCount = 5;

type
  TOpticalDomeVector = record
    X, Y, Z: LongInt;
  end;

  TOpticalDomeChannels = array[0..OpticalDomeChannelCount - 1] of LongInt;

{ Напрямок має довжину 10 і належить верхній півсфері (Z >= 0). }
function OpticalDomeDirection(Index: LongInt;
  out Direction: TOpticalDomeVector): Boolean;

{ Ідеальна косинусна модель для п'яти осьових каналів. }
function OpticalDomeMeasure(const Direction: TOpticalDomeVector;
  out Channels: TOpticalDomeChannels): Boolean;

{ Відновлення вектора зі значень каналів; відхиляє невалідні виміри. }
function OpticalDomeReconstruct(const Channels: TOpticalDomeChannels;
  out Direction: TOpticalDomeVector): Boolean;

{ Системна програма: меню, вікно й клавіші надає vy_app. }
function OpticalDomeRegister: LongInt;
function OpticalDomeDirectionIndex: LongInt;

implementation

uses
  vy_events;

const
  Directions: array[0..OpticalDomeDirectionCount - 1] of TOpticalDomeVector = (
    (X: 0;  Y: 0;  Z: 10),
    (X: 6;  Y: 0;  Z: 8),
    (X: -6; Y: 0;  Z: 8),
    (X: 0;  Y: 6;  Z: 8),
    (X: 0;  Y: -6; Z: 8),
    (X: 8;  Y: 0;  Z: 6),
    (X: -8; Y: 0;  Z: 6),
    (X: 0;  Y: 8;  Z: 6),
    (X: 0;  Y: -8; Z: 6),
    (X: 6;  Y: 8;  Z: 0),
    (X: -6; Y: 8;  Z: 0),
    (X: 6;  Y: -8; Z: 0),
    (X: -6; Y: -8; Z: 0),
    (X: 8;  Y: 6;  Z: 0),
    (X: -8; Y: 6;  Z: 0),
    (X: 8;  Y: -6; Z: 0),
    (X: -8; Y: -6; Z: 0));

  DirectionNames: array[0..OpticalDomeDirectionCount - 1] of string[31] = (
    'Зеніт',
    'Схід, високо',
    'Захід, високо',
    'Північ, високо',
    'Південь, високо',
    'Схід, низько',
    'Захід, низько',
    'Північ, низько',
    'Південь, низько',
    'Пн-Сх, горизонт',
    'Пн-Зх, горизонт',
    'Пд-Сх, горизонт',
    'Пд-Зх, горизонт',
    'Пн-Сх, вузько',
    'Пн-Зх, вузько',
    'Пд-Сх, вузько',
    'Пд-Зх, вузько');

  ChannelNames: array[0..OpticalDomeChannelCount - 1] of string[2] =
    ('+X', '-X', '+Y', '-Y', '+Z');

var
  Me: LongInt = -1;
  CurrentDirection: LongInt = 0;

function DirectionValid(const Direction: TOpticalDomeVector): Boolean;
var
  NormSquared: Int64;
begin
  Result := False;
  if (Direction.X < -OpticalDomeScale) or (Direction.X > OpticalDomeScale) or
     (Direction.Y < -OpticalDomeScale) or (Direction.Y > OpticalDomeScale) or
     (Direction.Z < 0) or (Direction.Z > OpticalDomeScale) then
    Exit;
  NormSquared := Int64(Direction.X) * Direction.X +
                 Int64(Direction.Y) * Direction.Y +
                 Int64(Direction.Z) * Direction.Z;
  Result := NormSquared = Int64(OpticalDomeScale) * OpticalDomeScale;
end;

function OpticalDomeDirection(Index: LongInt;
  out Direction: TOpticalDomeVector): Boolean;
begin
  Result := (Index >= 0) and (Index < OpticalDomeDirectionCount);
  if Result then
    Direction := Directions[Index]
  else
  begin
    Direction.X := 0;
    Direction.Y := 0;
    Direction.Z := 0;
  end;
end;

function OpticalDomeMeasure(const Direction: TOpticalDomeVector;
  out Channels: TOpticalDomeChannels): Boolean;
begin
  Channels[0] := 0;
  Channels[1] := 0;
  Channels[2] := 0;
  Channels[3] := 0;
  Channels[4] := 0;
  Result := DirectionValid(Direction);
  if not Result then
    Exit;

  if Direction.X > 0 then Channels[0] := Direction.X;
  if Direction.X < 0 then Channels[1] := -Direction.X;
  if Direction.Y > 0 then Channels[2] := Direction.Y;
  if Direction.Y < 0 then Channels[3] := -Direction.Y;
  Channels[4] := Direction.Z;
end;

function OpticalDomeReconstruct(const Channels: TOpticalDomeChannels;
  out Direction: TOpticalDomeVector): Boolean;
var
  I: LongInt;
begin
  Result := False;
  Direction.X := 0;
  Direction.Y := 0;
  Direction.Z := 0;
  for I := 0 to OpticalDomeChannelCount - 1 do
    if (Channels[I] < 0) or (Channels[I] > OpticalDomeScale) then
      Exit;

  Direction.X := Channels[0] - Channels[1];
  Direction.Y := Channels[2] - Channels[3];
  Direction.Z := Channels[4];
  Result := DirectionValid(Direction);
end;

function NumberText(Value: LongInt): string;
var
  S: string[12];
begin
  Str(Value, S);
  Result := S;
end;

function VectorText(const Direction: TOpticalDomeVector): string;
begin
  Result := '(' + NumberText(Direction.X) + ', ' +
    NumberText(Direction.Y) + ', ' + NumberText(Direction.Z) + ')';
end;

procedure Draw(var G: TCellGrid);
var
  Direction, Reconstructed: TOpticalDomeVector;
  Channels: TOpticalDomeChannels;
  I, Row, BarPos: LongInt;
  Bar: string;
begin
  if not OpticalDomeDirection(CurrentDirection, Direction) or
     not OpticalDomeMeasure(Direction, Channels) or
     not OpticalDomeReconstruct(Channels, Reconstructed) then
  begin
    GridText(G, 2, 2, 'Помилка моделі напрямку.', AttrInverse);
    Exit;
  end;

  GridText(G, 2, 0, 'ОПТИЧНИЙ КУПОЛ', AttrBold);
  GridText(G, 2, 1, 'Ідеальна косинусна модель • 5 осьових каналів', 0);
  GridText(G, 2, 3,
    'Напрямок ' + NumberText(CurrentDirection + 1) + '/' +
    NumberText(OpticalDomeDirectionCount) + ': ' +
    DirectionNames[CurrentDirection], AttrUnderline);
  GridText(G, 2, 4, 'Вхідний вектор: ' + VectorText(Direction), 0);
  GridText(G, 2, 6, 'КАНАЛИ (додатна проєкція на вісь)', AttrBold);

  for I := 0 to OpticalDomeChannelCount - 1 do
  begin
    Row := 7 + I;
    Bar := '';
    for BarPos := 1 to Channels[I] do
      Bar := Bar + '#';
    GridText(G, 3, Row, ChannelNames[I], 0);
    GridText(G, 11, Row, Bar, AttrBold);
    GridText(G, 25, Row, NumberText(Channels[I]) + ' / 10', 0);
  end;

  GridText(G, 2, 13, 'Відновлено: ' + VectorText(Reconstructed), 0);
  GridText(G, 2, 14, 'Різниця з входом: 0  •  ІДЕАЛЬНИЙ ЕТАЛОН', AttrBold);
  GridText(G, 2, 16, 'Керування: ← / → напрямок, Home — зеніт', 0);
  GridText(G, 2, 17, 'Без шуму, калібрування та реальних фотодатчиків.', AttrDim);
  GridText(G, 2, 18, 'Числа модельні; це ще не вимір освітленості.', AttrDim);
end;

procedure PreviousDirection;
begin
  if CurrentDirection = 0 then
    CurrentDirection := OpticalDomeDirectionCount - 1
  else
    Dec(CurrentDirection);
end;

procedure NextDirection;
begin
  Inc(CurrentDirection);
  if CurrentDirection >= OpticalDomeDirectionCount then
    CurrentDirection := 0;
end;

procedure Zenith;
begin
  CurrentDirection := 0;
end;

procedure ResetModel;
begin
  CurrentDirection := 0;
end;

function Keys(Key, Mods: LongInt): Boolean;
begin
  Result := (Mods = 0) and
    ((Key = kLeft) or (Key = kRight) or (Key = kHome) or (Key = kEnd));
  if not Result then
    Exit;

  case Key of
    kLeft: PreviousDirection;
    kRight: NextDirection;
    kHome: Zenith;
    kEnd: CurrentDirection := OpticalDomeDirectionCount - 1;
  end;
end;

function OpticalDomeRegister: LongInt;
begin
  if Me >= 0 then
    Exit(Me);

  Me := AppDefine('Оптичний купол', 64, 20, @Draw);
  if Me < 0 then
    Exit(Me);

  if not AppAction(Me, 'dome.previous', 'Напрямок',
       'Попередній напрямок', '', @PreviousDirection) or
     not AppAction(Me, 'dome.next', 'Напрямок',
       'Наступний напрямок', '', @NextDirection) or
     not AppAction(Me, 'dome.zenith', 'Напрямок',
       'До зеніту', '', @Zenith) or
     not AppAction(Me, 'dome.reset', 'Файл',
       'Скинути модель', '', @ResetModel) then
  begin
    Me := -1;
    Exit(-1);
  end;

  AppOnKey(Me, @Keys);
  Result := Me;
end;

function OpticalDomeDirectionIndex: LongInt;
begin
  Result := CurrentDirection;
end;

end.
