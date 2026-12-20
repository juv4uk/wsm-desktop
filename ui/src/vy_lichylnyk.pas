{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  "Л╕чильник": зразок програми на каркас╕ vy_app. Увесь ╖╖ код тут: стан, д╕╖
  й малювання. В╕кна, меню, клав╕ш ╕ вус╕в вона не робить: це да╓ система.
  Нову програму починають ╕з коп╕╖ цього модуля.
}
unit vy_lichylnyk;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

{ Ре╓стру╓ програму; повторний виклик н╕чого не робить. Поверта╓ ╖╖ номер. }
function LichylnykRegister: LongInt;
function LichylnykValue: LongInt;

implementation

uses
  vy_cells, vy_events, vy_app;

var
  Me: LongInt = -1;
  Value: LongInt = 0;

function LichylnykValue: LongInt;
begin
  Result := Value;
end;

procedure Draw(var G: TCellGrid);
var
  S: string[15];
begin
  Str(Value, S);
  GridText(G, 2, 1, 'Нараховано: ' + S, 0);
  GridText(G, 2, 3, 'Стр╕лки вгору й униз', 0);
end;

{ Д╕я без зм╕сту вимкнена й поясню╓ чому. }
procedure Sync;
begin
  AppEnable(Me, 'count.sub', Value > 0, 'уже нуль');
  AppEnable(Me, 'count.reset', Value > 0, 'уже нуль');
end;

procedure Add;
begin
  if Value < 999999 then
    Inc(Value);
  Sync;
end;

procedure Sub;
begin
  if Value > 0 then
    Dec(Value);
  Sync;
end;

procedure Reset;
begin
  Value := 0;
  Sync;
end;

function Keys(Key, Mods: LongInt): Boolean;
begin
  Result := (Mods = 0) and ((Key = kUp) or (Key = kDown));
  if not Result then
    Exit;
  if Key = kUp then Add else Sub;
end;

function LichylnykRegister: LongInt;
begin
  if Me >= 0 then
    Exit(Me);
  Me := AppDefine('Л╕чильник', 26, 5, @Draw);
  if Me < 0 then
    Exit(Me);
  AppAction(Me, 'count.reset', 'Файл', 'Почати спочатку', 'ctrl+n', @Reset);
  AppAction(Me, 'count.add', 'Правка', 'Додати один', '', @Add);
  AppAction(Me, 'count.sub', 'Правка', 'В╕дняти один', '', @Sub);
  AppOnKey(Me, @Keys);
  Sync;
  Result := Me;
end;

end.
