{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  "Лічильник": зразок програми на каркасі vy_app. Увесь її код тут: стан, дії
  й малювання. Вікна, меню, клавіш і вусів вона не робить: це дає система.
  Нову програму починають із копії цього модуля.
}
unit vy_lichylnyk;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

interface

{ Реєструє програму; повторний виклик нічого не робить. Повертає її номер. }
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
  GridText(G, 2, 3, 'Стрілки вгору й униз', 0);
end;

{ Дія без змісту вимкнена й пояснює чому. }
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
  Me := AppDefine('Лічильник', 26, 5, @Draw);
  if Me < 0 then
    Exit(Me);
  { Ctrl+N може вже належати іншій програмі (реєстр клавіш спільний): тоді пункт без клавіші. }
  if not AppAction(Me, 'count.reset', 'Файл', 'Почати спочатку', 'ctrl+n', @Reset) then
    AppAction(Me, 'count.reset', 'Файл', 'Почати спочатку', '', @Reset);
  AppAction(Me, 'count.add', 'Правка', 'Додати один', '', @Add);
  AppAction(Me, 'count.sub', 'Правка', 'Відняти один', '', @Sub);
  AppOnKey(Me, @Keys);
  Sync;
  Result := Me;
end;

end.
