{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Б╕бл╕отека системних п╕ктограм WSM: ориг╕нальн╕ знаки 32x32, один б╕т,
  прозор╕ д╕лянки. Арт генеру╓ ui/tools/gen_system_icons.py.
  1 у 32-б╕тному рядку - чорний п╕ксель, 0 - прозора д╕лянка.
}
unit vy_system_icons;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  vy_frame;

const
  SystemIconSize = 32;
  SystemIconCount = 32;
  SystemIconHome = 0;
  SystemIconFolder = 1;
  SystemIconDocument = 2;
  SystemIconImage = 3;
  SystemIconAudio = 4;
  SystemIconVideo = 5;
  SystemIconArchive = 6;
  SystemIconTrash = 7;
  SystemIconDisplay = 8;
  SystemIconNetwork = 9;
  SystemIconWifi = 10;
  SystemIconBluetooth = 11;
  SystemIconBattery = 12;
  SystemIconStorage = 13;
  SystemIconUsb = 14;
  SystemIconSpeaker = 15;
  SystemIconMicrophone = 16;
  SystemIconPower = 17;
  SystemIconLock = 18;
  SystemIconSearch = 19;
  SystemIconHelp = 20;
  SystemIconInfo = 21;
  SystemIconWarning = 22;
  SystemIconError = 23;
  SystemIconCheck = 24;
  SystemIconClose = 25;
  SystemIconRefresh = 26;
  SystemIconBack = 27;
  SystemIconForward = 28;
  SystemIconUser = 29;
  SystemIconPrinter = 30;
  SystemIconCamera = 31;

function SystemIconName(Icon: LongInt): string;
{ Малю╓ знак у (X,Y); Inverse м╕ня╓ чорний та б╕лий, прозор╕сть збер╕га╓. }
procedure DrawSystemIcon(var F: TFrame; X, Y, Icon: LongInt; Inverse: Boolean);
{ К╕льк╕сть чорних п╕ксел╕в у вих╕дному малюнку; для межових тест╕в ╕ галере╖. }
function SystemIconInkCount(Icon: LongInt): LongInt;

implementation

{$I vy_system_icons_data.inc}

const
  Names: array[0..SystemIconCount - 1] of string = (
    'Дом╕вка', 'Тека', 'Документ', 'Зображення', 'Ауд╕о', 'В╕део', 'Арх╕в', 'Кошик',
    'Екран', 'Мережа', 'Wi-Fi', 'Bluetooth', 'Батарея', 'Накопичувач', 'USB', 'Гучномовець',
    'М╕крофон', 'Живлення', 'Замок', 'Пошук', 'Допомога', '╤нформац╕я', 'Увага', 'Помилка',
    'П╕дтвердження', 'Закрити', 'Оновити', 'Назад', 'Уперед', 'Користувач', 'Принтер', 'Камера'
  );

function SystemIconName(Icon: LongInt): string;
begin
  if (Icon < 0) or (Icon >= SystemIconCount) then
    Exit('');
  Result := Names[Icon];
end;

procedure DrawSystemIcon(var F: TFrame; X, Y, Icon: LongInt; Inverse: Boolean);
var
  Row, Col: LongInt;
begin
  if (Icon < 0) or (Icon >= SystemIconCount) then
    Exit;
  for Row := 0 to SystemIconSize - 1 do
    for Col := 0 to SystemIconSize - 1 do
      if (SystemIconArt[Icon, Row] and (LongWord($80000000) shr Col)) <> 0 then
        FrameSet(F, X + Col, Y + Row, not Inverse);
end;

function SystemIconInkCount(Icon: LongInt): LongInt;
var
  Row, Col: LongInt;
begin
  Result := 0;
  if (Icon < 0) or (Icon >= SystemIconCount) then
    Exit;
  for Row := 0 to SystemIconSize - 1 do
    for Col := 0 to SystemIconSize - 1 do
      if (SystemIconArt[Icon, Row] and (LongWord($80000000) shr Col)) <> 0 then
        Inc(Result);
end;

end.
