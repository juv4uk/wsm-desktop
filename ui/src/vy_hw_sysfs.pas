{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Справжнє джерело знімка обладнання для інсталятора Вишні (ADR 0017), лише читання.

  Читає тільки звичайні файли /sys і /proc: диски (/sys/block), пам'ять (/proc/meminfo),
  модель процесора (/proc/cpuinfo), вид прошивки (є /sys/firmware/efi чи ні). Нічого не
  запускає, не відкриває пристроїв і не пише.

  Звіту обладнання (wsm-hwcheck) цей модуль не створює: знімок чесно каже "звіту немає"
  (hrsMissing), профіль не обрано, ідентифікацію дисків не оцінено. Достовірність звіту й
  профілю рішає окрема перевірка, а не цей модуль.
}
unit vy_hw_sysfs;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_install_hw;

const
  HostDiskMax = 32;

{ Джерело з живих /sys і /proc: запис-провайдер із vy_install_hw (ADR 0043),
  без класу. ARoot - '' у живій системі, тимчасовий каталог у перевірках. }
procedure HwProviderInitHost(var Provider: THwProvider;
  const ARoot: string = '');

{ Чи цей запис /sys/block є справжнім диском (не loop, ram, zram, dm, md, sr, fd). }
function HostIsRealDisk(const Name: string): Boolean;

implementation

uses
  SysUtils, Classes, vy_hw_report, vy_hw_profile, vy_hw_modules;

function HwHostSnapshot(var Context: THwProviderContext): THwSnapshot; forward;

procedure HwProviderInitHost(var Provider: THwProvider;
  const ARoot: string = '');
begin
  Provider.Context.Root := ARoot;
  Provider.Context.StaticSnapshot := Default(THwSnapshot);
  Provider.ReadSnapshot := @HwHostSnapshot;
end;

function HostIsRealDisk(const Name: string): Boolean;
const
  Skip: array[0..6] of string = ('loop', 'ram', 'zram', 'dm-', 'md', 'sr', 'fd');
var
  I: LongInt;
begin
  Result := (Name <> '') and (Name[1] <> '.');
  for I := 0 to High(Skip) do
    if Copy(Name, 1, Length(Skip[I])) = Skip[I] then
      Exit(False);
end;

function ReadLimited(const Path: string; Max: LongInt): string;
var
  F: TFileStream;
  N: LongInt;
begin
  Result := '';
  if not FileExists(Path) then
    Exit;
  try
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      N := F.Size;
      if N <= 0 then
        N := 4096;            { файли /proc і /sys звітують розмір 0 }
      if N > Max then
        N := Max;
      SetLength(Result, N);
      N := F.Read(Result[1], N);
      SetLength(Result, N);
    finally
      F.Free;
    end;
  except
    Result := '';
  end;
end;

function ReadSmall(const Path: string): string;
begin
  Result := ReadLimited(Path, 65536);
end;

function FirstLine(const S: string): string;
var
  P: LongInt;
