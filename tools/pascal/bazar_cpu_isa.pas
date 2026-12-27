{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Read-only x86-64 ISA evidence for Bazar (wsm-cpu-isa/1 semantics).

  The common feature set is the intersection of every processor block exported
  by the Linux kernel in /proc/cpuinfo. Missing or incomplete input is unknown,
  never an assumed baseline. No CPUID, MSR, Python, shell or external command.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}

unit bazar_cpu_isa;

interface

uses
  SysUtils;

function DetectCpuIsaLevelFromText(const CpuInfoText: string;
  var Level: Byte; var ErrorText: string): Boolean;

function DetectCpuIsaLevel(const CpuInfoPath: string;
  var Level: Byte; var ErrorText: string): Boolean;

implementation

uses
  Classes;

type
  TCpuBlock = record
    HasProcessor: Boolean;
    Flags: string;
  end;

const
  { x86-64-v1 is not an assumption: prove its ABI baseline from every CPU. }
  V1Features: array[0..1] of string = ('sse2', 'lm');
  V2Features: array[0..6] of string = (
    'cx16', 'lahf_lm', 'popcnt', 'pni', 'ssse3', 'sse4_1', 'sse4_2'
  );
  { Linux exports the quoted XSAVE feature as "xsave". OSXSAVE is a
    runtime CPUID bit without a stable /proc/cpuinfo flag name. The kernel
    exposes AVX only after its XSAVE state setup has succeeded. }
  V3Features: array[0..8] of string = (
    'avx', 'avx2', 'bmi1', 'bmi2', 'f16c', 'fma', 'abm', 'movbe', 'xsave'
  );
  V4Features: array[0..4] of string = (
    'avx512f', 'avx512bw', 'avx512cd', 'avx512dq', 'avx512vl'
  );

procedure AddTokens(const Raw: string; Dest: TStrings);
var
  I, StartAt: LongInt;
  Token: string;
  IsSeparator: Boolean;
