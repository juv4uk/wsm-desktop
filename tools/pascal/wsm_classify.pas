{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  wsm-classify, FPC edition: the diagnostic subsystem summary as a native binary.

  The contract is copied from wsm_install/classification.py, not reinvented:
    * a subsystem is KNOWN only when every observed device is either
      driver-bound-not-tested or candidate-only, and no functional test failed;
    * a functional test applies only to its named capability, so a passed test
      never certifies a subsystem;
    * CERTIFIED stays at zero - report v1 has no coverage manifest, and a
      summary that could say CERTIFIED would authorise an installation it
      cannot support.

  JSON comes from FPC's fpjson unit (Debian: fp-units-fcl): no
  external library enters the closure, which is the whole reason this exists.

  Two build configurations, one file:
    * native - REPORT.json comes as argv[1] and is read with LoadFromFile;
    * WASI   - the report arrives on stdin and no file is opened, because the
               witness tier of the shared profile allows fd_read, fd_write and
               proc_exit and defers args_get/args_sizes_get. Keeping the argv
               branch - even unreachable - would keep args_get in the module.
  The guard is the explicit define WSM_WASI, not a compiler-supplied symbol, so
  the native build is unaffected and the difference is visible in the source.
}
program wsm_classify;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, fpjson, jsonparser
{$IFDEF WSM_WASI}
  , fpwidestring
{$ELSE}
  , cwstring
{$ENDIF}
  , wsm_utf8_locale;

const
  LevelKnown = 'KNOWN';
  LevelUnknown = 'UNKNOWN';

type
  TSubsystemMap = record
    Name: string;
    Categories: string;
  end;

