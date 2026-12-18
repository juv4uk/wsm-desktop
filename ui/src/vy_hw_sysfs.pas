{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Справжн╓ джерело зн╕мка обладнання для ╕нсталятора Вишн╕ (ADR 0017), лише читання.

  Чита╓ т╕льки звичайн╕ файли /sys ╕ /proc: диски (/sys/block), пам'ять (/proc/meminfo),
  модель процесора (/proc/cpuinfo), вид прошивки (╓ /sys/firmware/efi чи н╕). Н╕чого не
  запуска╓, не в╕дкрива╓ пристро╖в ╕ не пише.

  Зв╕ту обладнання (wsm-hwcheck) цей модуль не створю╓: зн╕мок чесно каже "зв╕ту нема╓"
  (hrsMissing), проф╕ль не обрано, ╕дентиф╕кац╕ю диск╕в не оц╕нено. Достов╕рн╕сть зв╕ту й
  проф╕лю р╕ша╓ окрема перев╕рка, а не цей модуль.
}
unit vy_hw_sysfs;

{$mode objfpc}{$H+}

interface

uses
  vy_install_hw;

const
  HostDiskMax = 32;

type
  THostHwProvider = class(THwProvider)
  private
    FRoot: string;     { '' у жив╕й систем╕, тимчасовий каталог у перев╕рках }
  public
    constructor Create(const ARoot: string = '');
    function Snapshot: THwSnapshot; override;
  end;

{ Чи цей запис /sys/block ╓ справжн╕м диском (не loop, ram, zram, dm, md, sr, fd). }
function HostIsRealDisk(const Name: string): Boolean;

implementation

uses
  SysUtils, Classes, vy_hw_report, vy_hw_profile, vy_hw_modules;

constructor THostHwProvider.Create(const ARoot: string);
begin
  inherited Create;
  FRoot := ARoot;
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
        N := 4096;            { файли /proc ╕ /sys зв╕тують розм╕р 0 }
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

{ Який ╕з диск╕в трима╓ кореневу файлову систему. Береться major:minor кореня з mountinfo ╕
  пор╕вню╓ться з файлами dev самого диска та його розд╕л╕в у /sys/block. Якщо зб╕гу нема (кор╕нь на
  dm, loop, мереж╕ або mountinfo недоступний), стан лиша╓ться "не в╕домо", а не "в╕льний": диск,
  про який не зна╓мо, не можна вважати безпечною ц╕ллю. }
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

function THostHwProvider.Snapshot: THwSnapshot;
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
  Result := Default(THwSnapshot);   { Initialize не обнуля╓ скалярн╕ поля: Boolean лишався см╕ттям }
  Result.Report := hrsMissing;
  Result.SelectedDiskIndex := -1;
  Result.ReportSource := 'sysfs, '#$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5' hwcheck';
  Result.CpuModel := KeyedValue(ReadSmall(FRoot + '/proc/cpuinfo'), 'model name');
  Mem := KeyedValue(ReadSmall(FRoot + '/proc/meminfo'), 'MemTotal:');
  Result.MemoryMiB := 0;
  if Mem <> '' then
  begin
    I := Pos(' ', Mem);
    if I > 0 then
      Mem := Copy(Mem, 1, I - 1);
    Result.MemoryMiB := StrToIntDef(Mem, 0) div 1024;
  end;
  if DirectoryExists(FRoot + '/sys/firmware/efi') then
    Result.Firmware := 'uefi'
  else
    Result.Firmware := 'bios';
  Names := TStringList.Create;
  try
    Names.Sorted := True;
    if FindFirst(FRoot + '/sys/block/*', faAnyFile, SR) = 0 then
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
      Dir := FRoot + '/sys/block/' + Names[I];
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
    HostMarkRunningDisk(FRoot, Names, Result.Disks);
  finally
    Names.Free;
  end;
  { Зв╕т wsm-hwcheck, якщо хтось поклав його в /run/wsm. /run це tmpfs, що очища╓ться при кожному
    завантаженн╕, тож зв╕т зв╕дти з цього сеансу; модуль його не створю╓ й не запуска╓ колектор. }
  Rep := ReadLimited(FRoot + '/run/wsm/hwcheck.json', 4 * 1024 * 1024);
  if Rep <> '' then
  begin
    Err := HwReportCheck(Rep, Info);
    if Err = '' then
      HwReportApply(Info, True, Result)
    else
      Result.ReportSource := #$DA#$D7#$A6#$D4' '#$D5' /run/wsm '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF': ' + Err;
  end;
  { Проф╕л╕ зал╕за: /etc/wsm/profiles/hardware/<vendor>/<model>/evidence.json. П╕дходить перший
    придатний, чий hardware_signature зб╕га╓ться з пристроями PCI ц╕╓╖ машини. Каталог не створю╓ться
    й не пишеться; суми артефакт╕в не зв╕ряються (HwProfileApply каже про це в "не оц╕нювалось"). }
  Matched := False;
  Rejected := '';
  Vendors := TStringList.Create;
  Models := TStringList.Create;
  try
    Vendors.Sorted := True;
    Models.Sorted := True;
    Dir := FRoot + '/etc/wsm/profiles/hardware';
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
            Rejected := V + '/' + M + ' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF': ' + Why;
          Continue;
        end;
        if Prof.Slug <> V + '/' + M then
        begin
          if Rejected = '' then
            Rejected := V + '/' + M + ' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF': slug '#$D5' '#$C4#$CF#$CB#$C1#$DA#$C1#$C8' '#$A6#$CE#$DB#$C9#$CA'';
          Continue;
        end;
        if Length(Mods) = 0 then
          Mods := HwCollectModaliases(FRoot);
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
