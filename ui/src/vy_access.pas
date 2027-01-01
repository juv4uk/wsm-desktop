{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  vy_access: що дозволено агентові на системі (MCP, issue 1251).

  Чиста логіка без файлів і мережі: профіль доступу, рішення "можна чи ні", збереження в
  налаштуваннях "ключ=значення". Профіль "агент власника" за замовчуванням має ВСЕ; людина
  звужує його в діалозі "Доступ агентів".

  Одне залізне правило: доступ змінює лише людина з інтерфейсу. Запит від агента на зміну
  доступу відхиляється завжди, тож "повний доступ" не дає зняти обмеження, яке людина поклала.
  Те саме для журналу: інструмента, що вимикає чи стирає журнал, нема.

  Права мають ті самі рівні, що в картці пакета (vy_card): none, read, ask, full.
  ask означає "спитати людину щоразу".
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit vy_access;

interface

type
  TAgentRight = (arScreen, arInput, arWindows, arFiles, arPackages, arSettings, arServices, arNet);
  TAccessLevel = (alNone, alRead, alAsk, alFull);
  TDecision = (adDeny, adAsk, adAllow);
  { звідки прийшов запит на зміну доступу }
  TAccessSource = (asGui, asAgent);

  TAccessProfile = record
    Level: array[TAgentRight] of TAccessLevel;
    Stopped: Boolean;   { вимикач агента (#1304): не право, а запобіжник }
  end;

const
  AgentRightCount = 8;

{ Профіль "агент власника": усе дозволено. }
procedure AccessFull(var P: TAccessProfile);
{ Профіль "нічого": усе заборонено. }
procedure AccessNone(var P: TAccessProfile);
function AgentRightName(R: TAgentRight): string;
function AccessLevelName(L: TAccessLevel): string;

{ Рішення для виклику: потрібне право, чи це запис (змінює стан), чи читання. }
function AccessDecide(const P: TAccessProfile; R: TAgentRight; Write: Boolean): TDecision;

{ Змінити рівень права. Лише з інтерфейсу; від агента завжди False й профіль не міняється. }
function AccessSet(var P: TAccessProfile; R: TAgentRight; L: TAccessLevel; Source: TAccessSource): Boolean;

{ Зупинити або пустити агента. Рівні прав не чіпає. Лише з інтерфейсу. }
function AccessStop(var P: TAccessProfile; Stop: Boolean; Source: TAccessSource): Boolean;

{ Інструмент MCP -> яке право потрібне й чи це запис. False, якщо інструмента нема (відхиляємо). }
function ToolRequirement(const Tool: string; var R: TAgentRight; var Write: Boolean): Boolean;

{ Налаштування: рядки "access.agent.ПРАВО=рівень". }
function AccessSerialize(const P: TAccessProfile): string;
{ Суворо: невідоме право, невідомий рівень, повтор дають False й не міняють P. Чужі ключі пропускає. }
function AccessParse(const Text: string; var P: TAccessProfile; var Err: string): Boolean;

var
  { Чинний профіль системи. Типово "агент власника": усе дозволено (issue 1251);
    міняє його лише діалог "Доступ агентів" і файл налаштувань. }
  AgentProfile: TAccessProfile;

implementation

const
  RightNames: array[TAgentRight] of string =
    ('screen', 'input', 'windows', 'files', 'packages', 'settings', 'services', 'net');
  LevelNames: array[TAccessLevel] of string = ('none', 'read', 'ask', 'full');
  Prefix = 'access.agent.';
  StopKey = 'stop';

type
  TToolRow = record
    Name: string;
    Right: TAgentRight;
    Write: Boolean;
  end;

const
  { Каталог інструментів v0. Нових інструментів без запису тут не буває. }
  Tools: array[0..24] of TToolRow = (
    (Name: 'screen.read';        Right: arScreen;   Write: False),
    (Name: 'screen.text';        Right: arScreen;   Write: False),
    (Name: 'actions.list';       Right: arWindows;  Write: False),
    (Name: 'actions.run';        Right: arInput;    Write: True),
    (Name: 'input.key';          Right: arInput;    Write: True),
    (Name: 'input.pointer';      Right: arInput;    Write: True),
    (Name: 'windows.list';       Right: arWindows;  Write: False),
    (Name: 'windows.open';       Right: arWindows;  Write: True),
    (Name: 'windows.close';      Right: arWindows;  Write: True),
    (Name: 'windows.move';       Right: arWindows;  Write: True),
    (Name: 'files.read';         Right: arFiles;    Write: False),
    (Name: 'files.list';         Right: arFiles;    Write: False),
    (Name: 'files.write';        Right: arFiles;    Write: True),
    (Name: 'files.delete';       Right: arFiles;    Write: True),
    (Name: 'packages.list';      Right: arPackages; Write: False),
    (Name: 'packages.check';     Right: arPackages; Write: False),
    (Name: 'packages.install';   Right: arPackages; Write: True),
    (Name: 'packages.remove';    Right: arPackages; Write: True),
    (Name: 'settings.read';      Right: arSettings; Write: False),
    (Name: 'settings.write';     Right: arSettings; Write: True),
    (Name: 'services.status';    Right: arServices; Write: False),
    (Name: 'services.start';     Right: arServices; Write: True),
    (Name: 'services.stop';      Right: arServices; Write: True),
    (Name: 'net.fetch';          Right: arNet;      Write: False),
    (Name: 'net.send';           Right: arNet;      Write: True));

function AgentRightName(R: TAgentRight): string;
begin
  AgentRightName := RightNames[R];
end;

function AccessLevelName(L: TAccessLevel): string;
begin
  AccessLevelName := LevelNames[L];
end;

procedure AccessFull(var P: TAccessProfile);
var
  R: TAgentRight;
begin
  for R := Low(TAgentRight) to High(TAgentRight) do
    P.Level[R] := alFull;
  P.Stopped := False;
end;

procedure AccessNone(var P: TAccessProfile);
var
  R: TAgentRight;
begin
  for R := Low(TAgentRight) to High(TAgentRight) do
    P.Level[R] := alNone;
  P.Stopped := False;
end;

function AccessDecide(const P: TAccessProfile; R: TAgentRight; Write: Boolean): TDecision;
begin
  if P.Stopped then
    Exit(adDeny);
  case P.Level[R] of
    alNone: AccessDecide := adDeny;
    alRead: if Write then AccessDecide := adDeny else AccessDecide := adAllow;
    alAsk: AccessDecide := adAsk;
    alFull: AccessDecide := adAllow;
  end;
end;

function AccessSet(var P: TAccessProfile; R: TAgentRight; L: TAccessLevel; Source: TAccessSource): Boolean;
begin
  AccessSet := Source = asGui;
  if AccessSet then
    P.Level[R] := L;
end;

function AccessStop(var P: TAccessProfile; Stop: Boolean; Source: TAccessSource): Boolean;
begin
  AccessStop := Source = asGui;
  if AccessStop then
    P.Stopped := Stop;
end;

function ToolRequirement(const Tool: string; var R: TAgentRight; var Write: Boolean): Boolean;
var
  I: LongInt;
begin
  R := arScreen;
  Write := True;
  ToolRequirement := False;
  for I := Low(Tools) to High(Tools) do
    if Tools[I].Name = Tool then
    begin
      R := Tools[I].Right;
      Write := Tools[I].Write;
      Exit(True);
    end;
end;

function AccessSerialize(const P: TAccessProfile): string;
var
  R: TAgentRight;
begin
  AccessSerialize := '';
  for R := Low(TAgentRight) to High(TAgentRight) do
    AccessSerialize := AccessSerialize + Prefix + RightNames[R] + '=' + LevelNames[P.Level[R]] + #10;
  if P.Stopped then
    AccessSerialize := AccessSerialize + Prefix + StopKey + '=on' + #10
  else
    AccessSerialize := AccessSerialize + Prefix + StopKey + '=off' + #10;
end;

function FindRight(const Name: string; var R: TAgentRight): Boolean;
var
  X: TAgentRight;
begin
  FindRight := False;
  R := arScreen;
  for X := Low(TAgentRight) to High(TAgentRight) do
    if RightNames[X] = Name then
    begin
      R := X;
      Exit(True);
    end;
end;

function FindLevel(const Name: string; var L: TAccessLevel): Boolean;
var
  X: TAccessLevel;
begin
  FindLevel := False;
  L := alNone;
  for X := Low(TAccessLevel) to High(TAccessLevel) do
    if LevelNames[X] = Name then
    begin
      L := X;
      Exit(True);
    end;
end;

function AccessParse(const Text: string; var P: TAccessProfile; var Err: string): Boolean;
var
  Pos0, I, EqPos, LineNo: LongInt;
  Line, Key, Val: string;
  R: TAgentRight;
  L: TAccessLevel;
  Tmp: TAccessProfile;
  Seen: array[TAgentRight] of Boolean;
  SeenStop: Boolean;
begin
  SeenStop := False;
  AccessParse := False;
  Err := '';
  Tmp := P;
  for R := Low(TAgentRight) to High(TAgentRight) do
    Seen[R] := False;
  Pos0 := 1;
  LineNo := 0;
  while Pos0 <= Length(Text) do
  begin
    I := Pos0;
    while (I <= Length(Text)) and (Text[I] <> #10) do
      Inc(I);
    Line := Copy(Text, Pos0, I - Pos0);
    Pos0 := I + 1;
    Inc(LineNo);
    while (Length(Line) > 0) and (Line[Length(Line)] in [#13, ' ', #9]) do
      Delete(Line, Length(Line), 1);
    if Copy(Line, 1, Length(Prefix)) <> Prefix then
      Continue;   { чужі ключі налаштувань пропускаємо }
    EqPos := Pos('=', Line);
    if EqPos = 0 then
    begin
      Str(LineNo, Err);
      Err := 'рядок ' + Err + ': очікувалось ключ=значення';
      Exit;
    end;
    Key := Copy(Line, Length(Prefix) + 1, EqPos - Length(Prefix) - 1);
    Val := Copy(Line, EqPos + 1, Length(Line));
    if Key = StopKey then
    begin
      if SeenStop or ((Val <> 'on') and (Val <> 'off')) then
      begin
        Err := 'вимикач агента: очікувалось одне on або off';
        Exit;
      end;
      SeenStop := True;
      Tmp.Stopped := Val = 'on';
      Continue;
    end;
    if not FindRight(Key, R) then
    begin
      Err := 'невідоме право "' + Key + '"';
      Exit;
    end;
    if not FindLevel(Val, L) then
    begin
      Err := 'право ' + Key + ': невідомий рівень "' + Val + '"';
      Exit;
    end;
    if Seen[R] then
    begin
      Err := 'право ' + Key + ' повторюється';
      Exit;
    end;
    Seen[R] := True;
    Tmp.Level[R] := L;
  end;
  P := Tmp;
  AccessParse := True;
end;

initialization
  AccessFull(AgentProfile);

end.
