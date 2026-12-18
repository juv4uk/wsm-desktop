{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  "Л╕чильник": зразок програми на каркас╕ vy_app. Увесь ╖╖ код тут: стан, д╕╖
  й малювання. В╕кна, меню, клав╕ш ╕ вус╕в вона не робить: це да╓ система.
  Нову програму починають ╕з коп╕╖ цього модуля.
}
unit vy_lichylnyk;

{$mode objfpc}{$H+}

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
  GridText(G, 2, 1, #$EE#$C1#$D2#$C1#$C8#$CF#$D7#$C1#$CE#$CF': ' + S, 0);
  GridText(G, 2, 3, #$F3#$D4#$D2#$A6#$CC#$CB#$C9' '#$D7#$C7#$CF#$D2#$D5' '#$CA' '#$D5#$CE#$C9#$DA'', 0);
end;

{ Д╕я без зм╕сту вимкнена й поясню╓ чому. }
procedure Sync;
begin
  AppEnable(Me, 'count.sub', Value > 0, #$D5#$D6#$C5' '#$CE#$D5#$CC#$D8'');
  AppEnable(Me, 'count.reset', Value > 0, #$D5#$D6#$C5' '#$CE#$D5#$CC#$D8'');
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
  Me := AppDefine(#$EC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB'', 26, 5, @Draw);
  if Me < 0 then
    Exit(Me);
  AppAction(Me, 'count.reset', #$E6#$C1#$CA#$CC'', #$F0#$CF#$DE#$C1#$D4#$C9' '#$D3#$D0#$CF#$DE#$C1#$D4#$CB#$D5'', 'ctrl+n', @Reset);
  AppAction(Me, 'count.add', #$F0#$D2#$C1#$D7#$CB#$C1'', #$E4#$CF#$C4#$C1#$D4#$C9' '#$CF#$C4#$C9#$CE'', '', @Add);
  AppAction(Me, 'count.sub', #$F0#$D2#$C1#$D7#$CB#$C1'', #$F7#$A6#$C4#$CE#$D1#$D4#$C9' '#$CF#$C4#$C9#$CE'', '', @Sub);
  AppOnKey(Me, @Keys);
  Sync;
  Result := Me;
end;

end.
