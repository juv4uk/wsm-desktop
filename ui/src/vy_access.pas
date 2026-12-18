{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  vy_access: що дозволено агентов╕ на систем╕ (MCP, issue 1251).

  Чиста лог╕ка без файл╕в ╕ мереж╕: проф╕ль доступу, р╕шення "можна чи н╕", збереження в
  налаштуваннях "ключ=значення". Проф╕ль "агент власника" за замовчуванням ма╓ ВСЕ; людина
  звужу╓ його в д╕алоз╕ "Доступ агент╕в".

  Одне зал╕зне правило: доступ зм╕ню╓ лише людина з ╕нтерфейсу. Запит в╕д агента на зм╕ну
  доступу в╕дхиля╓ться завжди, тож "повний доступ" не да╓ зняти обмеження, яке людина поклала.
  Те саме для журналу: ╕нструмента, що вимика╓ чи стира╓ журнал, нема.

  Права мають т╕ сам╕ р╕вн╕, що в картц╕ пакета (vy_card): none, read, ask, full.
  ask означа╓ "спитати людину щоразу".
}
{$mode objfpc}{$H+}
unit vy_access;

interface

type
  TAgentRight = (arScreen, arInput, arWindows, arFiles, arPackages, arSettings, arServices, arNet);
  TAccessLevel = (alNone, alRead, alAsk, alFull);
  TDecision = (adDeny, adAsk, adAllow);
  { зв╕дки прийшов запит на зм╕ну доступу }
  TAccessSource = (asGui, asAgent);

  TAccessProfile = record
    Level: array[TAgentRight] of TAccessLevel;
  end;

const
  AgentRightCount = 8;

{ Проф╕ль "агент власника": усе дозволено. }
procedure AccessFull(out P: TAccessProfile);
{ Проф╕ль "н╕чого": усе заборонено. }
procedure AccessNone(out P: TAccessProfile);
function AgentRightName(R: TAgentRight): string;
function AccessLevelName(L: TAccessLevel): string;

{ Р╕шення для виклику: потр╕бне право, чи це запис (зм╕ню╓ стан), чи читання. }
function AccessDecide(const P: TAccessProfile; R: TAgentRight; Write: Boolean): TDecision;

{ Зм╕нити р╕вень права. Лише з ╕нтерфейсу; в╕д агента завжди False й проф╕ль не м╕ня╓ться. }
function AccessSet(var P: TAccessProfile; R: TAgentRight; L: TAccessLevel; Source: TAccessSource): Boolean;

{ ╤нструмент MCP -> яке право потр╕бне й чи це запис. False, якщо ╕нструмента нема (в╕дхиля╓мо). }
function ToolRequirement(const Tool: string; out R: TAgentRight; out Write: Boolean): Boolean;

{ Налаштування: рядки "access.agent.ПРАВО=р╕вень". }
function AccessSerialize(const P: TAccessProfile): string;
{ Суворо: нев╕доме право, нев╕домий р╕вень, повтор дають False й не м╕няють P. Чуж╕ ключ╕ пропуска╓. }
function AccessParse(const Text: string; var P: TAccessProfile; out Err: string): Boolean;

var
  { Чинний проф╕ль системи. Типово "агент власника": усе дозволено (issue 1251);
    м╕ня╓ його лише д╕алог "Доступ агент╕в" ╕ файл налаштувань. }
  AgentProfile: TAccessProfile;

implementation

const
  RightNames: array[TAgentRight] of string =
    ('screen', 'input', 'windows', 'files', 'packages', 'settings', 'services', 'net');
  LevelNames: array[TAccessLevel] of string = ('none', 'read', 'ask', 'full');
  Prefix = 'access.agent.';

type
  TToolRow = record
    Name: string;
    Right: TAgentRight;
    Write: Boolean;
  end;

