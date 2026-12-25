{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ FPC-mode witness for the hardware-provider record/procedure design.

  Compile with: fpc -Mfpc -Sh fpc_mode_hw_provider_selftest.lpr }
// There is intentionally no {$mode objfpc} directive in this source:
// файл мусить збиратися саме в режимі FPC, і сторож джерел
// (tools/pascal/wsm_pascal_sources.pas) шукає цей рядок як виняток.
// Рядок навмисно в //, а не в блоковому коментарі: літеральні дужки
// всередині { } вкладають коментар (див. tests/pascal-comment-nesting-known.txt).
program fpc_mode_hw_provider_selftest;

{$H+}
{$CODEPAGE UTF8}

type
  THwValues = array of LongInt;

  THwSnapshot = record
    ReportSource: string;
    Values: THwValues;
  end;

  THwProviderContext = record
    StaticSnapshot: THwSnapshot;
    Root: string;
  end;

  THwSnapshotProc = function(var Context: THwProviderContext): THwSnapshot;

  THwProvider = record
    Context: THwProviderContext;
    ReadSnapshot: THwSnapshotProc;
  end;

var
  Checks: LongInt;
  Failures: LongInt;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if Condition then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    Inc(Failures);
  end;
end;

function HwStaticSnapshot(var Context: THwProviderContext): THwSnapshot;
begin
  HwStaticSnapshot := Context.StaticSnapshot;
end;

function HwHostSnapshot(var Context: THwProviderContext): THwSnapshot;
var
  Snapshot: THwSnapshot;
begin
  Snapshot.ReportSource := Context.Root;
  SetLength(Snapshot.Values, 1);
  Snapshot.Values[0] := Length(Context.Root);
  HwHostSnapshot := Snapshot;
end;

procedure HwProviderInitStatic(var Provider: THwProvider;
  const Snapshot: THwSnapshot);
begin
  Provider.Context.StaticSnapshot := Snapshot;
  Provider.Context.Root := '';
  Provider.ReadSnapshot := @HwStaticSnapshot;
end;

procedure HwProviderInitHost(var Provider: THwProvider; const Root: string);
begin
  Provider.Context.Root := Root;
  Provider.ReadSnapshot := @HwHostSnapshot;
end;

var
  Provider, ProviderCopy: THwProvider;
  HostProvider, HostCopy: THwProvider;
  Input, StaticOutput, Output: THwSnapshot;
begin
  Checks := 0;
  Failures := 0;
  Initialize(Provider);
  Initialize(ProviderCopy);
  Initialize(HostProvider);
  Initialize(HostCopy);
  Initialize(Input);
  Initialize(StaticOutput);
  Initialize(Output);

  Provider.ReadSnapshot := nil;
  Check('nil callback is representable', Provider.ReadSnapshot = nil);

  Input.ReportSource := 'static-report';
  SetLength(Input.Values, 2);
  Input.Values[0] := 17;
  Input.Values[1] := 29;
  HwProviderInitStatic(Provider, Input);
  Check('static callback is assigned', Provider.ReadSnapshot <> nil);

  ProviderCopy := Provider;
  Finalize(Input);
  StaticOutput := ProviderCopy.ReadSnapshot(ProviderCopy.Context);
  Check('record-held callback receives its var context',
    StaticOutput.ReportSource = 'static-report');
  Check('returned record preserves dynamic-array values',
    (Length(StaticOutput.Values) = 2) and
    (StaticOutput.Values[0] = 17) and (StaticOutput.Values[1] = 29));
  Finalize(Provider);
  Finalize(ProviderCopy);
  Check('managed result survives provider finalization',
    (StaticOutput.ReportSource = 'static-report') and
    (Length(StaticOutput.Values) = 2) and
    (StaticOutput.Values[0] = 17) and (StaticOutput.Values[1] = 29));

  HwProviderInitHost(HostProvider, '/fixture/sys');
  HostCopy := HostProvider;
  HostCopy.Context.Root := '/copied/sys';
  Output := HostCopy.ReadSnapshot(HostCopy.Context);
  Check('host callback reads the copied context',
    Output.ReportSource = '/copied/sys');
  Check('host callback returns derived data',
    (Length(Output.Values) = 1) and
    (Output.Values[0] = Length('/copied/sys')));
  Check('copied context does not rewrite the original',
    HostProvider.Context.Root = '/fixture/sys');

  Finalize(HostProvider);
  Finalize(HostCopy);
  Check('host result survives provider finalization',
    (Output.ReportSource = '/copied/sys') and
    (Length(Output.Values) = 1) and
    (Output.Values[0] = Length('/copied/sys')));

  WriteLn('FPC_MODE_HW_PROVIDER_SELFTEST checks=', Checks,
    ' failures=', Failures);
  if Failures <> 0 then
    Halt(1);
end.