const
  { Categories are separated by `|' because Pascal array-of-string constants
    inside a record constant are awkward and easy to get wrong. }
  Subsystems: array[0..10] of TSubsystemMap = (
    (Name: 'cpu';       Categories: 'cpu'),
    (Name: 'memory';    Categories: 'memory'),
    (Name: 'storage';   Categories: 'storage-controller|storage-device'),
    (Name: 'graphics';  Categories: 'gpu|display'),
    (Name: 'network';   Categories: 'network'),
    (Name: 'audio';     Categories: 'audio'),
    (Name: 'bluetooth'; Categories: 'bluetooth'),
    (Name: 'input';     Categories: 'input'),
    (Name: 'usb';       Categories: 'usb-controller'),
    (Name: 'camera';    Categories: 'camera'),
    (Name: 'other';     Categories: 'other')
  );

function Str(Obj: TJSONObject; const Key: string): string;
begin
  Str := '';
  if Obj.IndexOfName(Key) >= 0 then
    Str := Obj.Get(Key, '');
end;

function JsonEscape(const Value: string): string;
var
  I: LongInt;
  C: Char;
begin
  JsonEscape := '';
  for I := 1 to Length(Value) do
  begin
    C := Value[I];
    case C of
      '"': JsonEscape := JsonEscape + Chr(92) + '"';
      '\': JsonEscape := JsonEscape + Chr(92) + Chr(92);
      #8: JsonEscape := JsonEscape + Chr(92) + 'b';
      #9: JsonEscape := JsonEscape + Chr(92) + 't';
      #10: JsonEscape := JsonEscape + Chr(92) + 'n';
      #12: JsonEscape := JsonEscape + Chr(92) + 'f';
      #13: JsonEscape := JsonEscape + Chr(92) + 'r';
    else
      if Ord(C) < 32 then
        JsonEscape := JsonEscape + Chr(92) + 'u' + IntToHex(Ord(C), 4)
      else
        JsonEscape := JsonEscape + C;
    end;
  end;
end;

{ The collector writes `bound_driver' for built-in drivers that have no module
  symlink. Requiring `module' here would turn every built-in driver into a
  false unknown - the exact mistake this three-state contract prevents. }
function EvidenceStateFor(Device: TJSONObject): string;
var
  Discovery, Status, Bound, Candidate: string;
  Driver: TJSONObject;
begin
  Discovery := Str(Device, 'discovery_status');
  if Discovery = 'not-detected' then
    begin
      EvidenceStateFor := 'not-detected';
      Exit;
    end;
  if Discovery <> 'discovered' then
    begin
      EvidenceStateFor := 'unknown';
      Exit;
    end;

  if Device.IndexOfName('driver') < 0 then
    begin
      EvidenceStateFor := 'unknown';
      Exit;
    end;
  if (Device.Find('driver') = nil) or
     (Device.Find('driver').JSONType <> jtObject) then
    begin
      EvidenceStateFor := 'unknown';
      Exit;
    end;
  Driver := TJSONObject(Device.Find('driver'));

  Status := Str(Driver, 'status');
  Bound := Trim(Str(Driver, 'bound_driver'));
  Candidate := Trim(Str(Driver, 'candidate'));

  if Status = 'bound' then
  begin
    if Bound <> '' then
      begin
        EvidenceStateFor := 'driver-bound-not-tested';
        Exit;
      end;
    begin
      EvidenceStateFor := 'unknown';
      Exit;
    end;
  end;

  if (Status = 'available-only') and (Candidate <> '') then
    begin
      EvidenceStateFor := 'candidate-only';
      Exit;
    end;

  if (Status = 'unknown') or (Status = 'error') then
    begin
      EvidenceStateFor := 'unknown';
      Exit;
    end;
  EvidenceStateFor := 'not-tested';
end;

function HasFailedFunction(Device: TJSONObject): Boolean;
var
  Tests: TJSONArray;
  I: LongInt;
  Item: TJSONObject;
  StatusText: string;
begin
  HasFailedFunction := False;
  if Device.IndexOfName('functional_tests') < 0 then
    Exit;
  if ((Device.Find('functional_tests') = nil) or (Device.Find('functional_tests').JSONType <> jtArray)) then
    Exit;
  Tests := TJSONArray(Device.Find('functional_tests'));
  for I := 0 to Tests.Count - 1 do
  begin
    if ((Tests.Items[I] = nil) or (Tests.Items[I].JSONType <> jtObject)) then
      Continue;
    Item := TJSONObject(Tests.Items[I]);
    { status is the schema enum; result is explanatory prose, not a status. }
    StatusText := Str(Item, 'status');
    if StatusText = 'failed' then
      begin
        HasFailedFunction := True;
        Exit;
      end;
  end;
end;

function CategoryInList(const Category, Allowed: string): Boolean;
var
  Padded: string;
begin
  Padded := '|' + Allowed + '|';
  CategoryInList := Pos('|' + Category + '|', Padded) > 0;
end;

procedure EmitSubsystem(const Name, AllowedCategories: string;
  Devices: TJSONArray; var KnownCount, UnknownCount: LongInt; var First: Boolean);
var
  I: LongInt;
  Device: TJSONObject;
  Level, State, Ids, Observation: string;
  AllGood, AnyFailed: Boolean;
  Count: LongInt;
begin
  AllGood := True;
  AnyFailed := False;
  Ids := '';
  Count := 0;

  for I := 0 to Devices.Count - 1 do
  begin
    if ((Devices.Items[I] = nil) or (Devices.Items[I].JSONType <> jtObject)) then
      Continue;
    Device := TJSONObject(Devices.Items[I]);
    if not CategoryInList(Str(Device, 'category'), AllowedCategories) then
      Continue;

    State := EvidenceStateFor(Device);
    Inc(Count);
    if Ids <> '' then
      Ids := Ids + ',';
    Ids := Ids + '"' + JsonEscape(Str(Device, 'device_id') + '=' + State) + '"';

    if not ((State = 'driver-bound-not-tested') or (State = 'candidate-only')) then
      AllGood := False;
    if HasFailedFunction(Device) then
      AnyFailed := True;
  end;

  if Count = 0 then
  begin
    Level := LevelUnknown;
    Observation := 'no-device-record';
  end
  else
  begin
    Observation := 'device-records-present';
    if AllGood and not AnyFailed then
      Level := LevelKnown
    else
      Level := LevelUnknown;
  end;

  if not First then
    Write(',');
  First := False;
  Write('{"subsystem":"', Name, '","level":"', Level, '"');
  Write(',"observation":"', Observation, '"');
  Write(',"evidence_states":[', Ids, ']}');

  if Level = LevelKnown then
    Inc(KnownCount)
  else
    Inc(UnknownCount);
end;

{ Самотест категорій і структурованого стану functional_tests. }
function RunSelfTest: LongInt;
var
  Fails: LongInt;
  Device: TJSONObject;
  Tests: TJSONArray;
  TestItem: TJSONObject;

  procedure Check(const Cond: Boolean; const What: string);
  begin
    if not Cond then
    begin
      Inc(Fails);
      WriteLn('FAIL ', What);
    end;
  end;

begin
  Fails := 0;
  Check(CategoryInList('a', 'a|b|c'), 'перша категорія знаходиться');
  Check(CategoryInList('b', 'a|b|c'), 'середня категорія знаходиться');
  Check(CategoryInList('c', 'a|b|c'), 'остання категорія знаходиться');
  Check(not CategoryInList('d', 'a|b|c'), 'відсутня категорія не знаходиться');
  Check(not CategoryInList('ab', 'a|b'), 'підрядок не вважається категорією');
  Check(not CategoryInList('a', ''), 'порожній список нічого не містить');
  Check(CategoryInList('одна', 'одна|дві'), 'кириличні категорії працюють');

  Device := TJSONObject.Create;
  Tests := TJSONArray.Create;
  TestItem := TJSONObject.Create;
  TestItem.Add('status', 'failed');
  TestItem.Add('result', 'driver did not initialize');
  Tests.Add(TestItem);
  Device.Add('functional_tests', Tests);
  Check(HasFailedFunction(Device),
    'status=failed is detected when result contains explanatory text');
  Device.Free;

  Device := TJSONObject.Create;
  Tests := TJSONArray.Create;
  TestItem := TJSONObject.Create;
  TestItem.Add('status', 'passed');
  TestItem.Add('result', 'the word failed appears only in this explanation');
  Tests.Add(TestItem);
  Device.Add('functional_tests', Tests);
  Check(not HasFailedFunction(Device),
    'explanatory result text is not mistaken for the status');
  Device.Free;

  WriteLn('wsm_classify selftest: ', Fails, ' збоїв');
  if Fails = 0 then
    WriteLn('усі перевірки пройдено');
  RunSelfTest := Fails;
end;

var
  Text: TStringList;
  {$ifdef WSM_WASI}
  { У WASI-збиранні звіт приходить на stdin, тому читаємо рядок за рядком. }
  Line: string;
  {$endif}
  Parsed: TJSONData;
  Root: TJSONObject;
  Devices: TJSONArray;
  First: Boolean;
  KnownCount, UnknownCount: LongInt;
  I: LongInt;
begin
  {$ifndef WSM_WASI}
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
    Halt(RunSelfTest);
  {$endif}
  Text := TStringList.Create;
  {$ifdef WSM_WASI}
  { WASI-збирання: рівень witness дозволяє fd_read, fd_write і proc_exit, а
    args_get/args_sizes_get відкладає. Тому argv тут не читається взагалі й
    жодного файлу не відкривається: звіт приходить на stdin. Гілка argv,
    навіть недосяжна, лишила б імпорт args_get у модулі. }
  while not EOF(Input) do
  begin
    ReadLn(Input, Line);
    Text.Add(Line);
  end;
  {$else}
  if ParamCount <> 1 then
  begin
    WriteLn(StdErr, 'usage: wsm-classify REPORT.json');
    Halt(2);
  end;

  if not FileExists(ParamStr(1)) then
  begin
    WriteLn(StdErr, 'wsm-classify: cannot read ', ParamStr(1));
    Halt(3);
  end;
  Text.LoadFromFile(ParamStr(1));
  {$endif}

  Parsed := nil;
  Parsed := GetJSON(Text.Text);
  if ((Parsed = nil) or (Parsed.JSONType <> jtObject)) then
  begin
    WriteLn(StdErr, 'wsm-classify: report is not a JSON object');
    Halt(4);
  end;
  Root := TJSONObject(Parsed);

  if Root.IndexOfName('devices') < 0 then
  begin
    WriteLn(StdErr, 'wsm-classify: report has no devices array');
    Halt(4);
  end;
  if ((Root.Find('devices') = nil) or (Root.Find('devices').JSONType <> jtArray)) then
  begin
    WriteLn(StdErr, 'wsm-classify: devices is not an array');
    Halt(4);
  end;
  Devices := TJSONArray(Root.Find('devices'));

  KnownCount := 0;
  UnknownCount := 0;
  First := True;
  Write('{"schema":"wsm-hardware-classification/2","subsystems":[');
  for I := Low(Subsystems) to High(Subsystems) do
    EmitSubsystem(Subsystems[I].Name, Subsystems[I].Categories,
                  Devices, KnownCount, UnknownCount, First);
  Write(']');
  Write(',"counts":{"CERTIFIED":0,"KNOWN":', KnownCount,
        ',"UNKNOWN":', UnknownCount, '}');
  Write(',"note":"Diagnostic summary only. Report v1 has no complete ');
  Write('coverage manifest; functional-test results apply only to their ');
  Write('named capability. This summary does not authorise a plan."');
  WriteLn('}');
  Parsed.Free;
  Text.Free;
end.
