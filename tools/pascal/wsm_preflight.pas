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

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, BaseUnix, cwstring;

type
  TCriterion = record
    Id: string;
    Status: string;
    Detail: string;
  end;
{$ifdef WSM_WASI}
  { Факти про машину, які нативне збирання бере з середовища, з облікових
    даних процесу й з /proc. У WASI їх подає хост одним документом на stdin:
    іншого способу дізнатися про машину в Preview 1 немає. }
  THostFacts = record
    Path: string;
    PathGiven: Boolean;
    Uid: LongInt;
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
  { Роздільник цілей монтування. Тип string, а не Char, щоб скрізь лишалася
    конкатенація рядків і не було жодного неявного перетворення Char -> string.
    Новий рядок не може з'явитися в цілі: /proc/mounts екранує його як \012. }
  MountSeparator: string = #10;

var
  Facts: THostFacts;
{$endif}

var
  Criteria: array of TCriterion;
  Count: LongInt = 0;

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
  I: LongInt;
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
{ WASI-збирання: PATH приходить від хоста (Facts.Path), а не зі середовища, бо
  environ_get/environ_sizes_get заборонені і в collector, і в witness.
  Перевіряється лише існування файлу: у WASI немає бітів прав, тому "файл є" не
  означає "файл виконуваний", і access(2) тут нічим не замінити. }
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
{ WASI-збирання: /proc/mounts у гостя не існує, тому таблицю монтувань подає
  хост - по одній цілі на рядок, у Facts.Mounts через #10. Порівнюється цілий
  рядок, а не підрядок: ціль /mnt не мусить збігатися з /mnt/data. Порожній Path
  не може бути точкою монтування; порожню таблицю ReadFacts не приймає взагалі,
  бо без неї ця перевірка нічого не варта. }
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
  I: LongInt;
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
{ WASI-збирання: /proc/cpuinfo у гостя не існує, тому рядок flags подає хост.
  Тест той самий грубий, що й у нативному збиранні: шукаємо lm у рядку flags.
  Хост, який рядка не подав, лишає перевірку невиконаною, а не вигадує відповідь. }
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
  I: LongInt;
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
{ Відмова на нечитабельний вхід: той самий код виходу 2, що й у нативного
  збирання на незнайомий аргумент. Мовчазне "нічого не знайшов" тут було б
  гіршим за відмову: неповний документ дає хибний "pass", а не "not-run". }
procedure RefuseInput(const Reason: string);
begin
  WriteLn(StdErr, 'wsm-preflight: ', Reason);
  WriteLn(StdErr, 'usage: wsm-preflight reads host facts on stdin, one "key value"');
  WriteLn(StdErr, '       line each: path LIST, uid N, mount TARGET, [cpu-flags');
  WriteLn(StdErr, '       FLAGS], [mount-point DIR], [system-file FILE], [report FILE]');
  Halt(2);
end;

{ Документ на stdin: один рядок "ключ значення" на факт. Обов'язкові три, без
  яких нативне збирання не працює ніколи: path (каталоги через двокрапку), uid
  (десяткове число) і mount (ціль точки монтування, рядків може бути кілька).
  Обов'язковість mount - свідома: нативне збирання на нечитних /proc/mounts
  відповідає "звичайний каталог", і саме цю поведінку не варто відтворювати.
  Необов'язкові: cpu-flags (рядок flags з /proc/cpuinfo), mount-point,
  system-file і report; перші два мають ті самі усталені значення, що й у
  нативному збиранні. Порожній рядок і рядок, що починається з #, ігноруються.
  Незнайомий ключ або порожнє значення - відмова, а не здогад. }
procedure ReadFacts;
var
  Line, Key, Value: string;
  Space, Uid: LongInt;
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
{ Самотест чистих функцій WASI-збирання: IsMountPoint бере таблицю монтувань із
  Facts, CheckIsa - рядок flags звідти ж, тож жодного диска й жодної мережі.
  Збирається лише ціллю wsm-preflight-selftest (див. tools/pascal/Makefile),
  яка передає -dWSM_WASI -dWSM_SELFTEST. У жодному з двох збирань, що їх
  описує wasi-capabilities.json, цих рядків немає: WSM_SELFTEST не визначає
  ні нативне збирання, ні WASI-збирання. }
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

  { Статус останнього доданого критерію - так само, як його побачить звіт. }
  function LastStatus: string;
  begin
    if Count = 0 then
      Result := ''
    else
      Result := Criteria[Count - 1].Status;
  end;

begin
  Fails := 0;

  { IsMountPoint: збігається цілий рядок, а не підрядок; порожній шлях не є
    точкою монтування; порожня таблиця не містить нічого. }
  Facts.Mounts := '';
  Check(not IsMountPoint('/'), 'порожня таблиця монтувань не має точок монтування');

  Facts.Mounts := '/' + MountSeparator;
  Check(IsMountPoint('/'), 'єдина ціль у таблиці знаходиться');
  Check(not IsMountPoint('/mnt'), 'цілі, якої немає в таблиці, не знайдено');

  Facts.Mounts := '/mnt/data' + MountSeparator;
  Check(IsMountPoint('/mnt/data'), 'ціль із підкаталогом знаходиться');
  Check(not IsMountPoint('/mnt'), 'префікс не вважається точкою монтування');

  Facts.Mounts := '/' + MountSeparator + '/mnt' + MountSeparator
    + '/home' + MountSeparator;
  Check(IsMountPoint('/'), 'перша ціль таблиці знаходиться');
  Check(IsMountPoint('/mnt'), 'середня ціль таблиці знаходиться');
  Check(IsMountPoint('/home'), 'остання ціль таблиці знаходиться');
  Check(not IsMountPoint(''), 'порожній шлях не є точкою монтування');
  Check(not IsMountPoint('/home/'), 'косу риску в кінці не зрізано, точного збігу немає');

  { CheckIsa: без рядка flags перевірка лишається not-run, з lm - pass, без lm -
    теж not-run: 32-бітну підтримку цей читач не вирішує. }
  Count := 0;
  Facts.CpuFlags := '';
  Facts.CpuFlagsGiven := False;
  CheckIsa;
  Check(LastStatus = 'not-run', 'без рядка flags перевірка isa лишається not-run');

  Count := 0;
  Facts.CpuFlags := 'fpu lm sse2';
  Facts.CpuFlagsGiven := True;
  CheckIsa;
  Check(LastStatus = 'pass', 'lm у рядку flags дає pass');

  Count := 0;
  Facts.CpuFlags := 'fpu sse2';
  Facts.CpuFlagsGiven := True;
  CheckIsa;
  Check(LastStatus = 'not-run', 'без lm перевірка isa лишається not-run');

  WriteLn('wsm_preflight selftest: ', Fails, ' збоїв');
  Result := Fails;
end;
{$endif}
{$endif}

var
  MountPoint, SystemFile, ReportPath: string;
  I: LongInt;
  Overall: string;
  AnyFail, AnyNotRun: Boolean;
begin
  {$ifdef WSM_SELFTEST}
  { Самотест не має жодного відношення до машини: він не читає ні stdin, ні
    /proc, тому стоїть перед ReadFacts. Цього рядка немає ні в нативному, ні в
    WASI-збиранні: WSM_SELFTEST визначає лише ціль wsm-preflight-selftest. }
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
    Halt(RunSelfTest);
  {$endif}
  MountPoint := '/mnt';
  SystemFile := 'systems/desktop.scm';
  ReportPath := '';

  {$ifdef WSM_WASI}
  { Вхід WASI-збирання - завжди stdin, а argv не читається взагалі: гілка,
    навіть недосяжна, лишила б імпорт args_get у модулі, а він заборонений в
    обох рівнях. Той самий документ несе і факти про машину, і опції, тому
    відмова на незнайомий ключ - це та сама відмова, що й на незнайомий
    аргумент командного рядка в нативному збиранні: код виходу 2. }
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
  { uid стверджує хост: у гостя немає ні облікових даних, ні geteuid(2), тож
    "я root" тут - перевірене твердження хоста, а не вимір гостя. }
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
