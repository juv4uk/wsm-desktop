{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Б╕бл╕отека системних п╕ктограм WSM: ориг╕нальн╕ знаки 32x32, один б╕т,
  прозор╕ д╕лянки. Арт генеру╓ ui/tools/gen_system_icons.py.
  1 у 32-б╕тному рядку - чорний п╕ксель, 0 - прозора д╕лянка.
}
unit vy_system_icons;

{$mode objfpc}{$H+}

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
    #$E4#$CF#$CD#$A6#$D7#$CB#$C1'', #$F4#$C5#$CB#$C1'', #$E4#$CF#$CB#$D5#$CD#$C5#$CE#$D4'', #$FA#$CF#$C2#$D2#$C1#$D6#$C5#$CE#$CE#$D1'', #$E1#$D5#$C4#$A6#$CF'', #$F7#$A6#$C4#$C5#$CF'', #$E1#$D2#$C8#$A6#$D7'', #$EB#$CF#$DB#$C9#$CB'',
    #$E5#$CB#$D2#$C1#$CE'', #$ED#$C5#$D2#$C5#$D6#$C1'', 'Wi-Fi', 'Bluetooth', #$E2#$C1#$D4#$C1#$D2#$C5#$D1'', #$EE#$C1#$CB#$CF#$D0#$C9#$DE#$D5#$D7#$C1#$DE'', 'USB', #$E7#$D5#$DE#$CE#$CF#$CD#$CF#$D7#$C5#$C3#$D8'',
    #$ED#$A6#$CB#$D2#$CF#$C6#$CF#$CE'', #$F6#$C9#$D7#$CC#$C5#$CE#$CE#$D1'', #$FA#$C1#$CD#$CF#$CB'', #$F0#$CF#$DB#$D5#$CB'', #$E4#$CF#$D0#$CF#$CD#$CF#$C7#$C1'', #$B6#$CE#$C6#$CF#$D2#$CD#$C1#$C3#$A6#$D1'', #$F5#$D7#$C1#$C7#$C1'', #$F0#$CF#$CD#$C9#$CC#$CB#$C1'',
    #$F0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1'', #$FA#$C1#$CB#$D2#$C9#$D4#$C9'', #$EF#$CE#$CF#$D7#$C9#$D4#$C9'', #$EE#$C1#$DA#$C1#$C4'', #$F5#$D0#$C5#$D2#$C5#$C4'', #$EB#$CF#$D2#$C9#$D3#$D4#$D5#$D7#$C1#$DE'', #$F0#$D2#$C9#$CE#$D4#$C5#$D2'', #$EB#$C1#$CD#$C5#$D2#$C1''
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
