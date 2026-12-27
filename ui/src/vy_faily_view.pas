{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Стан і текст файлів у вікні «Диски»: список томів FAT на всіх дисках, вміст тек і початок
  текстового файла. Сектори дає vy_os (OsDiskRead), розбір файлової системи vy_fat. Лише
  читання. Вікно (vy_diski) тільки викликає ці дії й малює рядки; самотест викликає те саме.
}
unit vy_faily_view;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  FailyCols = 72;
  FailyRows = 21;
  FailyFirstRow = 3;               { перший рядок списку }
  FailyListRows = 17;
  FailyViewBytes = 8192;           { стільки файла читається для перегляду }
  FailyViewLines = 400;

{ Читає томи з дисків наново й повертається до списку томів. }
procedure FailyReset;
{ Те саме, якщо кількість дисків змінилась або ще не читали. Викликається перед малюванням. }
procedure FailyRefresh;
procedure FailyMove(Delta: LongInt);
procedure FailyFirst;
procedure FailyLast;
{ Відкрити вибраний том, теку чи файл. }
procedure FailyOpen;
{ На рівень вище. }
procedure FailyBack;

function FailyCanOpen: Boolean;
function FailyCanBack: Boolean;
function FailyHasItems: Boolean;
{ Рядок вікна Row (0 .. FailyRows - 1), до FailyCols клітинок. }
function FailyLine(Row: LongInt): string;
{ Рядок вікна з вибраним елементом або -1. }
function FailySelectedRow: LongInt;

implementation

uses
  vy_fat, vy_os, vy_os_types;

type
  TScreen = (scVolumes, scFolder, scText);

  TVolume = record
    V: TFatVolume;
    Disk: string;
  end;

  TLevel = record
    Cluster: LongWord;
    Name: string;
    Sel, Top: LongInt;
  end;

var
  Scanned: Boolean = False;
  ScannedDisks: LongInt = 0;
  Screen: TScreen = scVolumes;
  Volumes: array of TVolume;
  Current: LongInt = 0;            { відкритий том }
  Levels: array of TLevel;         { шлях: [0] це корінь тому }
  Entries: TFatEntries;
  Truncated: Boolean = False;
  Sel: LongInt = 0;
  Top: LongInt = 0;
  VolSel: LongInt = 0;
  VolTop: LongInt = 0;
  Lines: array of string;
  LineCount: LongInt = 0;
  TextName: string = '';
  Notice: string = '';

function ReadSector(Disk: LongInt; Lba: QWord; var Data: TFatBlock): Boolean;
var
  Sector: TOsSector;
  I: LongInt;
begin
  ReadSector := OsDiskRead(Disk, Lba, Sector) = OsDiskOk;
  if ReadSector then
    for I := 0 to 511 do
      Data[I] := Sector[I];
end;

function Num(V: QWord): string;
begin
  Str(V, Num);
end;

function SizeText(Bytes: QWord): string;
begin
  if Bytes < 1024 then
    SizeText := Num(Bytes) + ' Б'
  else if Bytes < 1024 * 1024 then
    SizeText := Num(Bytes div 1024) + ' КіБ'
  else
    SizeText := Num(Bytes div (1024 * 1024)) + ' МіБ';
end;

{ Скільки клітинок займає рядок UTF-8. }
function Cells(const S: string): LongInt;
var
  I: LongInt;
begin
  Cells := 0;
  for I := 1 to Length(S) do
    if (Ord(S[I]) and $C0) <> $80 then
      Inc(Cells);
end;

{ Перші Max клітинок. }
function Cut(const S: string; Max: LongInt): string;
var
  I, N: LongInt;
begin
  N := 0;
  for I := 1 to Length(S) do
    if (Ord(S[I]) and $C0) <> $80 then
    begin
      if N = Max then
        Exit(Copy(S, 1, I - 1));
      Inc(N);
    end;
  Cut := S;
end;

function VolumeText(const X: TVolume): string;
begin
  VolumeText := X.Disk;
  if X.V.Partition > 0 then
    VolumeText := VolumeText + ', розділ ' + Num(X.V.Partition);
  VolumeText := VolumeText + ', FAT' + Num(X.V.Bits) + ', ' + SizeText(QWord(X.V.Total) * 512);
end;

function ItemCount: LongInt;
begin
  case Screen of
    scVolumes: ItemCount := Length(Volumes);
    scFolder: ItemCount := Length(Entries);
  else
    ItemCount := LineCount;
  end;
end;

{ Тримає вибраний рядок на екрані. }
procedure Follow;
begin
  if Sel >= ItemCount then
    Sel := ItemCount - 1;
  if Sel < 0 then
    Sel := 0;
  if Sel < Top then
    Top := Sel;
  if Sel >= Top + FailyListRows then
    Top := Sel - FailyListRows + 1;
end;

procedure FailyReset;
var
  I, J, N, Count: LongInt;
  Name: string;
  Sectors: QWord;
  Found: TFatVolumes;
