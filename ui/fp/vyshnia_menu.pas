{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  М╕ст меню IDE fp до глобального меню "Вишн╕" (#948, ADR 0012). Free Vision трима╓
  меню як дан╕ (ланцюжок TMenuItem); цей модуль переда╓ його оболонц╕ протоколом
  (MB, MT, MI, ME) щоразу, коли воно зм╕нилось, ╕ викону╓ команди, як╕ оболонка
  поверта╓ (C n): це номери команд Free Vision, оболонка лише переда╓ ╖х назад.
  Власну стр╕чку меню в с╕тц╕ fp хова╓: меню тепер показу╓ оболонка.
  Пункти вкладених п╕дменю (п╕дменю в п╕дменю) передаються вимкненими з╕ стр╕лкою,
  бо протокол ма╓ два р╕вн╕ (заголовок ╕ список).
  Л╕ценз╕я як у vyshnia_drv.pas: наш файл п╕д LicenseRef-VOLNOSTI.
}
unit vyshnia_menu;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  Menus, Views;

{ Хова╓ власну стр╕чку меню fp (меню показу╓ оболонка). }
procedure VyshniaMenuHide(Bar: PMenuView);
{ Виклика╓ться з Idle: переда╓ зм╕нене меню, бере команди й запит закриття. }
procedure VyshniaMenuIdle(Bar: PMenuView);

implementation

uses
  SysUtils, Objects, App, Drivers, vyshnia_drv;

var
  LastSent: string = '';

function Plain(const S: string): string;
var
  I: LongInt;
begin
  Result := '';
  for I := 1 to Length(S) do
    if S[I] <> '~' then
      Result := Result + S[I];
end;

{ ╢дина система скорочень (р╕шення власника 2026-12-14): п╕дказку пункта зада╓ система за
  командою, а не fp. Номери команд: Free Vision (30..33, 20..23, 82..86) ╕ fpconst (246, 248). }
function StdHint(Cmd: LongInt): string;
begin
  case Cmd of
    30: Result := 'Ctrl+N';
    31: Result := 'Ctrl+O';
    32: Result := 'Ctrl+S';
    33: Result := 'Ctrl+Shift+S';
    248: Result := 'Ctrl+P';
    23: Result := 'Ctrl+Z';
    86: Result := 'Ctrl+Y';
    20: Result := 'Ctrl+X';
    21: Result := 'Ctrl+C';
    22: Result := 'Ctrl+V';
    246: Result := 'Ctrl+A';
    82: Result := 'Ctrl+F';
    84: Result := 'F3';
    83: Result := 'Ctrl+H';
  else
    Result := '';
  end;
end;

function Serialize(M: PMenu): string;
var
  Top, It: PMenuItem;
  Idx: LongInt;
  Nm, Hint, Act: string;
begin
  Result := 'MB'#10;
  Idx := 0;
  if M = nil then
    Exit(Result + 'ME'#10);
  Top := M^.Items;
  while (Top <> nil) and (Idx < 10) do
  begin
    if Top^.Name <> nil then
    begin
      Result := Result + 'MT ' + IntToStr(Idx) + ' ' + VyshniaToUtf8(Plain(Top^.Name^)) + #10;
      if (Top^.Command = 0) and (Top^.SubMenu <> nil) then
      begin
        It := Top^.SubMenu^.Items;
        while It <> nil do
        begin
          if It^.Name = nil then
            Result := Result + 'MI ' + IntToStr(Idx) + ' - ' + #9 + #10
          else
          begin
            Nm := VyshniaToUtf8(Plain(It^.Name^));
            Hint := '';
            if (It^.Command <> 0) and (It^.Param <> nil) then
              Hint := Plain(It^.Param^);
            if StdHint(It^.Command) <> '' then
              Hint := StdHint(It^.Command);
            if It^.Command = 0 then
              Act := 'x'
            else if It^.Disabled then
              Act := 'x'
            else
              Act := IntToStr(It^.Command);
            if It^.Command = 0 then
              Nm := Nm + ' >';
            Result := Result + 'MI ' + IntToStr(Idx) + ' ' + Act + ' ' + Hint + #9 + Nm + #10;
          end;
          It := It^.Next;
        end;
      end;
      Inc(Idx);
    end;
    Top := Top^.Next;
  end;
  Result := Result + 'ME'#10;
end;

procedure VyshniaMenuHide(Bar: PMenuView);
var
  R: TRect;
begin
  if Bar <> nil then
    Bar^.Hide;
  { верхн╕й рядок зв╕льнився: ст╕л займа╓ його, щоб там не лишилось старо╖ стр╕чки }
  if Desktop <> nil then
  begin
    Desktop^.GetBounds(R);
    R.A.Y := 0;
    Desktop^.Locate(R);
  end;
end;

procedure VyshniaMenuIdle(Bar: PMenuView);
var
  S: string;
  Cmd: LongInt;
  L: string;
  P: LongInt;
begin
  VyshniaPump(10);
  if Bar <> nil then
  begin
    S := Serialize(Bar^.Menu);
    if S <> LastSent then
    begin
      LastSent := S;
      while S <> '' do
      begin
        P := Pos(#10, S);
        L := Copy(S, 1, P - 1);
        Delete(S, 1, P);
        VyshniaSend(L);
      end;
    end;
  end;
  while VyshniaTakeCommand(Cmd) do
    if Application <> nil then
      Message(Application, evCommand, Cmd, nil);
  if VyshniaCloseRequested and (Application <> nil) then
    Message(Application, evCommand, cmQuit, nil);
end;

end.