const
  { Каталог ╕нструмент╕в v0. Нових ╕нструмент╕в без запису тут не бува╓. }
  Tools: array[0..21] of TToolRow = (
    (Name: 'screen.read';        Right: arScreen;   Write: False),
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
  Result := RightNames[R];
end;

function AccessLevelName(L: TAccessLevel): string;
begin
  Result := LevelNames[L];
end;

procedure AccessFull(out P: TAccessProfile);
var
  R: TAgentRight;
begin
  for R := Low(TAgentRight) to High(TAgentRight) do
    P.Level[R] := alFull;
end;

procedure AccessNone(out P: TAccessProfile);
var
  R: TAgentRight;
begin
  for R := Low(TAgentRight) to High(TAgentRight) do
    P.Level[R] := alNone;
end;

function AccessDecide(const P: TAccessProfile; R: TAgentRight; Write: Boolean): TDecision;
begin
  case P.Level[R] of
    alNone: Result := adDeny;
    alRead: if Write then Result := adDeny else Result := adAllow;
    alAsk: Result := adAsk;
    alFull: Result := adAllow;
  end;
end;

function AccessSet(var P: TAccessProfile; R: TAgentRight; L: TAccessLevel; Source: TAccessSource): Boolean;
begin
  Result := Source = asGui;
  if Result then
    P.Level[R] := L;
end;

function ToolRequirement(const Tool: string; out R: TAgentRight; out Write: Boolean): Boolean;
var
  I: Integer;
begin
  R := arScreen;
  Write := True;
  Result := False;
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
  Result := '';
  for R := Low(TAgentRight) to High(TAgentRight) do
    Result := Result + Prefix + RightNames[R] + '=' + LevelNames[P.Level[R]] + #10;
end;

function FindRight(const Name: string; out R: TAgentRight): Boolean;
var
  X: TAgentRight;
begin
  Result := False;
  R := arScreen;
  for X := Low(TAgentRight) to High(TAgentRight) do
    if RightNames[X] = Name then
    begin
      R := X;
      Exit(True);
    end;
end;

function FindLevel(const Name: string; out L: TAccessLevel): Boolean;
var
  X: TAccessLevel;
begin
  Result := False;
  L := alNone;
  for X := Low(TAccessLevel) to High(TAccessLevel) do
    if LevelNames[X] = Name then
    begin
      L := X;
      Exit(True);
    end;
end;

function AccessParse(const Text: string; var P: TAccessProfile; out Err: string): Boolean;
var
  Pos0, I, EqPos, LineNo: Integer;
  Line, Key, Val: string;
  R: TAgentRight;
  L: TAccessLevel;
  Tmp: TAccessProfile;
  Seen: array[TAgentRight] of Boolean;
begin
  Result := False;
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
      Continue;   { чуж╕ ключ╕ налаштувань пропуска╓мо }
    EqPos := Pos('=', Line);
    if EqPos = 0 then
    begin
      Str(LineNo, Err);
      Err := #$D2#$D1#$C4#$CF#$CB' ' + Err + ': '#$CF#$DE#$A6#$CB#$D5#$D7#$C1#$CC#$CF#$D3#$D8' '#$CB#$CC#$C0#$DE'='#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1;
      Exit;
    end;
    Key := Copy(Line, Length(Prefix) + 1, EqPos - Length(Prefix) - 1);
    Val := Copy(Line, EqPos + 1, Length(Line));
    if not FindRight(Key, R) then
    begin
      Err := #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C5' '#$D0#$D2#$C1#$D7#$CF' '#$22 + Key + #$22;
      Exit;
    end;
    if not FindLevel(Val, L) then
    begin
      Err := #$D0#$D2#$C1#$D7#$CF' ' + Key + ': '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D2#$A6#$D7#$C5#$CE#$D8' '#$22 + Val + #$22;
      Exit;
    end;
    if Seen[R] then
    begin
      Err := #$D0#$D2#$C1#$D7#$CF' ' + Key + ' '#$D0#$CF#$D7#$D4#$CF#$D2#$C0#$A4#$D4#$D8#$D3#$D1;
      Exit;
    end;
    Seen[R] := True;
    Tmp.Level[R] := L;
  end;
  P := Tmp;
  Result := True;
end;

initialization
  AccessFull(AgentProfile);

end.
