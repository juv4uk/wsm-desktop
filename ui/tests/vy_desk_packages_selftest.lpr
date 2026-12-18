{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест карток пакет╕в на стол╕: каталог, 32x32 значок, виб╕р ╕ в╕кно. }

program vy_desk_packages_selftest;

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, vy_fm, vy_card, vy_frame, vy_region, vy_wm, vy_icons,
  vy_cmd, vy_events, vy_core, vy_ctrl, vy_desk_packages;

type
  TTestNode = record
    Path: string;
    Directory: Boolean;
    Data: string;
  end;

  TTestFs = class(TFs)
  private
    Nodes: array of TTestNode;
    function Find(const P: string): LongInt;
  public
    constructor Create;
    procedure AddDir(const P: string);
    procedure AddFile(const P, Data: string);
    function ReadHead(const P: string; Max: LongInt; out Text: string): string; override;
    function List(const Dir: string; out E: TEntryArray): Boolean; override;
    function Exists(const P: string): Boolean; override;
    function IsDir(const P: string): Boolean; override;
    function MakeDir(const P: string): Boolean; override;
    function Copy(const Src, Dst: string): Boolean; override;
    function Move(const Src, Dst: string): Boolean; override;
    function Remove(const P: string): Boolean; override;
  end;

var
  Checks, Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    Inc(Failures);
  end;
end;

constructor TTestFs.Create;
begin
  inherited Create;
  SetLength(Nodes, 0);
  AddDir('/');
end;