begin
  Scanned := True;
  ScannedDisks := OsDiskCount;
  Screen := scVolumes;
  Volumes := nil;
  Levels := nil;
  Entries := nil;
  Notice := '';
  Sel := 0;
  Top := 0;
  VolSel := 0;
  VolTop := 0;
  Count := 0;
  for I := 0 to ScannedDisks - 1 do
    if OsDiskInfo(I, Name, Sectors) then
    begin
      Found := nil;
      FatFindVolumes(@ReadSector, I, Sectors, Found);
      N := Length(Found);
      SetLength(Volumes, Count + N);
      for J := 0 to N - 1 do
      begin
        Volumes[Count].V := Found[J];
        Volumes[Count].Disk := Name;
        Inc(Count);
      end;
    end;
end;

procedure FailyRefresh;
begin
  if (not Scanned) or (ScannedDisks <> OsDiskCount) then
    FailyReset;
end;

procedure FailyMove(Delta: LongInt);
begin
  if Screen = scText then
  begin
    Inc(Top, Delta);
    if Top > LineCount - FailyListRows then
      Top := LineCount - FailyListRows;
    if Top < 0 then
      Top := 0;
    Exit;
  end;
  Inc(Sel, Delta);
  Follow;
end;

procedure FailyFirst;
begin
  FailyMove(-MaxInt div 2);
end;

procedure FailyLast;
begin
  FailyMove(MaxInt div 2);
end;

{ Читає теку на верхівці шляху. False: лишаємось, де були. }
function LoadFolder(Cluster: LongWord): Boolean;
var
  List: TFatEntries;
  More: Boolean;
begin
  LoadFolder := FatList(@ReadSector, Volumes[Current].V, Cluster, List, More);
  if not LoadFolder then
  begin
    Notice := 'Теку не прочитано';
    Exit;
  end;
  Entries := List;
  Truncated := More;
end;

procedure OpenVolume;
begin
  Current := Sel;
  if not LoadFolder(0) then
    Exit;
  VolSel := Sel;
  VolTop := Top;
  SetLength(Levels, 1);
  Levels[0].Cluster := 0;
  Levels[0].Name := '';
  Screen := scFolder;
  Sel := 0;
  Top := 0;
end;

{ E за значенням: LoadFolder замінює Entries, звідки його взято. }
procedure OpenFolder(E: TFatEntry);
var
  N: LongInt;
  Cluster: LongWord;
begin
  N := Length(Levels);
  if N >= 32 then
  begin
    Notice := 'Теки вкладені занадто глибоко';
    Exit;
  end;
  Cluster := E.Cluster;
  if not LoadFolder(Cluster) then
    Exit;
  Levels[N - 1].Sel := Sel;
  Levels[N - 1].Top := Top;
  SetLength(Levels, N + 1);
  Levels[N].Cluster := Cluster;
  Levels[N].Name := E.Name;
  Sel := 0;
  Top := 0;
end;

{ Замінює те, що не є коректним UTF-8 чи друкованим символом, на крапку. }
function Printable(const S: RawByteString): string;
var
  R: RawByteString;
  I, J, N, Len: LongInt;
  C: Byte;
  Ok: Boolean;
begin
  R := '';
  I := 1;
  Len := Length(S);
  while I <= Len do
  begin
    C := Ord(S[I]);
    if C < $80 then
    begin
      if C = 9 then
        R := R + '  '
      else if (C < 32) or (C = 127) then
        R := R + '.'
      else
        R := R + AnsiChar(C);
      Inc(I);
      Continue;
    end;
    if (C and $E0) = $C0 then
      N := 1
    else if (C and $F0) = $E0 then
      N := 2
    else if (C and $F8) = $F0 then
      N := 3
    else
      N := 0;
    Ok := (N > 0) and (I + N <= Len);
    if Ok then
      for J := 1 to N do
        if (Ord(S[I + J]) and $C0) <> $80 then
          Ok := False;
    if Ok then
    begin
      R := R + Copy(S, I, N + 1);
      Inc(I, N + 1);
    end
    else
    begin
      R := R + '.';
      Inc(I);
    end;
  end;
  SetCodePage(R, CP_UTF8, False);
  Printable := R;
end;

procedure AddLine(const S: string);
begin
  if LineCount < FailyViewLines then
  begin
    Lines[LineCount] := S;
    Inc(LineCount);
  end;
end;

{ Рядок файла, порізаний по ширині вікна. }
procedure AddWrapped(const S: string);
var
  Rest, Head: string;
begin
  Rest := S;
  repeat
    Head := Cut(Rest, FailyCols);
    AddLine(Head);
    Delete(Rest, 1, Length(Head));
  until (Rest = '') or (LineCount >= FailyViewLines);
end;

procedure OpenFile(const E: TFatEntry);
var
  Data: RawByteString;
  I, From: LongInt;
  Line: RawByteString;
