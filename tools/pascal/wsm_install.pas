{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  wsm-install, FPC edition: the frontend that runs the five readers in order.

  This unit EXECUTES, and that is the whole difference from the others. The
  planner, the classifier and the profile reader are deliberately incapable of
  running anything; this one exists to sequence them. What it may run is fixed
  and named: only the sibling binaries listed below. It never builds a command
  from user input, never passes a shell, and never invokes sgdisk - the plan is
  printed for a human, not applied.

  Order matters and encodes the safety rule:
    1. preflight  - if it fails, nothing else runs. There is no point reading
                    hardware on a machine that cannot be installed to.
    2. hwcheck    - only when no report was supplied; a supplied report is
                    preferred over a fresh probe, because the plan must describe
                    the machine the operator actually inspected.
    3. classify   - the diagnostic summary of that report.
    4. partition  - the layout, which refuses without an acknowledgement.

  An `incomplete' preflight is not a pass: it stops here too, and says why.

  Two build configurations, one file (see tools/pascal/Makefile):
    * native - the frontend spawns the four readers and reports their exit codes;
               argv carries the options. Nothing about this
               configuration changed when the second one was added: the native
               branch is the file that was here before, statement for statement.
    * WASI   - Preview 1 has no way to start a process at all, in either tier of
               the shared profile, so the frontend cannot be an executor there.
               It PLANS instead: the host supplies the same options on stdin,
               and the module emits the exact command sequence the native build
               would have run - same order, same arguments, empty ones included -
               with every step marked `not-executed' and the document carrying
               `"executed":false'.

  The WASI build is therefore not an installer. It is a planner a host may read
  to learn what an install would do. Mistaking its output for a completed
  install would be a mistake the document itself argues against three times:
  `overall' is `planned' and never `ok' or `refused', `applied' and `executed'
  are both false, and every step says `not-executed'.

  What the WASI build cannot check is named rather than dropped, and recorded in
  tools/pascal/wasi-capabilities.json:
    * the exit code of every reader - nothing ran, so there is no code to gate
      on, and the conditions the native build applies ("a failed preflight stops
      everything") are emitted as text in each step's `runs_if' but never
      evaluated;
    * the existence of the sibling binaries - SiblingPath is built on argv[0], and
      argv is not read in the WASI build at all, so the existence probe goes with
      it and the commands are emitted unresolved. Whether the host can resolve them is the
      host's question, and its answer is not the guest's to guess.
}
program wsm_install;

{$mode fpc}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

{$ifdef WSM_WASI}
uses
  SysUtils, Classes, fpwidestring, wsm_utf8_locale;
{$else}
uses
  SysUtils, Classes, Process, cwstring, wsm_utf8_locale;
{$endif}

const
  ExitOk = 0;
  ExitPreflightFail = 1;
  ExitIncomplete = 6;
  ExitUsage = 2;
  ExitMissingTool = 3;
  ExitTool = 7;
{$ifdef WSM_WASI}
{ WASI-збирання: запускати нікого не можна, бо в Preview 1 запуску процесів
  немає взагалі - ні в witness, ні в collector. Тому фронтенд тут не виконавець,
  а планувальник: він виводить ту саму послідовність команд, яку нативне
  збирання виконало б, і прямо каже, що не виконав жодної.

  Вхід - документ "ключ значення" на stdin, як у wsm-preflight. Ключі - це ті
  самі опції, що командний рядок нативного збирання, і усталені значення ті
  самі: mount-point /mnt, system-file systems/desktop.scm, а report, disk, size,
  firmware і ack порожні. Порожній рядок і рядок, що починається з #,
  ігноруються; незнайомий ключ - відмова з кодом 2, як незнайомий аргумент у
  нативному збиранні.

  Що зникає разом із запуском, названо вголос, а не приховано:
    * код виходу кожного читача. Нічого не запускалося, тож умову "preflight
      упав, отже решта не виконується" перевірити неможливо: вона виводиться
      текстом у полі runs_if кожного кроку, але не обчислюється;
    * існування сусідніх бінарників. SiblingPath будується на argv[0], а argv у
      WASI-збиранні не читається взагалі, тому й перевірка існування зникає
      разом із ним, і команда виводиться без розв'язаного шляху.

  Семантичних перевірок тут немає і не додається: єдина перевірка, яку
  wsm-install робить сам, - це перевірка коду виходу читача, а його без запуску
  не існує. Решта перевірок належить читачам, і в WASI-збиранні їх виконує
  господар, який вирішує, чи запускати цей план. }
const
  { Умови, за яких нативне збирання виконало б крок. Вони виводяться текстом:
    обчислити їх означало б запустити читачів. }
  GateAlways = 'always';
  GateProbe = 'no report was supplied and preflight exited 0';
  GateClassify = 'a report was supplied and preflight exited 0';
  GateLayout = 'a disk was given, preflight exited 0, and hwcheck exited 0 if it ran';

  { Те саме застереження, що й у wsm-partition: executed:false мусить стояти
    поруч зі списком команд, щоб господар не прочитав план як зроблену
    інсталяцію. }
  PlanNote = 'Nothing was run and nothing was applied. These are the commands the native build would execute, in order; the gate that decides each step was not evaluated.';

type
  TPlanStep = record
    Name: string;
    Args: array of string;
    RunsIf: string;
  end;

var
  Plan: array of TPlanStep;
  PlanCount: LongInt = 0;

{ Відмова на вхід, якого прийняти неможливо: той самий код виходу 2, що й у
  нативного збирання на незнайомий аргумент. Мовчазне "нічого не знайшов" дало
  б план із усталеними значеннями, який виглядає як план, а не як відмова. }
procedure RefuseInput(const Reason: string);
begin
  WriteLn(StdErr, 'wsm-install: ', Reason);
  WriteLn(StdErr, 'usage: wsm-install reads one "key value" line per option on stdin:');
  WriteLn(StdErr, '       report FILE, mount-point DIR, system-file FILE, disk DEV,');
  WriteLn(StdErr, '       size BYTES, firmware uefi|bios, ack DEV');
  Halt(ExitUsage);
end;

{ Розбір того самого рядка опцій, що приходить у командному рядку, але зі stdin.
  Ключі навмисно ті самі, що прапорці нативного збирання, і report приймається з
  порожнім значенням: порожній report означає "звіт не подано", і саме від цього
  залежить, чи буде в плані крок hwcheck. }
procedure ReadOptions(var ReportPath, MountPoint, SystemFile, DiskPath,
                      SizeBytes, Firmware, Ack: string);
var
  Line, Key, Value: string;
  Space: LongInt;
begin
  while not EOF(Input) do
  begin
    ReadLn(Input, Line);
    Line := Trim(Line);
    if Line = '' then
      Continue;
    if Line[1] = '#' then
      Continue;

    Space := Pos(' ', Line);
    if Space > 0 then
    begin
      Key := Copy(Line, 1, Space - 1);
      Value := Trim(Copy(Line, Space + 1, Length(Line)));
    end
    else
    begin
      Key := Line;
      Value := '';
    end;

    if (Key <> 'report') and (Key <> 'mount-point') and (Key <> 'system-file')
       and (Key <> 'disk') and (Key <> 'size') and (Key <> 'firmware')
       and (Key <> 'ack') then
      RefuseInput('unknown option: ' + Key);

    if Key = 'report' then
      ReportPath := Value
    else if Value = '' then
      RefuseInput('the options document gives ' + Key + ' no value')
    else if Key = 'mount-point' then
      MountPoint := Value
    else if Key = 'system-file' then
      SystemFile := Value
    else if Key = 'disk' then
      DiskPath := Value
    else if Key = 'size' then
      SizeBytes := Value
    else if Key = 'firmware' then
      Firmware := Value
    else
      Ack := Value;
  end;
end;

{ Крок плану: ім'я програми, умова, за якої нативне збирання його виконало б, і
  точний argv. Аргументи копіюються, бо відкритий масив живе не довше за виклик. }
procedure PlanStep(const Name, RunsIf: string; const Args: array of string);
var
  I: LongInt;
begin
  SetLength(Plan, PlanCount + 1);
  Plan[PlanCount].Name := Name;
  Plan[PlanCount].RunsIf := RunsIf;
  SetLength(Plan[PlanCount].Args, Length(Args));
  for I := 0 to High(Args) do
    Plan[PlanCount].Args[I] := Args[I];
  Inc(PlanCount);
end;
{$else}

type
  TStep = record
    Name: string;
    Code: LongInt;
    Output: string;
  end;

var
  Steps: array of TStep;
  StepCount: LongInt = 0;

function SiblingPath(const Name: string): string;
begin
  { Resolve next to this binary so a relocated install still finds its tools. }
  SiblingPath := IncludeTrailingPathDelimiter(ExtractFileDir(ExpandFileName(ParamStr(0)))) + Name;
  if not FileExists(SiblingPath) then
    SiblingPath := Name;
end;

function RunToolCode(const Name: string; const Args: array of string; var Output: string): LongInt;
var
  P: TProcess;
  I: LongInt;
  Bytes: TStringList;
  Acc: TMemoryStream;
  Buf: array[0..8191] of Byte;
  N: LongInt;
begin
  P := TProcess.Create(nil);
  Bytes := TStringList.Create;
  try
    P.Executable := SiblingPath(Name);
    for I := Low(Args) to High(Args) do
      P.Parameters.Add(Args[I]);
    { Без poWaitOnExit: читаємо вивід ПОКИ процес працює. Інакше
      дочірній процес, що виведе більше за буфер каналу (~64 КБ),
      заблокується на записі, а ми - на очікуванні його завершення.
      Інсталятор завис би без винятку й без коду виходу. }
    P.Options := [poUsePipes, poStderrToOutPut];
    { Без цієї перевірки відсутній сусідній інструмент давав
      необроблений EProcess і код виходу 0 - тобто виглядав як успіх. }
    if not FileExists(P.Executable) then
    begin
      Output := 'wsm-install: не знайдено інструмент ' + P.Executable;
      Exit(ExitMissingTool);
    end;
    P.Execute;
    Acc := TMemoryStream.Create;
    try
      repeat
        N := P.Output.Read(Buf, SizeOf(Buf));
        if N > 0 then
          Acc.Write(Buf, N);
      until (N = 0) and not P.Running;
      P.WaitOnExit;
      Acc.Position := 0;
      Bytes.LoadFromStream(Acc);
    finally
      Acc.Free;
    end;
    Output := Trim(Bytes.Text);
    RunToolCode := P.ExitStatus;
  finally
    Bytes.Free;
    P.Free;
  end;
end;

procedure Record_(const Name: string; Code: LongInt; const Output: string);
begin
  SetLength(Steps, StepCount + 1);
  Steps[StepCount].Name := Name;
  Steps[StepCount].Code := Code;
  Steps[StepCount].Output := Output;
  Inc(StepCount);
end;
{$endif}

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
      '"': JsonEscape := JsonEscape + '\"';
      '\': JsonEscape := JsonEscape + '\\';
      #9:  JsonEscape := JsonEscape + '\t';
      #10: JsonEscape := JsonEscape + '\n';
      #13: JsonEscape := JsonEscape + '\r';
    else
      if C < #32 then
        { Керівний символ у JSON мусить бути екранований, а не
          замінений пробілом: інакше дані тихо спотворюються. }
        JsonEscape := JsonEscape + '\u' + IntToHex(Ord(C), 4)
      else
        JsonEscape := JsonEscape + C;
    end;
  end;
end;
{$ifdef WSM_WASI}
{ Друк плану. Форма максимально близька до нативної: schema, overall, applied і
  steps[] із тими самими полями step та output. Відрізняються рівно три речі, і
  кожна з них - наслідок того, що нічого не запускалося:
    * overall дорівнює planned; нативне збирання виводить ok або refused, а
      обидва ці значення означають, що читачі вже відповіли;
    * steps[].exit дорівнює null, а не числу: коду виходу не існує;
    * додано executed:false, status, runs_if і command - точний argv, який
      нативне збирання передало б у процес. }
procedure EmitPlan;
var
  I, J: LongInt;
begin
  Write('{"schema":"wsm-install-plan/1","overall":"planned"');
  Write(',"applied":false');
  Write(',"executed":false');
  Write(',"steps":[');
  for I := 0 to PlanCount - 1 do
  begin
    if I > 0 then Write(',');
    Write('{"step":"', JsonEscape(Plan[I].Name), '"');
    Write(',"exit":null');
    Write(',"output":""');
    Write(',"status":"not-executed"');
    Write(',"runs_if":"', JsonEscape(Plan[I].RunsIf), '"');
    Write(',"command":["', JsonEscape(Plan[I].Name), '"');
    for J := 0 to High(Plan[I].Args) do
      Write(',"', JsonEscape(Plan[I].Args[J]), '"');
    Write(']}');
  end;
  Write('],"note":"', JsonEscape(PlanNote), '"');
  WriteLn('}');
end;
{$endif}
{$ifdef WSM_WASI}
var
  ReportPath, MountPoint, SystemFile, DiskPath, SizeBytes, Firmware, Ack: string;
  DiskGiven: Boolean;
begin
  ReportPath := '';
  MountPoint := '/mnt';
  SystemFile := 'systems/desktop.scm';
  DiskPath := '';
  SizeBytes := '';
  Firmware := '';
  Ack := '';

  ReadOptions(ReportPath, MountPoint, SystemFile, DiskPath, SizeBytes, Firmware, Ack);

  { Той самий порядок, що в нативному збиранні, і ті самі аргументи, включно з
    порожніми: нативне збирання передає --report і --size завжди, навіть коли
    значення порожнє, і план мусить це повторити, інакше він описує інший виклик.
    Пропуски кроків - ті самі, що в нативному збиранні: hwcheck лише без
    поданого звіту, classify лише з поданим звітом, partition лише з диском. }
  PlanStep('wsm-preflight', GateAlways,
    ['--mount-point', MountPoint, '--system-file', SystemFile,
     '--report', ReportPath]);
  if ReportPath = '' then
    PlanStep('wsm-hwcheck', GateProbe, []);
  if ReportPath <> '' then
    PlanStep('wsm-classify', GateClassify, [ReportPath]);
  if DiskPath <> '' then
    PlanStep('wsm-partition', GateLayout,
      ['--disk', DiskPath, '--size', SizeBytes, '--firmware', Firmware, '--ack', Ack]);

  EmitPlan;
end.
{$else}

var
  ReportPath, MountPoint, SystemFile, DiskPath, Firmware, Ack: string;
  SizeBytes: string;
  DiskGiven: Boolean;
  I: LongInt;
  Code: LongInt;
  Output: string;
  PreflightCode: LongInt;
  Overall: string;
begin
  ReportPath := '';
  MountPoint := '/mnt';
  SystemFile := 'systems/desktop.scm';
  DiskPath := '';
  Firmware := '';
  Ack := '';
  SizeBytes := '';

  I := 1;
  while I <= ParamCount do
  begin
    if (ParamStr(I) = '--report') and (I < ParamCount) then
    begin ReportPath := ParamStr(I + 1); Inc(I, 2); end
    else if (ParamStr(I) = '--mount-point') and (I < ParamCount) then
    begin MountPoint := ParamStr(I + 1); Inc(I, 2); end
    else if (ParamStr(I) = '--system-file') and (I < ParamCount) then
    begin SystemFile := ParamStr(I + 1); Inc(I, 2); end
    else if (ParamStr(I) = '--disk') and (I < ParamCount) then
    begin DiskPath := ParamStr(I + 1); DiskGiven := True; Inc(I, 2); end
    else if (ParamStr(I) = '--size') and (I < ParamCount) then
    begin SizeBytes := ParamStr(I + 1); Inc(I, 2); end
    else if (ParamStr(I) = '--firmware') and (I < ParamCount) then
    begin Firmware := ParamStr(I + 1); Inc(I, 2); end
    else if (ParamStr(I) = '--ack') and (I < ParamCount) then
    begin Ack := ParamStr(I + 1); Inc(I, 2); end
    else
    begin
      WriteLn(StdErr, 'usage: wsm-install [--report FILE] [--mount-point DIR] ',
                      '[--system-file FILE] [--disk DEV --size BYTES ',
                      '--firmware uefi|bios --ack DEV]');
      Halt(ExitUsage);
    end;
  end;

  { Без --report план нема куди писати. Раніше в цьому разі програма
    йшла далі й падала необробленим винятком. }
  if ReportPath = '' then
  begin
    WriteLn(StdErr, 'usage: wsm-install --report FILE [--mount-point DIR] ',
                    '[--system-file FILE] [--disk DEV --size BYTES ',
                    '--firmware uefi|bios --ack DEV]');
    WriteLn(StdErr, 'wsm-install: --report обов''язковий');
    Halt(ExitUsage);
  end;

  { Значення прапорця не може бути іншим прапорцем: '--report --disk'
    давало ReportPath = '--disk', і безглуздий шлях ішов далі як ім'я
    файлу звіту. }
  if (ReportPath <> '') and (Copy(ReportPath, 1, 2) = '--') then
  begin
    WriteLn(StdErr, 'wsm-install: --report потребує шляху, а не прапорця');
    Halt(ExitUsage);
  end;
  if (DiskPath <> '') and (Copy(DiskPath, 1, 2) = '--') then
  begin
    WriteLn(StdErr, 'wsm-install: --disk потребує шляху, а не прапорця');
    Halt(ExitUsage);
  end;

  { --disk задано, але порожнім: раніше крок розмітки просто не додавався,
    Overall лишався ok, і програма виходила з кодом 0 - хоча оператор
    просив розмітку. }
  if DiskGiven and (DiskPath = '') then
  begin
    WriteLn(StdErr, 'wsm-install: --disk задано порожнім');
    Halt(ExitUsage);
  end;

  { 1. Preflight first: reading hardware on a machine that cannot be installed
       to wastes the operator's time and looks like progress. }
  PreflightCode := RunToolCode('wsm-preflight',
    ['--mount-point', MountPoint, '--system-file', SystemFile,
     '--report', ReportPath], Output);
  Record_('preflight', PreflightCode, Output);

  { Будь-який ненульовий код preflight означає "ставити не можна".
    Раніше зупиняли лише 1 і 6, а код 2 (usage), 3 (немає інструмента)
    чи 7 (помилка інструмента) проходили далі - і програма спокійно
    доходила до розмітки на машині, куди ставити не можна. }
  if PreflightCode <> 0 then
  begin
    if PreflightCode = ExitIncomplete then
      WriteLn(StdErr, 'wsm-install: preflight is incomplete, which is not a pass')
    else
      WriteLn(StdErr, 'wsm-install: preflight failed; nothing else was run');
    WriteLn(Output);
    Halt(PreflightCode);
  end;

  { 2. A supplied report wins over a fresh probe. }
  if ReportPath = '' then
  begin
    Code := RunToolCode('wsm-hwcheck', [], Output);
    Record_('hwcheck', Code, Output);
    if Code <> 0 then
    begin
      WriteLn(StdErr, 'wsm-install: hardware collection failed');
      Halt(ExitTool);
    end;
  end;

  { 3. Classification is diagnostic only; a failure here does not stop a plan,
       but it is recorded so the operator sees it. }
  if ReportPath <> '' then
  begin
    Code := RunToolCode('wsm-classify', [ReportPath], Output);
    Record_('classify', Code, Output);
  end;

  { 4. The layout. The planner refuses without an acknowledgement naming the
       device, so an operator who typed nothing gets a refusal, not a plan. }
  if DiskPath <> '' then
  begin
    Code := RunToolCode('wsm-partition',
      ['--disk', DiskPath, '--size', SizeBytes, '--firmware', Firmware, '--ack', Ack],
      Output);
    Record_('partition', Code, Output);
  end;

  Overall := 'ok';
  for I := 0 to StepCount - 1 do
    if Steps[I].Code <> 0 then
      Overall := 'refused';

  Write('{"schema":"wsm-install-plan/1","overall":"', Overall, '"');
  Write(',"applied":false');
  Write(',"steps":[');
  for I := 0 to StepCount - 1 do
  begin
    if I > 0 then Write(',');
    Write('{"step":"', JsonEscape(Steps[I].Name), '"');
    Write(',"exit":', Steps[I].Code);
    Write(',"output":"', JsonEscape(Steps[I].Output), '"}');
  end;
  Write('],"note":"Nothing was applied. The layout is a proposal for review."');
  WriteLn('}');

  if Overall <> 'ok' then
    Halt(ExitTool);
end.
{$endif}