function TTestFs.Find(const P: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to High(Nodes) do
    if Nodes[I].Path = P then
      Exit(I);
  Result := -1;
end;

procedure TTestFs.AddDir(const P: string);
var
  N: LongInt;
begin
  if Find(P) >= 0 then
    Exit;
  N := Length(Nodes);
  SetLength(Nodes, N + 1);
  Nodes[N].Path := P;
  Nodes[N].Directory := True;
  Nodes[N].Data := '';
end;

procedure TTestFs.AddFile(const P, Data: string);
var
  N: LongInt;
begin
  N := Find(P);
  if N < 0 then
  begin
    N := Length(Nodes);
    SetLength(Nodes, N + 1);
  end;
  Nodes[N].Path := P;
  Nodes[N].Directory := False;
  Nodes[N].Data := Data;
end;

function TTestFs.ReadHead(const P: string; Max: LongInt; out Text: string): string;
var
  N: LongInt;
begin
  Text := '';
  N := Find(P);
  if N < 0 then
    Exit(#$CE#$C5#$CD#$C1#$A4' '#$D4#$C1#$CB#$CF#$C7#$CF' '#$C6#$C1#$CA#$CC#$C1'');
  if Nodes[N].Directory then
    Exit(#$C3#$C5' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7'');
  Text := Nodes[N].Data;
  if (Max < 0) then
    Exit(#$CE#$C5#$D0#$D2#$C1#$D7#$C9#$CC#$D8#$CE#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2'');
  if Length(Text) > Max then
    SetLength(Text, Max);
  Result := '';
end;

function TTestFs.List(const Dir: string; out E: TEntryArray): Boolean;
var
  I, N: LongInt;
begin
  SetLength(E, 0);
  Result := (Find(Dir) >= 0) and IsDir(Dir);
  if not Result then
    Exit;
  for I := 0 to High(Nodes) do
    if (Nodes[I].Path <> Dir) and (ParentPath(Nodes[I].Path) = Dir) then
    begin
      N := Length(E);
      SetLength(E, N + 1);
      E[N].Name := BaseName(Nodes[I].Path);
      E[N].IsDir := Nodes[I].Directory;
      if Nodes[I].Directory then
        E[N].Size := 0
      else
        E[N].Size := Length(Nodes[I].Data);
    end;
end;

function TTestFs.Exists(const P: string): Boolean;
begin
  Result := Find(P) >= 0;
end;

function TTestFs.IsDir(const P: string): Boolean;
var
  N: LongInt;
begin
  N := Find(P);
  Result := (N >= 0) and Nodes[N].Directory;
end;

function TTestFs.MakeDir(const P: string): Boolean;
begin
  Result := False;
end;

function TTestFs.Copy(const Src, Dst: string): Boolean;
begin
  Result := False;
end;

function TTestFs.Move(const Src, Dst: string): Boolean;
begin
  Result := False;
end;

function TTestFs.Remove(const P: string): Boolean;
begin
  Result := False;
end;

function MakeIcon: string;
var
  Y, X: LongInt;
  Row: string;
begin
  Result := '';
  for Y := 0 to CardIconSize - 1 do
  begin
    Row := '';
    for X := 0 to CardIconSize - 1 do
      if (X = 0) and (Y = 0) then
        Row := Row + '#'
      else
        Row := Row + '.';
    Result := Result + Row + #10;
  end;
end;

function MakeCard(const Id: string; Resize: string = 'no'): string;
begin
  Result :=
    'card=1' + #10 +
    'id=' + Id + #10 +
    'version=1.0' + #10 +
    'title='#$E7#$CF#$C4#$C9#$CE#$CE#$C9#$CB'' + #10 +
    'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 +
    'icon=icon.txt' + #10 +
    'window.1.title='#$F7#$A6#$CB#$CE#$CF' '#$E7#$CF#$C4#$C9#$CE#$CE#$C9#$CB#$C1'' + #10 +
    'window.1.size=120x120' + #10 +
    'window.1.resize=' + Resize + #10 +
    'window.1.desk-icon=yes' + #10 +
    'menu.1.title='#$E7#$CF#$C4#$C9#$CE#$CE#$C9#$CB'' + #10 +
    'menu.1.item.1='#$FA#$C1#$D0#$D5#$D3#$D4#$C9#$D4#$C9'|Ctrl+O|open' + #10 +
    'menu.1.item.2=-' + #10 +
    'menu.1.item.3='#$FA#$C1#$CB#$D2#$C9#$D4#$C9'|Ctrl+W|window.close' + #10;
end;

procedure Populate(Fs: TTestFs);
var
  Card, Duplicate, Broken, BrokenRun: string;
begin
  Card := MakeCard('test-app');
  Duplicate := MakeCard('test-app');  { повторний ID в╕дхиля╓ться }
  Broken := StringReplace(MakeCard('broken-app'), 'icon=icon.txt', 'icon=missing.txt', []);
  BrokenRun := StringReplace(MakeCard('broken-run'), 'system=0.1',
    'system=0.1' + #10 + 'run=missing.wasm', []);
  Fs.AddDir('/bazar');
  Fs.AddDir('/bazar/0-valid');
  Fs.AddFile('/bazar/0-valid/package.card', Card);
  Fs.AddFile('/bazar/0-valid/icon.txt', MakeIcon);
  Fs.AddDir('/bazar/1-duplicate');
  Fs.AddFile('/bazar/1-duplicate/package.card', Duplicate);
  Fs.AddFile('/bazar/1-duplicate/icon.txt', MakeIcon);
  Fs.AddDir('/bazar/2-broken-run');
  Fs.AddFile('/bazar/2-broken-run/package.card', BrokenRun);
  Fs.AddFile('/bazar/2-broken-run/icon.txt', MakeIcon);
  Fs.AddDir('/bazar/3-broken-icon');
  Fs.AddFile('/bazar/3-broken-icon/package.card', Broken);
  Fs.AddDir('/bazar/4-not-a-package');
end;

function ReadSourceText(const Path: string; MaxBytes: LongInt;
  out Text: string): Boolean;
var
  Stream: TFileStream;
  Size: LongInt;
begin
  Result := False;
  Text := '';
  try
    Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
    try
      if Stream.Size > MaxBytes then
        Exit;
      Size := LongInt(Stream.Size);
      SetLength(Text, Size);
      if Size > 0 then
        Stream.ReadBuffer(Text[1], Size);
    finally
      Stream.Free;
    end;
    Result := True;
  except
    Text := '';
    Result := False;
  end;
end;

function CardHasExplicitSetting(const Text, Key, Expected: string): Boolean;
var
  Lines: TStringList;
  I, EqPos: LongInt;
  Line: string;
begin
  Result := False;
  Lines := TStringList.Create;
  try
    Lines.Text := Text;
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Trim(Lines[I]);
      if (Line = '') or (Line[1] = '#') then
        Continue;
      EqPos := Pos('=', Line);
      if (EqPos < 2) then
        Continue;
      if (Trim(Copy(Line, 1, EqPos - 1)) = Key) and
         (Trim(Copy(Line, EqPos + 1, Length(Line))) = Expected) then
        Exit(True);
    end;
  finally
    Lines.Free;
  end;
end;

procedure CheckRepositoryCard(const LabelText, PackageDir, CardPath: string;
  IsTemplate: Boolean; var CardCount, AppCount, ResourceCount: LongInt);
var
  Card: TCard;
  Icon: TCardIcon;
  Data, Err, IconData, IconPath, RunPath: string;
  M, I, J, Actions, MenuActions, ShortcutCount, Key, Mods: LongInt;
  SeenKeys, SeenMods: array[0..CardMenuMax * CardItemMax - 1] of LongInt;
  Item: TCardItem;
  IsProgram, Ok, Duplicate: Boolean;
begin
  Inc(CardCount);
  Ok := ReadSourceText(CardPath, DeskPackageCardMax, Data);
  Check(LabelText + ': '#$CB#$C1#$D2#$D4#$CB#$C1' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'', Ok);
  if not Ok then
    Exit;

  if IsTemplate then
  begin
    Data := StringReplace(Data, '@VYSHNIA_PACKAGE_ID@',
      'vyshnia-0.1.0-abcdef0', [rfReplaceAll]);
    Check(LabelText + ': ID '#$DA#$C1#$CC#$C5#$D6#$CE#$CF#$D3#$D4#$A6' '#$DB#$C1#$C2#$CC#$CF#$CE#$D5' '#$D0#$A6#$C4#$D3#$D4#$C1#$D7#$CC#$C5#$CE#$CF'',
      Pos('@VYSHNIA_PACKAGE_ID@', Data) = 0);
  end;

  Ok := CardParse(Data, Card, Err);
  Check(LabelText + ': '#$CB#$C1#$D2#$D4#$CB#$C1' '#$D0#$D2#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$D3#$D5#$D7#$CF#$D2#$C9#$CA' '#$D2#$CF#$DA#$C2#$A6#$D2'', Ok);
  if not Ok then
  begin
    WriteLn('    ', Err);
    Exit;
  end;

  Check(LabelText + ': ID '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$C1#$A4' '#$D4#$C5#$C3#$A6' '#$D0#$C1#$CB#$D5#$CE#$CB#$C1'',
    CompareText(Card.Id, ExtractFileName(ExcludeTrailingPathDelimiter(PackageDir))) = 0);

  IconPath := IncludeTrailingPathDelimiter(PackageDir) + Card.Icon;
  Ok := ReadSourceText(IconPath, DeskPackageIconMax, IconData) and
    CardIconParse(IconData, Icon, Err);
  Check(LabelText + ': '#$DA#$CE#$C1#$DE#$CF#$CB' '#$A6#$D3#$CE#$D5#$A4' '#$D4#$C1' '#$CD#$C1#$A4' '#$C6#$CF#$D2#$CD#$C1#$D4' 32x32', Ok);

  IsProgram := (Card.Run <> '') or (Card.WinCount > 0) or
    (Card.MenuCount > 0) or (Card.Rights[crScreen] = 'own-window');

  if IsProgram then
  begin
    Inc(AppCount);
    Check(LabelText + ': '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$CD#$C1#$A4' '#$D7#$CC#$C1#$D3#$CE#$C5' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF'',
      Card.Rights[crScreen] = 'own-window');
    Check(LabelText + ': '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$CF#$C7#$CF#$CC#$CF#$DB#$D5#$A4' '#$C8#$CF#$DE#$C1' '#$C2' '#$CF#$C4#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF'',
      Card.WinCount > 0);
    Check(LabelText + ': '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$CF#$C7#$CF#$CC#$CF#$DB#$D5#$A4' '#$CD#$C5#$CE#$C0'',
      Card.MenuCount > 0);

    if Card.Run <> '' then
    begin
      RunPath := IncludeTrailingPathDelimiter(PackageDir) + Card.Run;
      Check(LabelText + ': '#$D7#$C9#$CB#$CF#$CE#$D5#$D7#$C1#$CE#$C9#$CA' '#$CD#$CF#$C4#$D5#$CC#$D8' '#$D0#$D2#$C9#$D3#$D5#$D4#$CE#$A6#$CA'', FileExists(RunPath));
    end;

    Actions := 0;
    ShortcutCount := 0;
    FillChar(SeenKeys, SizeOf(SeenKeys), 0);
    FillChar(SeenMods, SizeOf(SeenMods), 0);
    for M := 0 to Card.MenuCount - 1 do
    begin
      MenuActions := 0;
      Check(LabelText + ': '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$CD#$C5#$CE#$C0' '#$CD#$C1#$A4' '#$CE#$C1#$DA#$D7#$D5'',
        Card.Menu[M].Title <> '');
      for I := 0 to Card.Menu[M].Count - 1 do
      begin
        Item := Card.Menu[M].Items[I];
        if Item.Separator then
          Continue;
        Inc(MenuActions);
        Inc(Actions);
        Check(LabelText + ': '#$D0#$D5#$CE#$CB#$D4' '#$CD#$C5#$CE#$C0' '#$CD#$C1#$A4' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5'',
          (Item.Text <> '') and (Item.Command <> ''));
        Check(LabelText + ': '#$CB#$CF#$D6#$CE#$C1' '#$C4#$A6#$D1' '#$CD#$C1#$A4' '#$CB#$CC#$C1#$D7#$A6#$DB#$CE#$C5' '#$D3#$D0#$CF#$CC#$D5#$DE#$C5#$CE#$CE#$D1'',
          Item.Hint <> '');
        if Item.Hint <> '' then
        begin
          Ok := ParseBinding(Item.Hint, Key, Mods);
          Check(LabelText + ': '#$CB#$CC#$C1#$D7#$A6#$DB#$CE#$C5' '#$D3#$D0#$CF#$CC#$D5#$DE#$C5#$CE#$CE#$D1' '#$CD#$C1#$A4' '#$D3#$C9#$CE#$D4#$C1#$CB#$D3#$C9#$D3' '#$D3#$C9#$D3#$D4#$C5#$CD#$C9'',
            Ok);
          if Ok then
          begin
            Duplicate := False;
            for J := 0 to ShortcutCount - 1 do
              if (SeenKeys[J] = Key) and (SeenMods[J] = Mods) then
                Duplicate := True;
            Check(LabelText + ': '#$CB#$CC#$C1#$D7#$A6#$DB#$CE#$C5' '#$D3#$D0#$CF#$CC#$D5#$DE#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$C4#$D5#$C2#$CC#$C0#$A4#$D4#$D8#$D3#$D1'',
              not Duplicate);
            if not Duplicate then
            begin
              SeenKeys[ShortcutCount] := Key;
              SeenMods[ShortcutCount] := Mods;
              Inc(ShortcutCount);
            end;
          end;
        end;
      end;
      Check(LabelText + ': '#$CB#$CF#$D6#$CE#$C5' '#$CD#$C5#$CE#$C0' '#$CD#$C1#$A4' '#$D0#$D2#$C9#$CE#$C1#$CA#$CD#$CE#$A6' '#$CF#$C4#$CE#$D5' '#$C4#$A6#$C0'',
        MenuActions > 0);
    end;
    Check(LabelText + ': '#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CF' '#$D0#$D2#$C9#$CE#$C1#$CA#$CD#$CE#$A6' '#$CF#$C4#$CE#$D5' '#$C4#$A6#$C0'', Actions > 0);
  end
  else
  begin
    Inc(ResourceCount);
    Check(LabelText + ': '#$D2#$C5#$D3#$D5#$D2#$D3' '#$D1#$D7#$CE#$CF' '#$CE#$C5' '#$DA#$C1#$D0#$C9#$D4#$D5#$A4' '#$D7#$A6#$CB#$CF#$CE#$CE#$C9#$CA' '#$C4#$CF#$D3#$D4#$D5#$D0'',
      (Card.Rights[crScreen] = 'none') and
      CardHasExplicitSetting(Data, 'rights.screen', 'none'));
    Check(LabelText + ': '#$D2#$C5#$D3#$D5#$D2#$D3' '#$CE#$C5' '#$CD#$C1#$D3#$CB#$D5#$A4' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5' '#$C2#$C5#$DA' '#$D7#$A6#$CB#$CE#$C1'',
      (Card.WinCount = 0) and (Card.MenuCount = 0) and (Card.Run = ''));
  end;
end;

procedure CheckRepositoryPackageCards;
var
  Search: TSearchRec;
  Root, PackageDir, CardPath, TemplatePath: string;
  Found, CardCount, AppCount, ResourceCount: LongInt;
begin
  Check(#$CB#$CF#$CD#$C5#$CE#$D4#$C1#$D2' '#$CE#$C5' '#$D0#$A6#$C4#$CD#$A6#$CE#$D1#$A4' '#$D1#$D7#$CE#$D5' '#$D7#$A6#$C4#$CD#$CF#$D7#$D5' '#$D7#$A6#$C4' '#$D7#$A6#$CB#$CF#$CE'',
    not CardHasExplicitSetting('# rights.screen=none' + #10 + 'card=1',
      'rights.screen', 'none'));
  Check(#$D1#$D7#$CE#$C1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$D7#$A6#$C4' '#$D7#$A6#$CB#$CF#$CE' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1' '#$D1#$CB' '#$D0#$CF#$CC#$C5' '#$CB#$C1#$D2#$D4#$CB#$C9'',
    CardHasExplicitSetting('card=1' + #10 + 'rights.screen=none',
      'rights.screen', 'none'));
  WriteLn('== '#$B6#$CE#$D4#$C5#$D2#$C6#$C5#$CA#$D3#$CE#$C9#$CA' '#$CB#$CF#$CE#$D4#$D2#$C1#$CB#$D4' '#$D7#$C9#$C8#$A6#$C4#$CE#$C9#$C8' '#$D0#$C1#$CB#$D5#$CE#$CB#$A6#$D7' ==');
  Root := 'ui' + PathDelim + 'packages';
  Check(#$D4#$C5#$CB#$C1' '#$D7#$C9#$C8#$A6#$C4#$CE#$C9#$C8' '#$D0#$C1#$CB#$D5#$CE#$CB#$A6#$D7' '#$A6#$D3#$CE#$D5#$A4'', DirectoryExists(Root));
  if not DirectoryExists(Root) then
    Exit;

  CardCount := 0;
  AppCount := 0;
  ResourceCount := 0;
  Found := FindFirst(IncludeTrailingPathDelimiter(Root) + '*',
    faDirectory, Search);
  Check(#$D0#$C5#$D2#$C5#$CC#$A6#$CB' '#$D4#$C5#$CB' '#$D0#$C1#$CB#$D5#$CE#$CB#$A6#$D7' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'', Found = 0);
  if Found = 0 then
  begin
    repeat
      if (Search.Name = '.') or (Search.Name = '..') then
        Continue;
      PackageDir := IncludeTrailingPathDelimiter(Root) + Search.Name;
      CardPath := IncludeTrailingPathDelimiter(PackageDir) + 'package.card';
      TemplatePath := IncludeTrailingPathDelimiter(PackageDir) + 'package.card.in';
      if FileExists(CardPath) then
        CheckRepositoryCard(Search.Name, PackageDir, CardPath, False,
          CardCount, AppCount, ResourceCount);
      if FileExists(TemplatePath) then
        CheckRepositoryCard(Search.Name, PackageDir, TemplatePath, True,
          CardCount, AppCount, ResourceCount);
    until FindNext(Search) <> 0;
    FindClose(Search);
  end;

  Check(#$D5' '#$D2#$C5#$D0#$CF#$DA#$C9#$D4#$CF#$D2#$A6#$A7' '#$A4' '#$CB#$C1#$D2#$D4#$CB#$C9' '#$C1#$C2#$CF' '#$DB#$C1#$C2#$CC#$CF#$CE#$C9' '#$D0#$C1#$CB#$D5#$CE#$CB#$A6#$D7'', CardCount > 0);
  Check(#$A4' '#$D0#$D2#$C9#$CB#$CC#$C1#$C4' '#$D0#$C1#$CB#$D5#$CE#$CB#$C1' '#$DA' '#$D7#$A6#$CB#$CE#$CF#$CD' '#$A6' '#$C4#$A6#$D1#$CD#$C9'', AppCount > 0);
  Check(#$D2#$C5#$D3#$D5#$D2#$D3#$CE#$C9#$CA' '#$D0#$C1#$CB#$D5#$CE#$CF#$CB' '#$D1#$D7#$CE#$CF' '#$D7#$A6#$C4#$C4#$A6#$CC#$C5#$CE#$C9#$CA' '#$D7#$A6#$C4' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD'', ResourceCount > 0);
  WriteLn('  '#$CB#$C1#$D2#$D4#$CF#$CB' '#$A6' '#$DB#$C1#$C2#$CC#$CF#$CE#$A6#$D7': ', CardCount,
    ', '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$CE#$C9#$C8' '#$CF#$D0#$C9#$D3#$A6#$D7': ', AppCount,
    ', '#$D2#$C5#$D3#$D5#$D2#$D3#$CE#$C9#$C8' '#$CF#$D0#$C9#$D3#$A6#$D7': ', ResourceCount);
end;

var
  Fs: TTestFs;
  Packages: TDeskPackages;
  Icon: TCardIcon;
  ParsedCard: TCard;
  Err: string;
  F: TFrame;
  Wm: TWm;
  Damage: TRegion;
  Reg: TCmdRegistry;
  Ev: TEvent;
  Pkg: LongInt;
begin
  if (ParamCount > 0) and (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_desk_packages_selftest [--selftest]');
    Halt(2);
  end;

  Checks := 0;
  Failures := 0;
  CheckRepositoryPackageCards;
  Fs := TTestFs.Create;
  try
    Populate(Fs);
    WriteLn('== '#$FE#$C9#$D4#$C1#$CE#$CE#$D1' '#$CB#$C1#$D2#$D4#$CF#$CB' ==');
    DeskPackagesLoad(Fs, '/bazar', Packages);
    Check(#$CF#$C4#$CE#$C1' '#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C1' '#$CB#$C1#$D2#$D4#$CB#$C1' '#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C5#$CE#$C1'', Packages.Count = 1);
    Check(#$C4#$D5#$C2#$CC#$A6#$CB#$C1#$D4' ID, '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA' '#$D7#$C9#$CB#$CF#$CE#$D5#$D7#$C1#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$A6' '#$DA#$CE#$C1#$DE#$CF#$CB' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$A6'', Packages.Rejected = 3);
    Check(#$D0#$A6#$C4#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$C2#$C5#$DA' '#$CB#$C1#$D2#$D4#$CB#$C9' '#$CE#$C5' '#$D7#$D7#$C1#$D6#$C1#$A4#$D4#$D8#$D3#$D1' '#$D0#$C1#$CB#$C5#$D4#$CF#$CD'', Packages.Count = 1);
    Check(#$CB#$C1#$D2#$D4#$CB#$C1' '#$D0#$CF#$DA#$CE#$C1#$DE#$C1#$A4' '#$DA#$CE#$C1#$DE#$CF#$CB' '#$CE#$C1' '#$D3#$D4#$CF#$CC#$A6'', DeskPackageHasDeskIcon(Packages.Items[0]));
    Check(#$CB#$C1#$D2#$D4#$CB#$C1' '#$CD#$C1#$A4' '#$CF#$D0#$C9#$D3' '#$CD#$C5#$CE#$C0'', (Packages.Items[0].Card.MenuCount = 1) and
      (Packages.Items[0].Card.Menu[0].Count = 3));
    Check(#$D0#$C1#$D2#$C1#$CD#$C5#$D4#$D2' resize=yes '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$D0#$C1#$D2#$D3#$C5#$D2#$CF#$CD'',
      CardParse(MakeCard('resize-test', 'yes'), ParsedCard, Err) and
      ParsedCard.Win[0].Resize);
    DeskPackagesLoad(Fs, '../bazar', Packages);
    Check(#$D7#$A6#$C4#$CE#$CF#$D3#$CE#$C9#$CA' '#$CB#$CF#$D2#$A6#$CE#$D8' '#$CE#$C5' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'', Packages.Count = 0);

    WriteLn('== '#$E6#$CF#$D2#$CD#$C1#$D4' '#$DA#$CE#$C1#$DE#$CB#$C1' ==');
    Check('32x32 '#$DA#$CE#$C1#$DE#$CF#$CB' '#$D0#$D2#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$D5'',
      CardIconParse(MakeIcon, Icon, Err));
    Check(#$D0#$CF#$DB#$CB#$CF#$C4#$D6#$C5#$CE#$C9#$CA' '#$DA#$CE#$C1#$DE#$CF#$CB' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
      not CardIconParse('#' + #10, Icon, Err));
    DeskPackagesLoad(Fs, '/bazar', Packages);
    FrameInit(F, 40, 40);
    DeskPackageDrawIcon(F, Packages.Items[0], 2, 3, False);
    Check(#$D0#$C5#$D2#$DB#$C9#$CA' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$DA#$CE#$C1#$DE#$CB#$C1' '#$DE#$CF#$D2#$CE#$C9#$CA'', FrameGet(F, 2, 3));
    Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$DA#$CE#$C1#$DE#$CB#$C1' '#$C2#$A6#$CC#$C9#$CA'', not FrameGet(F, 3, 3));
    DeskPackageDrawIcon(F, Packages.Items[0], 2, 3, True);
    Check(#$A6#$CE#$D7#$C5#$D2#$D3#$A6#$D1' '#$D7#$C9#$C4#$A6#$CC#$C5#$CE#$CF#$C7#$CF' '#$DA#$CE#$C1#$DE#$CB#$C1'', not FrameGet(F, 2, 3));

    WriteLn('== '#$F3#$D4#$A6#$CC' '#$A6' '#$D7#$A6#$CB#$CE#$CF' '#$D0#$C1#$CB#$C5#$D4#$C1' ==');
    WmInit(Wm, 480, 270);
    Wm.IconsShown := True;
    WmDeskPackagesLoad(Wm, Fs, '/bazar');
    Check(#$CD#$C5#$CE#$C5#$C4#$D6#$C5#$D2' '#$D3#$D4#$CF#$CC#$D5' '#$CF#$D4#$D2#$C9#$CD#$C1#$D7' '#$D0#$C1#$CB#$C5#$D4'', Wm.DeskPackages.Count = 1);
    Pkg := WmDeskPackageAt(Wm, 5, 20);
    Check(#$D0#$C1#$CB#$C5#$D4' '#$CD#$C1#$A4' '#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$D5' '#$CE#$C1' '#$D3#$D4#$CF#$CC#$A6'', Pkg = 0);
    SetLength(Damage, 0);
    WmDeskPackageSelect(Wm, 0, Damage);
    Check(#$CB#$CC#$A6#$CB' '#$D7#$C9#$C4#$A6#$CC#$D1#$A4' '#$D0#$C1#$CB#$C5#$D4'', Wm.DeskPackageSel = 0);

    FrameInit(F, 480, 270);
    WmPaintAll(Wm, F);
    Check(#$D7#$C9#$C4#$A6#$CC#$C5#$CE#$C9#$CA' '#$DA#$CE#$C1#$DE#$CF#$CB' '#$A6#$CE#$D7#$C5#$D2#$D4#$D5#$A4' '#$D0#$C5#$D2#$DB#$C9#$CA' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8'',
      not FrameGet(F, WmDeskPackageRect(Wm, 0).L + 26, WmDeskPackageRect(Wm, 0).T));

    RegInit(Reg);
    RegisterStandard(Reg);
    Ev := MakeMouse(evMouseMove, 400, 200);
    CoreHandle(Wm, Reg, Ev, Damage);
    Check(#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C1' '#$D0#$CF#$C4#$A6#$D1' '#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$CE#$C5#$A6#$CE#$A6#$C3#$A6#$C1#$CC#$A6#$DA#$CF#$D7#$C1#$CE#$C9#$CA' '#$C4#$A6#$C1#$CC#$CF#$C7'',
      WmFindApp(Wm, AppDeskPackage) < 0);
    Ev := MakeMouse(evMouseDouble, 5, 20);
    CoreHandle(Wm, Reg, Ev, Damage);
    Check(#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C9#$CA' '#$CB#$CC#$A6#$CB' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF' '#$D0#$C1#$CB#$C5#$D4#$C1'',
      WmFindApp(Wm, AppDeskPackage) >= 0);
    Check(#$D7#$A6#$CB#$CE#$CF' '#$D7#$DA#$D1#$CC#$CF' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$A6#$DA' '#$CB#$C1#$D2#$D4#$CB#$C9'',
      (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].Title = #$F7#$A6#$CB#$CE#$CF' '#$E7#$CF#$C4#$C9#$CE#$CE#$C9#$CB#$C1''));
    Check(#$D2#$CF#$DA#$CD#$A6#$D2' '#$D7#$A6#$CB#$CE#$C1' '#$D7#$DA#$D1#$D4#$CF' '#$DA' '#$CB#$C1#$D2#$D4#$CB#$C9'',
      (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].W = 122) and
      (Wm.Win[Wm.Count - 1].H = 131));
    Check(#$D0#$D5#$CE#$CB#$D4#$C9' '#$CD#$C5#$CE#$C0' '#$D7#$DA#$D1#$D4#$CF' '#$DA' '#$CB#$C1#$D2#$D4#$CB#$C9'',
      (Wm.Apps[AppDeskPackage].MenuName[0] = #$E7#$CF#$C4#$C9#$CE#$CE#$C9#$CB'') and
      (Wm.Apps[AppDeskPackage].MenuCount[0] = 3));
    Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$CE#$C5' '#$DA#$C1#$D0#$D5#$D3#$CB#$C1#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' WASM-'#$D7#$C9#$CB#$CF#$CE#$C1#$D7#$C3#$D1'',
      Wm.Apps[AppDeskPackage].MenuItems[0, 0].Cmd = MiDisabled);
    Check(#$D2#$CF#$DA#$C4#$A6#$CC#$C0#$D7#$C1#$DE' '#$CD#$C5#$CE#$C0' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'',
      Wm.Apps[AppDeskPackage].MenuItems[0, 1].Cmd = MiSeparator);
    Check(#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' window.close '#$D0#$D2#$C1#$C3#$C0#$A4' '#$C2#$C5#$DA' WASM',
      Wm.Apps[AppDeskPackage].MenuItems[0, 2].Cmd = cmClose);

    if (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].Dlg <> nil) then
    begin
      DlgClick(Wm.DeskPackageDlg, 12, 101);
      WmDeskPackageTake(Wm, Damage);
    end;
    Check(#$CB#$CE#$CF#$D0#$CB#$C1' "'#$FA#$C1#$CB#$D2#$C9#$D4#$C9'" '#$D0#$D2#$C9#$C2#$C9#$D2#$C1#$A4' '#$CB#$C1#$D2#$D4#$CB#$D5'',
      WmFindApp(Wm, AppDeskPackage) < 0);

    Wm.DeskPackages.Items[0].Card.Win[0].Resize := True;
    WmDeskPackageOpen(Wm, 0, Damage);
    Check('resize=yes '#$D3#$D4#$D7#$CF#$D2#$C0#$A4' '#$D7#$A6#$CB#$CE#$CF' '#$DA' '#$CD#$CF#$D6#$CC#$C9#$D7#$A6#$D3#$D4#$C0' '#$DA#$CD#$A6#$CE#$C9' '#$D2#$CF#$DA#$CD#$A6#$D2#$D5'',
      (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].Kind = 10));
    Check(#$D2#$CF#$DA#$DB#$C9#$D2#$C0#$D7#$C1#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$C4#$A6#$C1#$CC#$CF#$C7#$CF#$D7#$A6' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$C9'',
      (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].Dlg <> nil));
    DlgClick(Wm.DeskPackageDlg, 12, 101);
    WmDeskPackageTake(Wm, Damage);
    Check(#$D2#$CF#$DA#$DB#$C9#$D2#$C0#$D7#$C1#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$D4#$C5#$D6' '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1'', WmFindApp(Wm, AppDeskPackage) < 0);

  finally
    Fs.Free;
  end;

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
