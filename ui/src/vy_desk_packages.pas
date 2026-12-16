{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Картки встановлених пакетів на столі.
  Модуль лише читає каталог пакунків через TFs: він не встановлює, не запускає
  й не змінює пакети. Картку та її 32x32 значок перевіряють на вході.
}
unit vy_desk_packages;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, vy_fm, vy_card, vy_frame;

const
  DeskPackageMax = 8;
  DeskPackageIconSize = CardIconSize;
  DeskPackageCardMax = 32768;
  DeskPackageIconMax = 4096;

type
  TDeskPackageTrustState = (
    dptsUnavailable, dptsAbsent, dptsVerified, dptsRejected
  );

  { Host adapter callback: UI/core receives only a verified identity or a
    bounded status. The callback itself lives outside the UI/kernel layer. }
  TDeskPackageTrustReader = function(const BazarRoot, PackageId, PackageDir: string;
    out SignerName, SignerFingerprint, ErrorText: string): Boolean;

  TDeskPackage = record
    Directory: string;
    Path: string;
    Card: TCard;
    Icon: TCardIcon;
    TrustState: TDeskPackageTrustState;
    SignerName: string;
    SignerFingerprint: string;
  end;

  TDeskPackageArray = array of TDeskPackage;

  TDeskPackages = record
    Items: TDeskPackageArray;
    Count: LongInt;
    Rejected: LongInt;
    Truncated: Boolean;
  end;

{ Читає лише теку Root. Кожен її підкаталог із package.card та валідним значком
  стає елементом. Пошкоджені картки пропускаються; жоден пакет не запускається. }

function DeskPackageHasDeskIcon(const P: TDeskPackage): Boolean;
procedure DeskPackagesLoad(Fs: TFs; const Root: string; out Packages: TDeskPackages;
  TrustReader: TDeskPackageTrustReader = nil);

{ Малює 32x32 значок картки. FrameSet сам відсікає пікселі за межами кадру. }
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

function SafeTrustSigner(const S: string): Boolean;
var
  I: LongInt;
begin
  Result := (S <> '') and (Length(S) <= 128) and (S <> '.') and (S <> '..');
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '+', '-']) then
      Exit(False);
end;

function SafeTrustFingerprint(const S: string): Boolean;
var
  I: LongInt;
begin
  Result := Length(S) = 64;
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['0'..'9', 'a'..'f']) then
      Exit(False);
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

procedure DeskPackagesLoad(Fs: TFs; const Root: string; out Packages: TDeskPackages;
  TrustReader: TDeskPackageTrustReader);
var
  Entries: TEntryArray;
  I: LongInt;
  Dir, CardPath, IconPath, Data, Err: string;
  SignerName, SignerFingerprint, TrustError: string;
  TrustState: TDeskPackageTrustState;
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
      Continue;                         { не кожна тека є пакетом }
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
      Inc(Packages.Rejected);           { ідентифікатор має бути однозначним }
      Continue;
    end;
    if Packages.Count >= DeskPackageMax then
    begin
      Packages.Truncated := True;
      Break;
    end;

    TrustState := dptsUnavailable;
    SignerName := '';
    SignerFingerprint := '';
    TrustError := '';
    if Assigned(TrustReader) then
    begin
      { Receipt is keyed by the installed Bazar directory name (full ID,
        including the NAR hash suffix), not the human-facing card ID. }
      if TrustReader(Root, Entries[I].Name, Dir, SignerName, SignerFingerprint,
        TrustError) then
      begin
        if (TrustError = '') and SafeTrustSigner(SignerName) and
           SafeTrustFingerprint(SignerFingerprint) then
          TrustState := dptsVerified
        else
        begin
          TrustState := dptsRejected;
          SignerName := '';
          SignerFingerprint := '';
        end;
      end
      else
      begin
        { A failed reader may have left partial output: never expose it. }
        SignerName := '';
        SignerFingerprint := '';
        if TrustError = '' then
          TrustState := dptsAbsent
        else
          TrustState := dptsRejected;
      end;
    end;

    SetLength(Packages.Items, Packages.Count + 1);
    Packages.Items[Packages.Count].Directory := Entries[I].Name;
    Packages.Items[Packages.Count].Path := Dir;
    Packages.Items[Packages.Count].Card := Card;
    Packages.Items[Packages.Count].Icon := Icon;
    Packages.Items[Packages.Count].TrustState := TrustState;
    Packages.Items[Packages.Count].SignerName := SignerName;
    Packages.Items[Packages.Count].SignerFingerprint := SignerFingerprint;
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