begin
  P := Pos(#10, S);
  if P > 0 then
    Result := Trim(Copy(S, 1, P - 1))
  else
    Result := Trim(S);
end;

function KeyedValue(const Text, Key: string): string;
var
  P, E: LongInt;
begin
  Result := '';
  P := Pos(#10 + Key, #10 + Text);
  if P = 0 then
    Exit;
  P := P + Length(Key);
  E := P;
  while (E <= Length(Text)) and (Text[E] <> #10) do
    Inc(E);
  Result := Trim(Copy(Text, P, E - P));
  if (Result <> '') and (Result[1] = ':') then
    Result := Trim(Copy(Result, 2, Length(Result)));
end;

{ x86 exposes "model name"; the C-SKY CK610 procfs format uses "CPU:" instead.
  Do not use platform/hostname fields as a substitute for the processor identity. }
function CpuModelOf(const CpuInfo: string): string;
var
  P: LongInt;
begin
  Result := KeyedValue(CpuInfo, 'model name');
  if Result <> '' then
    Exit;
  Result := KeyedValue(CpuInfo, 'CPU:');
  P := Pos('(0x', LowerCase(Result));
  if P > 0 then
    Result := Trim(Copy(Result, 1, P - 1));
end;

{ Який із дисків тримає кореневу файлову систему. Береться major:minor кореня з mountinfo і
  порівнюється з файлами dev самого диска та його розділів у /sys/block. Якщо збігу нема (корінь на
  dm, loop, мережі або mountinfo недоступний), стан лишається "не відомо", а не "вільний": диск,
  про який не знаємо, не можна вважати безпечною ціллю. }
procedure HostMarkRunningDisk(const Root: string; Names: TStringList; var Disks: THwDiskArray);
var
  Info, Line, Dev, Dir, Found: string;
  Lines: TStringList;
  Parts: TStringList;
  I, K: LongInt;
  SR: TSearchRec;
begin
  Found := '';
  Dev := '';
  Info := ReadLimited(Root + '/proc/self/mountinfo', 1024 * 1024);
  if Info = '' then
    Exit;
  Lines := TStringList.Create;
  Parts := TStringList.Create;
  try
    Lines.Text := Info;
    Parts.Delimiter := ' ';
    Parts.StrictDelimiter := True;
    for K := 0 to Lines.Count - 1 do
    begin
      Line := Lines[K];
      Parts.DelimitedText := Line;
      if (Parts.Count > 4) and (Parts[4] = '/') then
        Dev := Parts[2];
    end;
    if Dev = '' then
      Exit;
    for I := 0 to Names.Count - 1 do
    begin
      Dir := Root + '/sys/block/' + Names[I];
      if FirstLine(ReadSmall(Dir + '/dev')) = Dev then
        Found := Names[I];
      if (Found = '') and (FindFirst(Dir + '/' + Names[I] + '*', faDirectory, SR) = 0) then
      begin
        repeat
          if FirstLine(ReadSmall(Dir + '/' + SR.Name + '/dev')) = Dev then
            Found := Names[I];
        until (Found <> '') or (FindNext(SR) <> 0);
        FindClose(SR);
      end;
      if Found <> '' then
        Break;
    end;
    if Found = '' then
      Exit;
    for I := 0 to High(Disks) do
    begin
      Disks[I].HoldsKnown := True;
      Disks[I].HoldsRunning := Disks[I].Name = '/dev/' + Found;
    end;
  finally
    Parts.Free;
    Lines.Free;
  end;
end;

function HwHostSnapshot(var Context: THwProviderContext): THwSnapshot;
var
  SR: TSearchRec;
  Names: TStringList;
  I: LongInt;
  Dir, S, Mem, Rep, Err: string;
  D: THwDisk;
  Info: THwReportInfo;
  Prof: THwProfileInfo;
  Mods: THwModList;
  Vendors, Models: TStringList;
  V, M, Path, Why, Rejected: string;
  Matched: Boolean;
  Idx: LongInt;
begin
  Result := Default(THwSnapshot);   { Initialize не обнуляє скалярні поля: Boolean лишався сміттям }
  Result.Report := hrsMissing;
  Result.SelectedDiskIndex := -1;
  Result.ReportSource := 'sysfs, без звіту hwcheck';
  Result.CpuModel := CpuModelOf(ReadSmall(Context.Root + '/proc/cpuinfo'));
  Mem := KeyedValue(ReadSmall(Context.Root + '/proc/meminfo'), 'MemTotal:');
  Result.MemoryMiB := 0;
  if Mem <> '' then
  begin
    I := Pos(' ', Mem);
    if I > 0 then
      Mem := Copy(Mem, 1, I - 1);
    Result.MemoryMiB := StrToIntDef(Mem, 0) div 1024;
  end;
  if DirectoryExists(Context.Root + '/sys/firmware/efi') then
    Result.Firmware := 'uefi'
  else
    Result.Firmware := 'bios';
  Names := TStringList.Create;
  try
    Names.Sorted := True;
    if FindFirst(Context.Root + '/sys/block/*', faAnyFile, SR) = 0 then
    begin
      repeat
        if HostIsRealDisk(SR.Name) and (Names.Count < HostDiskMax) then
          Names.Add(SR.Name);
      until FindNext(SR) <> 0;
    end;
    FindClose(SR);
    SetLength(Result.Disks, Names.Count);
    for I := 0 to Names.Count - 1 do
    begin
      Dir := Context.Root + '/sys/block/' + Names[I];
      D.Name := '/dev/' + Names[I];
      D.SizeBytes := StrToInt64Def(FirstLine(ReadSmall(Dir + '/size')), 0) * 512;
      S := FirstLine(ReadSmall(Dir + '/device/model'));
      if S = '' then
        S := FirstLine(ReadSmall(Dir + '/device/name'));
      D.Model := S;
      D.Removable := FirstLine(ReadSmall(Dir + '/removable')) = '1';
      D.IdentityEvaluated := False;
      D.IdentityMatched := False;
      D.HoldsKnown := False;
      D.HoldsRunning := False;
      Result.Disks[I] := D;
    end;
    HostMarkRunningDisk(Context.Root, Names, Result.Disks);
  finally
    Names.Free;
  end;
  { Звіт wsm-hwcheck, якщо хтось поклав його в /run/wsm. /run це tmpfs, що очищається при кожному
    завантаженні, тож звіт звідти з цього сеансу; модуль його не створює й не запускає колектор. }
  Rep := ReadLimited(Context.Root + '/run/wsm/hwcheck.json', 4 * 1024 * 1024);
  if Rep <> '' then
  begin
    Err := HwReportCheck(Rep, Info);
    if Err = '' then
      HwReportApply(Info, True, Result)
    else
      Result.ReportSource := 'звіт у /run/wsm відхилено: ' + Err;
  end;
  { Профілі заліза: /etc/wsm/profiles/hardware/<vendor>/<model>/evidence.json. Підходить перший
    придатний, чий hardware_signature збігається з пристроями PCI цієї машини. Каталог не створюється
    й не пишеться; суми артефактів не звіряються (HwProfileApply каже про це в "не оцінювалось"). }
  Matched := False;
  Rejected := '';
  Vendors := TStringList.Create;
  Models := TStringList.Create;
  try
    Vendors.Sorted := True;
    Models.Sorted := True;
    Dir := Context.Root + '/etc/wsm/profiles/hardware';
    if FindFirst(Dir + '/*', faDirectory, SR) = 0 then
    begin
      repeat
        if (SR.Name <> '.') and (SR.Name <> '..') and (SR.Attr and faDirectory <> 0) then
          Vendors.Add(SR.Name);
      until FindNext(SR) <> 0;
    end;
    FindClose(SR);
    Mods := nil;
    for I := 0 to Vendors.Count - 1 do
    begin
      V := Vendors[I];
      Models.Clear;
      if FindFirst(Dir + '/' + V + '/*', faDirectory, SR) = 0 then
      begin
        repeat
          if (SR.Name <> '.') and (SR.Name <> '..') and (SR.Attr and faDirectory <> 0) then
            Models.Add(SR.Name);
        until FindNext(SR) <> 0;
      end;
      FindClose(SR);
      for Idx := 0 to Models.Count - 1 do
      begin
        M := Models[Idx];
        Path := Dir + '/' + V + '/' + M + '/evidence.json';
        S := ReadLimited(Path, 1024 * 1024);
        if S = '' then
          Continue;
        Why := HwProfileCheck(S, Prof);
        if Why <> '' then
        begin
          if Rejected = '' then
            Rejected := V + '/' + M + ' відхилено: ' + Why;
          Continue;
        end;
        if Prof.Slug <> V + '/' + M then
        begin
          if Rejected = '' then
            Rejected := V + '/' + M + ' відхилено: slug у доказах інший';
          Continue;
        end;
        if Length(Mods) = 0 then
          Mods := HwCollectModaliases(Context.Root);
        if HwProfileMatches(Prof, Mods) then
        begin
          HwProfileApply(Prof, 'evidence.json, ' + Prof.Slug, True, Result);
          HwProfileEvaluateDisks(Prof, Result);
          Matched := True;
          Break;
        end;
      end;
      if Matched then
        Break;
    end;
  finally
    Models.Free;
    Vendors.Free;
  end;
  if (not Matched) and (Rejected <> '') then
    Result.ProfileEvidenceSource := Rejected;
end;

end.