begin
  StartAt := 0;
  for I := 1 to Length(Raw) + 1 do
  begin
    IsSeparator := I > Length(Raw);
    if not IsSeparator then
      IsSeparator := Raw[I] in [#9, #10, #13, ' '];
    if IsSeparator then
    begin
      if StartAt <> 0 then
      begin
        Token := LowerCase(Copy(Raw, StartAt, I - StartAt));
        if (Token <> '') and (Dest.IndexOf(Token) < 0) then
          Dest.Add(Token);
        StartAt := 0;
      end;
    end
    else if StartAt = 0 then
      StartAt := I;
  end;
end;

function HasAll(const Flags: TStrings; const Required: array of string): Boolean;
var
  I: LongInt;
begin
  HasAll := True;
  for I := Low(Required) to High(Required) do
    if Flags.IndexOf(Required[I]) < 0 then
      begin HasAll := False; Exit; end;
end;

function DetectCpuIsaLevelFromText(const CpuInfoText: string;
  var Level: Byte; var ErrorText: string): Boolean;
var
  Lines, CommonFlags, BlockFlags: TStringList;

  { Тіло винесено в Body: доти воно лежало в try..finally, який звільняв три
    списки на кожному виході. У FPC mode винятків немає (#3417), тож те саме
    роблять три Free після виклику. }
  function Body: Boolean;
  var
    Blocks: array of TCpuBlock;
    BlockCount, ProcessorCount, I, ColonAt: LongInt;
    Line, Key, Value: string;
    HasData, HasProcessor: Boolean;
    CurrentFlags: string;
  begin
    Level := 0;
    ErrorText := '';
    Body := False;
    SetLength(Blocks, 0);
    BlockCount := 0;
    HasData := False;
    HasProcessor := False;
    CurrentFlags := '';
    Lines.Text := CpuInfoText;

    for I := 0 to Lines.Count do
    begin
      if I = Lines.Count then
        Line := ''
      else
        Line := Trim(Lines[I]);

      if Line = '' then
      begin
        if HasData then
        begin
          SetLength(Blocks, BlockCount + 1);
          Blocks[BlockCount].HasProcessor := HasProcessor;
          Blocks[BlockCount].Flags := CurrentFlags;
          Inc(BlockCount);
        end;
        HasData := False;
        HasProcessor := False;
        CurrentFlags := '';
        Continue;
      end;

      HasData := True;
      ColonAt := Pos(':', Line);
      if ColonAt <= 0 then
        Continue;
      Key := LowerCase(Trim(Copy(Line, 1, ColonAt - 1)));
      Value := Trim(Copy(Line, ColonAt + 1, MaxInt));
      if Key = 'processor' then
        HasProcessor := Value <> '';
      if Key = 'flags' then
        if CurrentFlags = '' then
          CurrentFlags := Value;
    end;

    if BlockCount = 0 then
    begin
      ErrorText := 'cpuinfo.empty: немає жодного непорожнього CPU-блоку';
      Exit;
    end;

    ProcessorCount := 0;
    for I := 0 to BlockCount - 1 do
      if Blocks[I].HasProcessor then
        Inc(ProcessorCount);

    if (ProcessorCount > 0) and (ProcessorCount <> BlockCount) then
    begin
      ErrorText := 'cpuinfo.processor-block-incomplete: не всі блоки мають processor';
      Exit;
    end;
    if (ProcessorCount = 0) and (BlockCount <> 1) then
    begin
      ErrorText := 'cpuinfo.processor-block-incomplete: кілька блоків без processor';
      Exit;
    end;

    { Build the intersection; every block must expose a non-empty flags list. }
    for I := 0 to BlockCount - 1 do
    begin
      if Trim(Blocks[I].Flags) = '' then
      begin
        ErrorText := 'cpuinfo.flags-incomplete: блок CPU не має непорожнього flags';
        Exit;
      end;

      BlockFlags.Clear;
      AddTokens(Blocks[I].Flags, BlockFlags);
      if BlockFlags.Count = 0 then
      begin
        ErrorText := 'cpuinfo.flags-incomplete: flags не містить ознак';
        Exit;
      end;

      if I = 0 then
        CommonFlags.Assign(BlockFlags)
      else
      begin
        ColonAt := CommonFlags.Count - 1;
        while ColonAt >= 0 do
        begin
          if BlockFlags.IndexOf(CommonFlags[ColonAt]) < 0 then
            CommonFlags.Delete(ColonAt);
          Dec(ColonAt);
        end;
      end;
    end;

    { Require the actual x86-64-v1 ABI baseline; absent flags mean unknown. }
    if not HasAll(CommonFlags, V1Features) then
    begin
      ErrorText := 'cpuinfo.baseline-incomplete: немає спільних sse2 і lm';
      Exit;
    end;
    Level := 1;
    if HasAll(CommonFlags, V2Features) then
      Level := 2
    else
      begin Body := True; Exit; end;
    if HasAll(CommonFlags, V3Features) then
      Level := 3
    else
      begin Body := True; Exit; end;
    if HasAll(CommonFlags, V4Features) then
      Level := 4;
    Body := True;
  end;

begin
  Lines := TStringList.Create;
  CommonFlags := TStringList.Create;
  BlockFlags := TStringList.Create;
  DetectCpuIsaLevelFromText := Body;
  BlockFlags.Free;
  CommonFlags.Free;
  Lines.Free;
end;

function DetectCpuIsaLevel(const CpuInfoPath: string;
  var Level: Byte; var ErrorText: string): Boolean;
var
  Lines: TStringList;
begin
  Level := 0;
  ErrorText := '';
  DetectCpuIsaLevel := False;
{$IFDEF LINUX}
{$IFDEF CPUX86_64}
  { У FPC mode немає try..except..finally (#3417): відсутність файла
    перевіряється до читання, а список звільняється явно. }
  if not FileExists(CpuInfoPath) then
  begin
    ErrorText := 'cpuinfo.unreadable: файл не читається: ' + CpuInfoPath;
    Exit;
  end;
  Lines := TStringList.Create;
  Lines.LoadFromFile(CpuInfoPath);
  DetectCpuIsaLevel := DetectCpuIsaLevelFromText(Lines.Text, Level, ErrorText);
  Lines.Free;
{$ELSE}
  ErrorText := 'cpuinfo.architecture: автоматичне визначення підтримано лише x86-64';
{$ENDIF}
{$ELSE}
  ErrorText := 'cpuinfo.unavailable: автоматичне визначення ISA зараз підтримано лише Linux';
{$ENDIF}
end;

end.
