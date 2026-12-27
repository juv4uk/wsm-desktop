{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Бібліотека системних піктограм WSM: оригінальні знаки 32x32, один біт,
  прозорі ділянки. Арт генерує ui/tools/gen_system_icons.py.
  1 у 32-бітному рядку - чорний піксель, 0 - прозора ділянка.
}
unit vy_system_icons;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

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
{ Малює знак у (X,Y); Inverse міняє чорний та білий, прозорість зберігає. }
procedure DrawSystemIcon(var F: TFrame; X, Y, Icon: LongInt; Inverse: Boolean);
{ Кількість чорних пікселів у вихідному малюнку; для межових тестів і галереї. }
function SystemIconInkCount(Icon: LongInt): LongInt;

implementation

{$I vy_system_icons_data.inc}

const
  Names: array[0..SystemIconCount - 1] of string = (
    'Домівка', 'Тека', 'Документ', 'Зображення', 'Аудіо', 'Відео', 'Архів', 'Кошик',
    'Екран', 'Мережа', 'Wi-Fi', 'Bluetooth', 'Батарея', 'Накопичувач', 'USB', 'Гучномовець',
    'Мікрофон', 'Живлення', 'Замок', 'Пошук', 'Допомога', 'Інформація', 'Увага', 'Помилка',
    'Підтвердження', 'Закрити', 'Оновити', 'Назад', 'Уперед', 'Користувач', 'Принтер', 'Камера'
  );

function SystemIconName(Icon: LongInt): string;
begin
  if (Icon < 0) or (Icon >= SystemIconCount) then
    Exit('');
  SystemIconName := Names[Icon];
end;

procedure DrawSystemIcon(var F: TFrame; X, Y, Icon: LongInt; Inverse: Boolean);
var
  Row, Col: LongInt;
begin
  if (Icon < 0) or (Icon >= SystemIconCount) then
    Exit;
  for Row := 0 to SystemIconSize - 1 do
    for Col := 0 to SystemIconSize - 1 do
      if (SystemIconArt[Icon * 32 + Row] and (LongWord($80000000) shr Col)) <> 0 then
        FrameSet(F, X + Col, Y + Row, not Inverse);
end;

function SystemIconInkCount(Icon: LongInt): LongInt;
var
  Row, Col: LongInt;
begin
  SystemIconInkCount := 0;
  if (Icon < 0) or (Icon >= SystemIconCount) then
    Exit;
  for Row := 0 to SystemIconSize - 1 do
    for Col := 0 to SystemIconSize - 1 do
      if (SystemIconArt[Icon * 32 + Row] and (LongWord($80000000) shr Col)) <> 0 then
        Inc(SystemIconInkCount);
end;

end.
