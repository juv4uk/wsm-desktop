{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Картки встановлених пакет╕в на стол╕.
  Модуль лише чита╓ каталог пакунк╕в через TFs: в╕н не встановлю╓, не запуска╓
  й не зм╕ню╓ пакети. Картку та ╖╖ 32x32 значок перев╕ряють на вход╕.
}
unit vy_desk_packages;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  vy_fm, vy_card, vy_frame;

const
  DeskPackageMax = 8;
  DeskPackageIconSize = CardIconSize;
  DeskPackageCardMax = 32768;
  DeskPackageIconMax = 4096;

type
  TDeskPackage = record
    Directory: string;
    Path: string;
    Card: TCard;
    Icon: TCardIcon;
  end;

  TDeskPackageArray = array of TDeskPackage;

  TDeskPackages = record
    Items: TDeskPackageArray;
    Count: LongInt;
    Rejected: LongInt;
    Truncated: Boolean;
  end;

{ Чита╓ лише теку Root. Кожен ╖╖ п╕дкаталог ╕з package.card та вал╕дним значком
  ста╓ елементом. Пошкоджен╕ картки пропускаються; жоден пакет не запуска╓ться. }

function DeskPackageHasDeskIcon(const P: TDeskPackage): Boolean;
procedure DeskPackagesLoad(Fs: TFs; const Root: string; out Packages: TDeskPackages);

{ Малю╓ 32x32 значок картки. FrameSet сам в╕дс╕ка╓ п╕ксел╕ за межами кадру. }
procedure DeskPackageDrawIcon(var F: TFrame; const P: TDeskPackage;
  X, Y: LongInt; Inverse: Boolean);

implementation

function SafeDirectoryName(const S: string): Boolean;
var
  I: LongInt;
begin
  Result := (S <> '') and (S <> '.') and (S <> '..') and (Length(S) <= 255);
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if (S[I] < ' ') or (S[I] = '/') or (Ord(S[I]) = 92) then
      Exit(False);
end;

procedure SortEntries(var E: TEntryArray);
var
  I, J: LongInt;
  Key: TEntry;
begin
  for I := 1 to High(E) do
  begin
    Key := E[I];
    J := I - 1;
    while J >= 0 do
    begin
      if E[J].Name <= Key.Name then
        Break;
      E[J + 1] := E[J];
      Dec(J);
    end;
    E[J + 1] := Key;
  end;
end;

function HasPackageId(const Packages: TDeskPackages; const Id: string): Boolean;
var
  I: LongInt;
begin
  for I := 0 to Packages.Count - 1 do
    if Packages.Items[I].Card.Id = Id then
      Exit(True);
  Result := False;
end;

function DeskPackageHasDeskIcon(const P: TDeskPackage): Boolean;
var
  I: LongInt;
begin
  for I := 0 to P.Card.WinCount - 1 do
    if P.Card.Win[I].DeskIcon then
      Exit(True);
  Result := False;
end;

procedure DeskPackagesLoad(Fs: TFs; const Root: string; out Packages: TDeskPackages);
var
  Entries: TEntryArray;
  I: LongInt;
  Dir, CardPath, IconPath, Data, Err: string;
  Card: TCard;
  Icon: TCardIcon;
begin
  Packages.Count := 0;
  Packages.Rejected := 0;
  Packages.Truncated := False;
  SetLength(Packages.Items, 0);
  if (Fs = nil) or (Root = '') or (Root[1] <> '/') then
    Exit;
  if not Fs.List(Root, Entries) then
    Exit;
  Packages.Truncated := Fs.Truncated;
  SortEntries(Entries);
  for I := 0 to High(Entries) do
  begin
    if not Entries[I].IsDir or not SafeDirectoryName(Entries[I].Name) then
      Continue;
    Dir := JoinPath(Root, Entries[I].Name);
    CardPath := JoinPath(Dir, 'package.card');
    if not Fs.Exists(CardPath) then
      Continue;                         { не кожна тека ╓ пакетом }
    Err := Fs.ReadHead(CardPath, DeskPackageCardMax, Data);
    if (Err <> '') or not CardParse(Data, Card, Err) then
    begin
      Inc(Packages.Rejected);
      Continue;
    end;
    if (Card.Run <> '') and not Fs.Exists(JoinPath(Dir, Card.Run)) then
    begin
      Inc(Packages.Rejected);
      Continue;
    end;
    IconPath := JoinPath(Dir, Card.Icon);
    if not Fs.Exists(IconPath) then
    begin
      Inc(Packages.Rejected);
      Continue;
    end;
    Err := Fs.ReadHead(IconPath, DeskPackageIconMax, Data);
    if (Err <> '') or not CardIconParse(Data, Icon, Err) then
    begin
      Inc(Packages.Rejected);
      Continue;
    end;
    if HasPackageId(Packages, Card.Id) then
    begin
      Inc(Packages.Rejected);           { ╕дентиф╕катор ма╓ бути однозначним }
      Continue;
    end;
    if Packages.Count >= DeskPackageMax then
    begin
      Packages.Truncated := True;
      Break;
    end;
    SetLength(Packages.Items, Packages.Count + 1);
    Packages.Items[Packages.Count].Directory := Entries[I].Name;
    Packages.Items[Packages.Count].Path := Dir;
    Packages.Items[Packages.Count].Card := Card;
    Packages.Items[Packages.Count].Icon := Icon;
    Inc(Packages.Count);
  end;
end;

procedure DeskPackageDrawIcon(var F: TFrame; const P: TDeskPackage;
  X, Y: LongInt; Inverse: Boolean);
var
  Row, Col: LongInt;
  Black: Boolean;
begin
  for Row := 0 to DeskPackageIconSize - 1 do
    for Col := 0 to DeskPackageIconSize - 1 do
    begin
      Black := P.Icon[Row][Col + 1] = '#';
      if Inverse then
        Black := not Black;
      FrameSet(F, X + Col, Y + Row, Black);
    end;
end;

end.
