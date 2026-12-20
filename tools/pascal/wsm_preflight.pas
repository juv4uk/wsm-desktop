{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  wsm-preflight, FPC edition: can this machine install WSM, before anything is
  touched.

  Criteria are the same set the Python preflight reports, in the same spirit:
  every one of them is a reason the install would fail *after* it started
  writing, which is the worst possible moment to discover it.

  The verdict rule is the part worth copying exactly:

      any `fail'        -> fail
      else any `not-run' -> incomplete
      else               -> pass

  `incomplete' is not a pass. A check that did not run proves nothing, and a
  frontend that renders it green would be lying about the one thing it exists
  to report.

  It reads only: PATH, /proc/mounts, /proc/cpuinfo and file existence. It never
  writes and never executes anything.

  Two build configurations, one file (see tools/pascal/Makefile):
    * native - PATH comes from the process environment, the uid from geteuid,
               and /proc/mounts and /proc/cpuinfo are read directly;
    * WASI   - Preview 1 has no environment, no access(2), no geteuid(2) and no
               /proc, so the host supplies those four facts on stdin and the
               module reads nothing else. Executability is not checked there at
               all, because WASI has no permission bits to check.
  The guard is the explicit define WSM_WASI, not a compiler-supplied symbol, so
  the native build is unaffected and the difference is visible in the source.
}
program wsm_preflight;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, Classes, BaseUnix;

type
  TCriterion = record
    Id: string;
    Status: string;
    Detail: string;
  end;
{$ifdef WSM_WASI}
  { Факти про машину, як╕ нативне збирання бере з середовища, з обл╕кових
    даних процесу й з /proc. У WASI ╖х пода╓ хост одним документом на stdin:
    ╕ншого способу д╕знатися про машину в Preview 1 нема╓. }
  THostFacts = record
    Path: string;
    PathGiven: Boolean;
    Uid: Integer;
    UidGiven: Boolean;
    Mounts: string;
    MountsGiven: Boolean;
    CpuFlags: string;
    CpuFlagsGiven: Boolean;
    MountPoint: string;
    SystemFile: string;
    ReportPath: string;
  end;
{$endif}

const
  Schema = 'wsm-preflight/1';
{$ifdef WSM_WASI}
const
  { Розд╕льник ц╕лей монтування. Тип string, а не Char, щоб скр╕зь лишалася
    конкатенац╕я рядк╕в ╕ не було жодного неявного перетворення Char -> string.
    Новий рядок не може з'явитися в ц╕л╕: /proc/mounts екрану╓ його як \012. }
  MountSeparator: string = #10;

var
  Facts: THostFacts;
{$endif}

var
  Criteria: array of TCriterion;
  Count: Integer = 0;

procedure Add(const Id, Status, Detail: string);
begin
  SetLength(Criteria, Count + 1);
  Criteria[Count].Id := Id;
  Criteria[Count].Status := Status;
  Criteria[Count].Detail := Detail;
  Inc(Count);
end;

function JsonEscape(const Value: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := '';
  for I := 1 to Length(Value) do
  begin
    C := Value[I];
    case C of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      #9:  Result := Result + '\t';
      #10: Result := Result + '\n';
      #13: Result := Result + '\r';
    else
      if C < #32 then
        Result := Result + ' '
      else
        Result := Result + C;
    end;
  end;
end;

{$ifdef WSM_WASI}
{ WASI-збирання: PATH приходить в╕д хоста (Facts.Path), а не з╕ середовища, бо
  environ_get/environ_sizes_get заборонен╕ ╕ в collector, ╕ в witness.
  Перев╕ря╓ться лише ╕снування файлу: у WASI нема╓ б╕т╕в прав, тому "файл ╓" не
  означа╓ "файл виконуваний", ╕ access(2) тут н╕чим не зам╕нити. }
function Which(const Program_: string): string;
var
  SearchPath, Item, Rest, Candidate: string;
begin
  Result := '';
  if Program_ = '' then
    Exit;
  if Program_[1] = '/' then
  begin
    if FileExists(Program_) then
      Result := Program_;
    Exit;
  end;

  SearchPath := Facts.Path;
  Rest := SearchPath;
  while Rest <> '' do
  begin
    if Pos(':', Rest) > 0 then
    begin
      Item := Copy(Rest, 1, Pos(':', Rest) - 1);
      Rest := Copy(Rest, Pos(':', Rest) + 1, Length(Rest));
    end
    else
    begin
      Item := Rest;
      Rest := '';
    end;
    if Item = '' then
      Continue;
    Candidate := IncludeTrailingPathDelimiter(Item) + Program_;
    if FileExists(Candidate) then
    begin
      Result := Candidate;
      Exit;
    end;
  end;
end;
{$else}
{ A bare name is found on PATH; an absolute path is checked directly. The
  install plan calls absolute paths inside the image, so both forms matter. }
function Which(const Program_: string): string;
var
  SearchPath, Item: string;
  Rest: string;
  Candidate: string;
  Info: TSearchRec;
begin
  Result := '';
  if (Program_ = '') then
    Exit;
  if Program_[1] = '/' then
  begin
    if FileExists(Program_) and (FpAccess(Program_, X_OK) = 0) then
      Result := Program_;
    Exit;
  end;

  SearchPath := GetEnvironmentVariable('PATH');
  Rest := SearchPath;
  while Rest <> '' do
  begin
    if Pos(':', Rest) > 0 then
    begin
      Item := Copy(Rest, 1, Pos(':', Rest) - 1);
      Rest := Copy(Rest, Pos(':', Rest) + 1, Length(Rest));
    end
    else
    begin
      Item := Rest;
      Rest := '';
    end;
    if Item = '' then
      Continue;
    Candidate := IncludeTrailingPathDelimiter(Item) + Program_;
    if FileExists(Candidate) and (FpAccess(Candidate, X_OK) = 0) then
    begin
      Result := Candidate;
      Exit;
    end;
  end;
  { Silence the unused-variable warning without changing behaviour. }
  Info.Name := '';
end;
{$endif}

procedure CheckTool(const Id, Program_, Package: string);
begin
  if Which(Program_) = '' then
    Add(Id, 'fail', Program_ + ' (' + Package + ' missing) - the install cannot proceed')
  else
    Add(Id, 'pass', Program_ + ' is available');
end;

{$ifdef WSM_WASI}
{ WASI-збирання: /proc/mounts у гостя не ╕сну╓, тому таблицю монтувань пода╓
  хост - по одн╕й ц╕л╕ на рядок, у Facts.Mounts через #10. Пор╕вню╓ться ц╕лий
  рядок, а не п╕дрядок: ц╕ль /mnt не мусить зб╕гатися з /mnt/data. Порожн╕й Path
  не може бути точкою монтування; порожню таблицю ReadFacts не прийма╓ взагал╕,
  бо без не╖ ця перев╕рка н╕чого не варта. }
function IsMountPoint(const Path: string): Boolean;
var
  Rest, Line: string;
begin
  Result := False;
  if Path = '' then
    Exit;
  Rest := Facts.Mounts;
  while Rest <> '' do
  begin
    if Pos(MountSeparator, Rest) > 0 then
    begin
      Line := Copy(Rest, 1, Pos(MountSeparator, Rest) - 1);
      Rest := Copy(Rest, Pos(MountSeparator, Rest) + 1, Length(Rest));
    end
    else
    begin
      Line := Rest;
      Rest := '';
    end;
    if Line = Path then
      Exit(True);
  end;
end;
{$else}
function IsMountPoint(const Path: string): Boolean;
var
  Mounts: TStringList;
  I: Integer;
  Line, Target: string;
begin
  Result := False;
  Mounts := TStringList.Create;
  try
    try
      Mounts.LoadFromFile('/proc/mounts');
    except
      Exit;
    end;
    for I := 0 to Mounts.Count - 1 do
    begin
      Line := Mounts[I];
      { /proc/mounts: device target fstype options dump pass }
      if Pos(' ', Line) = 0 then
        Continue;
      Line := Trim(Copy(Line, Pos(' ', Line) + 1, Length(Line)));
      if Pos(' ', Line) = 0 then
        Continue;
      Target := Copy(Line, 1, Pos(' ', Line) - 1);
      if Target = Path then
        Exit(True);
    end;
  finally
    Mounts.Free;
  end;
end;
{$endif}

procedure CheckMountPoint(const Path: string);
begin
  { An already-used mount point hides the new system under an old one. }
  if not DirectoryExists(Path) then
    Add('mount-point', 'fail', Path + ' does not exist')
  else if IsMountPoint(Path) then
    Add('mount-point', 'fail',
        Path + ' is already a mount point; the new system would hide under it')
  else
    Add('mount-point', 'pass', Path + ' is an ordinary directory');
end;

procedure CheckSystemFile(const Path: string);
begin
  if not FileExists(Path) then
    Add('system-file', 'fail', Path + ' does not exist; there is nothing to install')
  else
    Add('system-file', 'pass', Path + ' is present');
end;

procedure CheckReport(const Path: string);
begin
  if Path = '' then
    Add('report', 'not-run',
        'no hardware report was supplied; the plan is not tied to this machine')
  else if not FileExists(Path) then
    Add('report', 'fail', Path + ' was supplied but does not exist')
  else
    Add('report', 'pass', Path + ' is present');
end;

{$ifdef WSM_WASI}
{ WASI-збирання: /proc/cpuinfo у гостя не ╕сну╓, тому рядок flags пода╓ хост.
  Тест той самий грубий, що й у нативному збиранн╕: шука╓мо lm у рядку flags.
  Хост, який рядка не подав, лиша╓ перев╕рку невиконаною, а не вигаду╓ в╕дпов╕дь. }
procedure CheckIsa;
begin
  if not Facts.CpuFlagsGiven then
  begin
    Add('isa', 'not-run',
        'the host reported no cpuinfo flags; the instruction set is unverified');
    Exit;
  end;
  if Pos('lm', Facts.CpuFlags) > 0 then
    Add('isa', 'pass', 'x86_64 long mode is reported by the host cpuinfo flags')
  else
    Add('isa', 'not-run',
        'no long-mode flag was found; this reader does not decide 32-bit support');
end;
{$else}
procedure CheckIsa;
var
  CpuInfo: TStringList;
  I: Integer;
  Line: string;
begin
  CpuInfo := TStringList.Create;
  try
    try
      CpuInfo.LoadFromFile('/proc/cpuinfo');
    except
      Add('isa', 'not-run', '/proc/cpuinfo is not readable; the instruction set is unverified');
      Exit;
    end;
    for I := 0 to CpuInfo.Count - 1 do
    begin
      Line := CpuInfo[I];
      if (Pos('lm', Line) > 0) and (Pos('flags', Line) > 0) then
      begin
        Add('isa', 'pass', 'x86_64 long mode is reported by /proc/cpuinfo');
        Exit;
      end;
    end;
    Add('isa', 'not-run',
        'no long-mode flag was found; this reader does not decide 32-bit support');
  finally
    CpuInfo.Free;
  end;
end;
{$endif}

{$ifdef WSM_WASI}
{ В╕дмова на нечитабельний вх╕д: той самий код виходу 2, що й у нативного
  збирання на незнайомий аргумент. Мовчазне "н╕чого не знайшов" тут було б
  г╕ршим за в╕дмову: неповний документ да╓ хибний "pass", а не "not-run". }
procedure RefuseInput(const Reason: string);
begin
  WriteLn(StdErr, 'wsm-preflight: ', Reason);
  WriteLn(StdErr, 'usage: wsm-preflight reads host facts on stdin, one "key value"');
  WriteLn(StdErr, '       line each: path LIST, uid N, mount TARGET, [cpu-flags');
  WriteLn(StdErr, '       FLAGS], [mount-point DIR], [system-file FILE], [report FILE]');
  Halt(2);
end;

{ Документ на stdin: один рядок "ключ значення" на факт. Обов'язков╕ три, без
  яких нативне збирання не працю╓ н╕коли: path (каталоги через двокрапку), uid
  (десяткове число) ╕ mount (ц╕ль точки монтування, рядк╕в може бути к╕лька).
  Обов'язков╕сть mount - св╕дома: нативне збирання на нечитних /proc/mounts
  в╕дпов╕да╓ "звичайний каталог", ╕ саме цю повед╕нку не варто в╕дтворювати.
  Необов'язков╕: cpu-flags (рядок flags з /proc/cpuinfo), mount-point,
  system-file ╕ report; перш╕ два мають т╕ сам╕ устален╕ значення, що й у
  нативному збиранн╕. Порожн╕й рядок ╕ рядок, що почина╓ться з #, ╕гноруються.
  Незнайомий ключ або порожн╓ значення - в╕дмова, а не здогад. }
procedure ReadFacts;
var
  Line, Key, Value: string;
  Space, Uid: Integer;
begin
  Facts.Path := '';
  Facts.PathGiven := False;
  Facts.Uid := -1;
  Facts.UidGiven := False;
  Facts.Mounts := '';
  Facts.MountsGiven := False;
  Facts.CpuFlags := '';
  Facts.CpuFlagsGiven := False;
  Facts.MountPoint := '';
  Facts.SystemFile := '';
  Facts.ReportPath := '';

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

    if (Key <> 'path') and (Key <> 'uid') and (Key <> 'mount')
       and (Key <> 'cpu-flags') and (Key <> 'mount-point')
       and (Key <> 'system-file') and (Key <> 'report') then
      RefuseInput('unknown host fact: ' + Key);

    if Key = 'report' then
      Facts.ReportPath := Value
    else if Value = '' then
      RefuseInput('the host facts document gives ' + Key + ' no value')
    else if Key = 'path' then
    begin
      Facts.Path := Value;
      Facts.PathGiven := True;
    end
    else if Key = 'uid' then
    begin
      Uid := StrToIntDef(Value, -1);
      if Uid < 0 then
        RefuseInput('uid is not a decimal number: ' + Value);
      Facts.Uid := Uid;
      Facts.UidGiven := True;
    end
    else if Key = 'mount' then
    begin
      Facts.Mounts := Facts.Mounts + Value + MountSeparator;
      Facts.MountsGiven := True;
    end
    else if Key = 'cpu-flags' then
    begin
      Facts.CpuFlags := Value;
      Facts.CpuFlagsGiven := True;
    end
    else if Key = 'mount-point' then
      Facts.MountPoint := Value
    else
      Facts.SystemFile := Value;
  end;

  if not Facts.PathGiven then
    RefuseInput('no path line; the tool search cannot be reproduced');
  if not Facts.UidGiven then
    RefuseInput('no uid line; root-ness cannot be established');
  if not Facts.MountsGiven then
    RefuseInput('no mount line; an existing mount point cannot be ruled out');
end;
{$endif}

{$ifdef WSM_WASI}
{$ifdef WSM_SELFTEST}
{ Самотест чистих функц╕й WASI-збирання: IsMountPoint бере таблицю монтувань ╕з
  Facts, CheckIsa - рядок flags зв╕дти ж, тож жодного диска й жодно╖ мереж╕.
  Збира╓ться лише ц╕ллю wsm-preflight-selftest (див. tools/pascal/Makefile),
  яка переда╓ -dWSM_WASI -dWSM_SELFTEST. У жодному з двох збирань, що ╖х
  опису╓ wasi-capabilities.json, цих рядк╕в нема╓: WSM_SELFTEST не визнача╓
  н╕ нативне збирання, н╕ WASI-збирання. }
function RunSelfTest: LongInt;
var
  Fails: LongInt;

  procedure Check(const Cond: Boolean; const What: string);
  begin
    if not Cond then
    begin
      Inc(Fails);
      WriteLn('FAIL ', What);
    end;
  end;

  { Статус останнього доданого критер╕ю - так само, як його побачить зв╕т. }
  function LastStatus: string;
  begin
    if Count = 0 then
      Result := ''
    else
      Result := Criteria[Count - 1].Status;
  end;

begin
  Fails := 0;

  { IsMountPoint: зб╕га╓ться ц╕лий рядок, а не п╕дрядок; порожн╕й шлях не ╓
    точкою монтування; порожня таблиця не м╕стить н╕чого. }
  Facts.Mounts := '';
  Check(not IsMountPoint('/'), 'порожня таблиця монтувань не ма╓ точок монтування');

  Facts.Mounts := '/' + MountSeparator;
  Check(IsMountPoint('/'), '╓дина ц╕ль у таблиц╕ знаходиться');
  Check(not IsMountPoint('/mnt'), 'ц╕л╕, яко╖ нема╓ в таблиц╕, не знайдено');

  Facts.Mounts := '/mnt/data' + MountSeparator;
  Check(IsMountPoint('/mnt/data'), 'ц╕ль ╕з п╕дкаталогом знаходиться');
  Check(not IsMountPoint('/mnt'), 'преф╕кс не вважа╓ться точкою монтування');

  Facts.Mounts := '/' + MountSeparator + '/mnt' + MountSeparator
    + '/home' + MountSeparator;
  Check(IsMountPoint('/'), 'перша ц╕ль таблиц╕ знаходиться');
  Check(IsMountPoint('/mnt'), 'середня ц╕ль таблиц╕ знаходиться');
  Check(IsMountPoint('/home'), 'остання ц╕ль таблиц╕ знаходиться');
  Check(not IsMountPoint(''), 'порожн╕й шлях не ╓ точкою монтування');
  Check(not IsMountPoint('/home/'), 'косу риску в к╕нц╕ не зр╕зано, точного зб╕гу нема╓');

  { CheckIsa: без рядка flags перев╕рка лиша╓ться not-run, з lm - pass, без lm -
    теж not-run: 32-б╕тну п╕дтримку цей читач не вир╕шу╓. }
  Count := 0;
  Facts.CpuFlags := '';
  Facts.CpuFlagsGiven := False;
  CheckIsa;
  Check(LastStatus = 'not-run', 'без рядка flags перев╕рка isa лиша╓ться not-run');

  Count := 0;
  Facts.CpuFlags := 'fpu lm sse2';
  Facts.CpuFlagsGiven := True;
  CheckIsa;
  Check(LastStatus = 'pass', 'lm у рядку flags да╓ pass');

  Count := 0;
  Facts.CpuFlags := 'fpu sse2';
  Facts.CpuFlagsGiven := True;
  CheckIsa;
  Check(LastStatus = 'not-run', 'без lm перев╕рка isa лиша╓ться not-run');

  WriteLn('wsm_preflight selftest: ', Fails, ' збо╖в');
  Result := Fails;
end;
{$endif}
{$endif}

var
  MountPoint, SystemFile, ReportPath: string;
  I: Integer;
  Overall: string;
  AnyFail, AnyNotRun: Boolean;
begin
  {$ifdef WSM_SELFTEST}
  { Самотест не ма╓ жодного в╕дношення до машини: в╕н не чита╓ н╕ stdin, н╕
    /proc, тому сто╖ть перед ReadFacts. Цього рядка нема╓ н╕ в нативному, н╕ в
    WASI-збиранн╕: WSM_SELFTEST визнача╓ лише ц╕ль wsm-preflight-selftest. }
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
    Halt(RunSelfTest);
  {$endif}
  MountPoint := '/mnt';
  SystemFile := 'systems/desktop.scm';
  ReportPath := '';

  {$ifdef WSM_WASI}
  { Вх╕д WASI-збирання - завжди stdin, а argv не чита╓ться взагал╕: г╕лка,
    нав╕ть недосяжна, лишила б ╕мпорт args_get у модул╕, а в╕н заборонений в
    обох р╕внях. Той самий документ несе ╕ факти про машину, ╕ опц╕╖, тому
    в╕дмова на незнайомий ключ - це та сама в╕дмова, що й на незнайомий
    аргумент командного рядка в нативному збиранн╕: код виходу 2. }
  ReadFacts;
  if Facts.MountPoint <> '' then
    MountPoint := Facts.MountPoint;
  if Facts.SystemFile <> '' then
    SystemFile := Facts.SystemFile;
  ReportPath := Facts.ReportPath;
  {$else}
  I := 1;
  while I <= ParamCount do
  begin
    if (ParamStr(I) = '--mount-point') and (I < ParamCount) then
    begin
      MountPoint := ParamStr(I + 1); Inc(I, 2);
    end
    else if (ParamStr(I) = '--system-file') and (I < ParamCount) then
    begin
      SystemFile := ParamStr(I + 1); Inc(I, 2);
    end
    else if (ParamStr(I) = '--report') and (I < ParamCount) then
    begin
      ReportPath := ParamStr(I + 1); Inc(I, 2);
    end
    else
    begin
      WriteLn(StdErr, 'usage: wsm-preflight [--mount-point DIR] [--system-file FILE] [--report FILE]');
      Halt(2);
    end;
  end;
  {$endif}

  CheckTool('tools', 'sgdisk', 'gptfdisk');
  CheckTool('guix', 'guix', 'guix');

  {$ifdef WSM_WASI}
  { uid стверджу╓ хост: у гостя нема╓ н╕ обл╕кових даних, н╕ geteuid(2), тож
    "я root" тут - перев╕рене твердження хоста, а не вим╕р гостя. }
  if Facts.Uid <> 0 then
    Add('root', 'fail', 'not running as root; formatting and mounting will fail')
  else
    Add('root', 'pass', 'running as root');
  {$else}
  if FpGeteuid <> 0 then
    Add('root', 'fail', 'not running as root; formatting and mounting will fail')
  else
    Add('root', 'pass', 'running as root');
  {$endif}

  CheckMountPoint(MountPoint);
  CheckSystemFile(SystemFile);
  CheckReport(ReportPath);
  CheckIsa;

  AnyFail := False;
  AnyNotRun := False;
  for I := 0 to Count - 1 do
  begin
    if Criteria[I].Status = 'fail' then AnyFail := True;
    if Criteria[I].Status = 'not-run' then AnyNotRun := True;
  end;

  if AnyFail then
    Overall := 'fail'
  else if AnyNotRun then
    Overall := 'incomplete'
  else
    Overall := 'pass';

  Write('{"schema":"', Schema, '","overall":"', Overall, '","criteria":[');
  for I := 0 to Count - 1 do
  begin
    if I > 0 then Write(',');
    Write('{"id":"', JsonEscape(Criteria[I].Id), '"');
    Write(',"status":"', JsonEscape(Criteria[I].Status), '"');
    Write(',"detail":"', JsonEscape(Criteria[I].Detail), '"}');
  end;
  Write('],"note":"incomplete is not a pass: a check that did not run proves nothing"');
  WriteLn('}');

  if Overall = 'fail' then
    Halt(1)
  else if Overall = 'incomplete' then
    Halt(6);
end.
