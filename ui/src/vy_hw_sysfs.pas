{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Справжнє джерело знімка обладнання для інсталятора Вишні (ADR 0017), лише читання.

  Читає тільки звичайні файли /sys і /proc: диски (/sys/block), пам'ять (/proc/meminfo),
  модель процесора (/proc/cpuinfo), вид прошивки (є /sys/firmware/efi чи ні). Нічого не
  запускає, не відкриває пристроїв і не пише.

  Звіту обладнання (wsm-hwcheck) цей модуль не створює: знімок чесно каже «звіту немає»
  (hrsMissing), профіль не обрано, ідентифікацію дисків не оцінено. Достовірність звіту й
  профілю рішає окрема перевірка, а не цей модуль.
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
    FRoot: string;     { '' у живій системі, тимчасовий каталог у перевірках }
  public
    constructor Create(const ARoot: string = '');
    function Snapshot: THwSnapshot; override;
  end;

{ Чи цей запис /sys/block є справжнім диском (не loop, ram, zram, dm, md, sr, fd). }
function HostIsRealDisk(const Name: string): Boolean;

implementation

uses
  SysUtils, Classes, vy_hw_report;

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

function THostHwProvider.Snapshot: THwSnapshot;
var
  SR: TSearchRec;
  Names: TStringList;
  I: LongInt;
  Dir, S, Mem, Rep, Err: string;
  D: THwDisk;
  Info: THwReportInfo;
begin
  Initialize(Result);
  Result.Report := hrsMissing;
  Result.SelectedDiskIndex := -1;
  Result.ReportSource := 'sysfs, без звіту hwcheck';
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
      Result.Disks[I] := D;
    end;
  finally
    Names.Free;
  end;
  { Звіт wsm-hwcheck, якщо хтось поклав його в /run/wsm. /run це tmpfs, що очищається при кожному
    завантаженні, тож звіт звідти з цього сеансу; модуль його не створює й не запускає колектор. }
  Rep := ReadLimited(FRoot + '/run/wsm/hwcheck.json', 4 * 1024 * 1024);
  if Rep <> '' then
  begin
    Err := HwReportCheck(Rep, Info);
    if Err = '' then
      HwReportApply(Info, True, Result)
    else
      Result.ReportSource := 'звіт у /run/wsm відхилено: ' + Err;
  end;
end;

end.
