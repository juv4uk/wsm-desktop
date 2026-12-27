{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Міст меню IDE fp до глобального меню "Вишні" (#948, ADR 0012). Free Vision тримає
  меню як дані (ланцюжок TMenuItem); цей модуль передає його оболонці протоколом
  (MB, MT, MI, ME) щоразу, коли воно змінилось, і виконує команди, які оболонка
  повертає (C n): це номери команд Free Vision, оболонка лише передає їх назад.
  Власну стрічку меню в сітці fp ховає: меню тепер показує оболонка.
  Пункти вкладених підменю (підменю в підменю) передаються вимкненими зі стрілкою,
  бо протокол має два рівні (заголовок і список).
  Ліцензія як у vyshnia_drv.pas: наш файл під LicenseRef-VOLNOSTI.
}
unit vyshnia_menu;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  Menus, Views;

{ Ховає власну стрічку меню fp (меню показує оболонка). }
procedure VyshniaMenuHide(Bar: PMenuView);
{ Викликається з Idle: передає змінене меню, бере команди й запит закриття. }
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
  Plain := '';
  for I := 1 to Length(S) do
    if S[I] <> '~' then
      Plain := Plain + S[I];
end;

{ Єдина система скорочень (рішення власника 2026-12-14): підказку пункта задає система за
  командою, а не fp. Номери команд: Free Vision (30..33, 20..23, 82..86) і fpconst (246, 248). }
function StdHint(Cmd: LongInt): string;
begin
  case Cmd of
    30: StdHint := 'Ctrl+N';
    31: StdHint := 'Ctrl+O';
    32: StdHint := 'Ctrl+S';
    33: StdHint := 'Ctrl+Shift+S';
    248: StdHint := 'Ctrl+P';
    23: StdHint := 'Ctrl+Z';
    86: StdHint := 'Ctrl+Y';
    20: StdHint := 'Ctrl+X';
    21: StdHint := 'Ctrl+C';
    22: StdHint := 'Ctrl+V';
    246: StdHint := 'Ctrl+A';
    82: StdHint := 'Ctrl+F';
    84: StdHint := 'F3';
    83: StdHint := 'Ctrl+H';
  else
    StdHint := '';
  end;
end;

function Serialize(M: PMenu): string;
var
  Top, It: PMenuItem;
  Idx: LongInt;
  Nm, Hint, Act: string;
begin
  Serialize := 'MB'#10;
  Idx := 0;
  if M = nil then
    begin Serialize := Serialize + 'ME'#10; Exit; end;
  Top := M^.Items;
  while (Top <> nil) and (Idx < 10) do
  begin
    if Top^.Name <> nil then
    begin
      Serialize := Serialize + 'MT ' + IntToStr(Idx) + ' ' + VyshniaToUtf8(Plain(Top^.Name^)) + #10;
      if (Top^.Command = 0) and (Top^.SubMenu <> nil) then
      begin
        It := Top^.SubMenu^.Items;
        while It <> nil do
        begin
          if It^.Name = nil then
            Serialize := Serialize + 'MI ' + IntToStr(Idx) + ' - ' + #9 + #10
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
            Serialize := Serialize + 'MI ' + IntToStr(Idx) + ' ' + Act + ' ' + Hint + #9 + Nm + #10;
          end;
          It := It^.Next;
        end;
      end;
      Inc(Idx);
    end;
    Top := Top^.Next;
  end;
  Serialize := Serialize + 'ME'#10;
end;

procedure VyshniaMenuHide(Bar: PMenuView);
var
  R: TRect;
begin
  if Bar <> nil then
    Bar^.Hide;
  { верхній рядок звільнився: стіл займає його, щоб там не лишилось старої стрічки }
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