begin
  if not FatReadHead(@ReadSector, Volumes[Current].V, E, FailyViewBytes, Data) then
  begin
    Notice := 'Файл не прочитано';
    Exit;
  end;
  SetLength(Lines, FailyViewLines);
  LineCount := 0;
  if Pos(#0, Data) > 0 then
  begin
    AddLine('Це не текст: у файлі є нульові байти.');
    AddLine('Розмір: ' + SizeText(E.Size));
  end
  else
  begin
    From := 1;
    for I := 1 to Length(Data) + 1 do
      if (I > Length(Data)) or (Data[I] = #10) then
      begin
        Line := Copy(Data, From, I - From);
        if (Line <> '') and (Line[Length(Line)] = #13) then
          SetLength(Line, Length(Line) - 1);
        if (I <= Length(Data)) or (Line <> '') then
          AddWrapped(Printable(Line));
        From := I + 1;
      end;
    if E.Size > LongWord(FailyViewBytes) then
      AddLine('... показано перші ' + SizeText(FailyViewBytes) + ' із ' + SizeText(E.Size));
  end;
  Levels[High(Levels)].Sel := Sel;
  Levels[High(Levels)].Top := Top;
  TextName := E.Name;
  Screen := scText;
  Top := 0;
end;

procedure FailyOpen;
begin
  if not FailyCanOpen then
    Exit;
  Notice := '';
  if Screen = scVolumes then
    OpenVolume
  else if Entries[Sel].IsDir then
    OpenFolder(Entries[Sel])
  else
    OpenFile(Entries[Sel]);
end;

procedure FailyBack;
var
  N: LongInt;
begin
  Notice := '';
  case Screen of
    scText:
      begin
        Screen := scFolder;
        Sel := Levels[High(Levels)].Sel;
        Top := Levels[High(Levels)].Top;
        Lines := nil;
        LineCount := 0;
      end;
    scFolder:
      begin
        N := Length(Levels);
        if N <= 1 then
        begin
          Screen := scVolumes;
          Sel := VolSel;
          Top := VolTop;
          Entries := nil;
          Levels := nil;
        end
        else if LoadFolder(Levels[N - 2].Cluster) then
        begin
          SetLength(Levels, N - 1);
          Sel := Levels[N - 2].Sel;
          Top := Levels[N - 2].Top;
          Follow;
        end;
      end;
  end;
end;

function FailyCanOpen: Boolean;
begin
  FailyCanOpen := (Screen <> scText) and (Sel >= 0) and (Sel < ItemCount);
end;

function FailyCanBack: Boolean;
begin
  FailyCanBack := Screen <> scVolumes;
end;

function FailyHasItems: Boolean;
begin
  FailyHasItems := ItemCount > 0;
end;

function Path: string;
var
  I: LongInt;
begin
  Path := '';
  for I := 1 to High(Levels) do
    Path := Path + '/' + Levels[I].Name;
  if Path = '' then
    Path := '/';
end;

function ItemText(I: LongInt): string;
var
  Name, Right: string;
  Gap: LongInt;
begin
  if Screen = scVolumes then
    Exit(Cut(VolumeText(Volumes[I]), FailyCols));
  if Screen = scText then
    Exit(Lines[I]);
  Name := Entries[I].Name;
  if Entries[I].IsDir then
  begin
    Name := Name + '/';
    Right := 'тека';
  end
  else
    Right := SizeText(Entries[I].Size);
  Name := Cut(Name, FailyCols - 12);
  Gap := FailyCols - Cells(Name) - Cells(Right);
  ItemText := Name + StringOfChar(' ', Gap) + Right;
end;

function FailyLine(Row: LongInt): string;
var
  I: LongInt;
begin
  FailyLine := '';
  if Row = 0 then
  begin
    case Screen of
      scVolumes: FailyLine := 'Томи FAT на дисках, лише читання';
      scFolder: FailyLine := Cut(VolumeText(Volumes[Current]), FailyCols);
    else
      FailyLine := Cut(TextName, FailyCols);
    end;
  end
  else if Row = 1 then
  begin
    if (Screen = scVolumes) and (Length(Volumes) = 0) then
    begin
      if ScannedDisks = 0 then
        FailyLine := 'Дисків для читання нема'
      else
        FailyLine := 'На дисках (' + Num(ScannedDisks) + ') томів FAT не знайдено';
    end
    else if Screen = scFolder then
    begin
      FailyLine := Cut(Path, FailyCols - 24);
      if Truncated then
        FailyLine := FailyLine + '  показано перші ' + Num(FatMaxEntries)
      else if Length(Entries) = 0 then
        FailyLine := FailyLine + '  тека порожня';
    end;
  end
  else if Row = 2 then
    FailyLine := Notice
  else if (Row >= FailyFirstRow) and (Row < FailyFirstRow + FailyListRows) then
  begin
    I := Top + Row - FailyFirstRow;
    if I < ItemCount then
      FailyLine := ItemText(I);
  end
  else if Row = FailyRows - 1 then
  begin
    if Screen = scText then
      FailyLine := 'Вгору/вниз: гортати  Backspace: назад'
    else
      FailyLine := 'Вгору/вниз: вибір  Enter: відкрити  Backspace: назад';
  end;
end;

function FailySelectedRow: LongInt;
begin
  if (Screen = scText) or (ItemCount = 0) then
    Exit(-1);
  FailySelectedRow := FailyFirstRow + Sel - Top;
end;

end.
