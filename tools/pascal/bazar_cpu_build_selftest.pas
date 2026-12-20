{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Самотест bazar_cpu_build: виб╕р проф╕лю -Cp/-Op/-Cf, ключ кешу, обмежена
  комп╕ляц╕я.

  ╤мена ц╕лей не вгадуються: проф╕ль вибира╓ться лише з ╕мен, як╕ сам
  комп╕лятор вказав у fpc -ic та fpc -if. Списки нижче (FPC 3.2.2) знят╕ з
  реального fpc; список ╕з X86-64-V* штучний ╕ NOT_VERIFIED: що саме друку╓
  FPC 3.3.1, перев╕ря╓ блок "реальний комп╕лятор", якщо fpc ╓.

  Блок "реальний комп╕лятор" бере FPC ╕з зм╕нно╖ FPC або з PATH. Якщо
  комп╕лятора нема, друку╓ SKIP; зм╕нна WSM_REQUIRE_FPC=1 робить це
  помилкою (так запуска╓ CI).
}
program bazar_cpu_build_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, Classes, bazar_cpu_build, bazar_sha256;

const
  { Знят╕ з fpc 3.2.2 (x86_64-linux). }
  CPUS_322 = 'ATHLON64'#10'COREI'#10'COREAVX'#10'COREAVX2'#10;
  FPUS_322 = 'SSE64'#10'SSE3'#10'SSSE3'#10'SSE41'#10'SSE42'#10'AVX'#10'AVX2'#10;
  { Штучн╕: так виглядав би FPC з╕ стандартними р╕внями. NOT_VERIFIED. }
  CPUS_STD = 'ATHLON64'#10'X86-64-V1'#10'X86-64-V2'#10'X86-64-V3'#10'X86-64-V4'#10;
  FPUS_STD = 'SSE64'#10'X86-64-V1'#10'X86-64-V2'#10'X86-64-V3'#10'X86-64-V4'#10;
  HASH = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

var
  Failures, Total: LongInt;

procedure Check(Cond: Boolean; const What: string);
begin
  Inc(Total);
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function Select(const Cpus, Fpus: string; Level: Byte;
  out P: TFpcBuildProfile; out Err: string): Boolean;
begin
  Result := SelectFpcBuildProfile(Cpus, Fpus, Level, P, Err);
end;

procedure ExpectProfile(const Name, Cpus, Fpus: string; Level: Byte;
  const WantCpu, WantFpu: string);
var
  P: TFpcBuildProfile;
  Err: string;
begin
  Check(Select(Cpus, Fpus, Level, P, Err), Name + ': проф╕ль ма╓ вибратись: ' + Err);
  Check(P.HardwareLevel = Level, Name + ': HardwareLevel');
  Check(P.CpuTarget = WantCpu, Name + ': -Cp ' + P.CpuTarget + ' <> ' + WantCpu);
  Check(P.OptimizationTarget = WantCpu, Name + ': -Op ' + P.OptimizationTarget);
  Check(P.FpuTarget = WantFpu, Name + ': -Cf ' + P.FpuTarget + ' <> ' + WantFpu);
end;

procedure ExpectNoProfile(const Name, Cpus, Fpus: string; Level: Byte);
var
  P: TFpcBuildProfile;
  Err: string;
begin
  Check(not Select(Cpus, Fpus, Level, P, Err), Name + ': ма╓ бути в╕дмова');
  Check(Err <> '', Name + ': в╕дмова ма╓ мати причину');
  Check((P.HardwareLevel = 0) and (P.CpuTarget = '') and (P.FpuTarget = ''),
    Name + ': при в╕дмов╕ проф╕ль порожн╕й');
end;

procedure TestProfiles;
begin
  ExpectProfile('3.2.2 v1', CPUS_322, FPUS_322, 1, 'ATHLON64', 'SSE64');
  ExpectProfile('3.2.2 v2', CPUS_322, FPUS_322, 2, 'COREI', 'SSE42');
  ExpectProfile('3.2.2 v3', CPUS_322, FPUS_322, 3, 'COREAVX2', 'AVX2');
  ExpectNoProfile('3.2.2 v4 (нема ц╕ли)', CPUS_322, FPUS_322, 4);
  ExpectProfile('стандартн╕ v1', CPUS_STD, FPUS_STD, 1, 'X86-64-V1', 'X86-64-V1');
  ExpectProfile('стандартн╕ v3', CPUS_STD, FPUS_STD, 3, 'X86-64-V3', 'X86-64-V3');
  ExpectProfile('стандартн╕ v4', CPUS_STD, FPUS_STD, 4, 'X86-64-V4', 'X86-64-V4');
  { Стандартна назва в одному списку, але не в ╕ншому: пад╕ння на застар╕лу пару. }
  ExpectProfile('v3: -Cp стандартний, -Cf н╕, береться стара пара',
    CPUS_322 + 'X86-64-V3'#10, FPUS_322, 3, 'COREAVX2', 'AVX2');
  ExpectNoProfile('v3: стандартний лише -Cp, старо╖ пари нема',
    CPUS_STD, FPUS_322, 3);
  ExpectNoProfile('v4: лише -Cp стандартний', CPUS_STD, FPUS_322, 4);
  ExpectNoProfile('v3: CPU ╓, FPU нема', 'COREAVX2'#10, 'SSE64'#10, 3);
  ExpectNoProfile('v3: FPU ╓, CPU нема', 'ATHLON64'#10, 'AVX2'#10, 3);
  ExpectNoProfile('порожн╕ списки', '', '', 1);
  { Назва це ц╕ле слово: COREI7 не да╓ COREI, AVX2 не да╓ AVX. }
  ExpectNoProfile('COREI7 не COREI', 'COREI7'#10, 'SSE42'#10, 2);
  ExpectNoProfile('SSE42X не SSE42', 'COREI'#10, 'SSE42X'#10, 2);
  { Рег╕стр ╕ преф╕кси -Cp/-Cf у вивод╕. }
  ExpectProfile('мал╕ л╕тери', 'athlon64'#10, 'sse64'#10, 1, 'ATHLON64', 'SSE64');
  ExpectProfile('вив╕д у рядок з проб╕лами', 'ATHLON64 COREI COREAVX2',
    'SSE64 SSE42 AVX2', 3, 'COREAVX2', 'AVX2');
  ExpectProfile('преф╕кс -Cp/-Cf', '-CpATHLON64'#10, '-CfSSE64'#10, 1,
    'ATHLON64', 'SSE64');
  ExpectNoProfile('р╕вень 0', CPUS_STD, FPUS_STD, 0);
  ExpectNoProfile('р╕вень 5', CPUS_STD, FPUS_STD, 5);
  { Нав╕ть якщо комп╕лятор "ма╓" так╕ назви, р╕вн╕в поза v1..v4 не ╕сну╓. }
  ExpectNoProfile('р╕вень 5 при наявн╕й назв╕ X86-64-V5',
    CPUS_STD + 'X86-64-V5'#10, FPUS_STD + 'X86-64-V5'#10, 5);
  ExpectNoProfile('р╕вень 0 при наявн╕й назв╕ X86-64-V0',
    CPUS_STD + 'X86-64-V0'#10, FPUS_STD + 'X86-64-V0'#10, 0);
  ExpectNoProfile('р╕вень 255', CPUS_STD, FPUS_STD, 255);
end;

function ProfileV3: TFpcBuildProfile;
var
  Err: string;
begin
  if not Select(CPUS_322, FPUS_322, 3, Result, Err) then
    Halt(2);
end;

function KeyOf(const Stem, Hash, Ver, Cpu, Os: string;
  const P: TFpcBuildProfile): string;
begin
  Result := FpcBuildCacheKey(Stem, Hash, Ver, Cpu, Os, P);
end;

function KeyRaises(const Stem, Hash, Ver, Cpu, Os: string;
  const P: TFpcBuildProfile): Boolean;
begin
  Result := False;
  try
    KeyOf(Stem, Hash, Ver, Cpu, Os, P);
  except
    on Exception do
      Result := True;
  end;
end;

procedure TestCacheKey;
var
  P, Q: TFpcBuildProfile;
  Base, K: string;
  I: LongInt;
begin
  P := ProfileV3;
  Base := KeyOf('hodynnyk-1.0', HASH, '3.2.2+dfsg-32', 'x86_64', 'linux', P);
  Check(Pos('v3-', Base) = 1, 'ключ почина╓ться з класу: ' + Base);
  Check(Length(Base) = 3 + 64, 'ключ = клас + 64 hex: ' + Base);
  for I := 4 to Length(Base) do
    if not (Base[I] in ['0'..'9', 'a'..'f']) then
    begin
      Check(False, 'ключ ма╓ бути малим hex: ' + Base);
      Break;
    end;
  Check(Base = KeyOf('hodynnyk-1.0', HASH, '3.2.2+dfsg-32', 'x86_64', 'linux', P),
    'ключ детерм╕нований');
  Check(Base = KeyOf('hodynnyk-1.0', UpperCase(HASH), '3.2.2+dfsg-32', 'x86_64',
    'linux', P), 'рег╕стр хешу джерела не зм╕ню╓ ключ');

  { Кожен вх╕д зм╕ню╓ ключ. }
  K := KeyOf('hodynnyk-1.1', HASH, '3.2.2+dfsg-32', 'x86_64', 'linux', P);
  Check(K <> Base, '╕нший пакет: ╕нший ключ');
  K := KeyOf('hodynnyk-1.0', StringOfChar('a', 64), '3.2.2+dfsg-32', 'x86_64',
    'linux', P);
  Check(K <> Base, '╕нше джерело: ╕нший ключ');
  K := KeyOf('hodynnyk-1.0', HASH, '3.3.1', 'x86_64', 'linux', P);
  Check(K <> Base, '╕нша верс╕я FPC: ╕нший ключ');
  K := KeyOf('hodynnyk-1.0', HASH, '3.2.2+dfsg-32', 'i386', 'linux', P);
  Check(K <> Base, '╕нша ц╕льова CPU: ╕нший ключ');
  K := KeyOf('hodynnyk-1.0', HASH, '3.2.2+dfsg-32', 'x86_64', 'win64', P);
  Check(K <> Base, '╕нша ОС: ╕нший ключ');
  Q := P;
  Q.HardwareLevel := 2;
  K := KeyOf('hodynnyk-1.0', HASH, '3.2.2+dfsg-32', 'x86_64', 'linux', Q);
  Check(K <> Base, '╕нший апаратний клас: ╕нший ключ');
  Check(Pos('v2-', K) = 1, 'клас у ключ╕ зб╕га╓ться з проф╕лем: ' + K);
  Q := P;
  Q.CpuTarget := 'COREI';
  Check(KeyOf('hodynnyk-1.0', HASH, '3.2.2+dfsg-32', 'x86_64', 'linux', Q) <> Base,
    '╕нший -Cp: ╕нший ключ');
  Q := P;
  Q.OptimizationTarget := 'COREI';
  Check(KeyOf('hodynnyk-1.0', HASH, '3.2.2+dfsg-32', 'x86_64', 'linux', Q) <> Base,
    '╕нший -Op: ╕нший ключ');
  Q := P;
  Q.FpuTarget := 'SSE42';
  Check(KeyOf('hodynnyk-1.0', HASH, '3.2.2+dfsg-32', 'x86_64', 'linux', Q) <> Base,
    '╕нший -Cf: ╕нший ключ');

  { В╕дхилення небезпечних вход╕в: ключ ╕де в ╕мена файл╕в. }
  Check(KeyRaises('', HASH, '3', 'x86_64', 'linux', P), 'порожн╓ ╕м''я пакета');
  Check(KeyRaises('.hidden', HASH, '3', 'x86_64', 'linux', P), '╕м''я з крапки');
  Check(KeyRaises('../x', HASH, '3', 'x86_64', 'linux', P), '╕м''я з╕ слешем');
  Check(KeyRaises('a b', HASH, '3', 'x86_64', 'linux', P), '╕м''я з проб╕лом');
  Check(KeyRaises(StringOfChar('a', 128), HASH, '3', 'x86_64', 'linux', P),
    'задовге ╕м''я пакета');
  Check(not KeyRaises(StringOfChar('a', 127), HASH, '3', 'x86_64', 'linux', P),
    '╕м''я 127 символ╕в допустиме');
  Check(KeyRaises('p', Copy(HASH, 1, 63), '3', 'x86_64', 'linux', P), 'хеш 63 hex');
  Check(KeyRaises('p', HASH + '0', '3', 'x86_64', 'linux', P), 'хеш 65 hex');
  Check(KeyRaises('p', StringOfChar('g', 64), '3', 'x86_64', 'linux', P), 'хеш не hex');
  Check(KeyRaises('p', HASH, '', 'x86_64', 'linux', P), 'порожня верс╕я FPC');
  Check(KeyRaises('p', HASH, '3'#10'x', 'x86_64', 'linux', P), 'верс╕я з переводом рядка');
  Check(KeyRaises('p', HASH, '3'#127, 'x86_64', 'linux', P), 'верс╕я з DEL');
  Check(KeyRaises('p', HASH, StringOfChar('3', 129), 'x86_64', 'linux', P),
    'верс╕я задовга');
  Check(KeyRaises('p', HASH, '3', '', 'linux', P), 'порожня ц╕льова CPU');
  Check(KeyRaises('p', HASH, '3', 'x86 64', 'linux', P), 'ц╕льова CPU з проб╕лом');
  Check(KeyRaises('p', HASH, '3', 'x86_64', '', P), 'порожня ОС');
  Check(KeyRaises('p', HASH, '3', 'x86_64', StringOfChar('l', 33), P), 'ОС задовга');
  Q := P;
  Q.HardwareLevel := 0;
  Check(KeyRaises('p', HASH, '3', 'x86_64', 'linux', Q), 'клас 0');
  Q.HardwareLevel := 5;
  Check(KeyRaises('p', HASH, '3', 'x86_64', 'linux', Q), 'клас 5');
  Q := P;
  Q.CpuTarget := '';
  Check(KeyRaises('p', HASH, '3', 'x86_64', 'linux', Q), 'порожн╕й -Cp');
  Q := P;
  Q.OptimizationTarget := 'a b';
  Check(KeyRaises('p', HASH, '3', 'x86_64', 'linux', Q), '-Op з проб╕лом');
  Q := P;
  Q.FpuTarget := 'a;b';
  Check(KeyRaises('p', HASH, '3', 'x86_64', 'linux', Q), '-Cf ╕з символом');
end;

{ ---- реальний комп╕лятор ---- }

function FindFpc: string;
begin
  Result := GetEnvironmentVariable('FPC');
  if Result = '' then
    Result := 'fpc';
  { Просте ╕м'я (як у make: FPC=fpc) шука╓мо в PATH, бо TProcess шлях не шука╓. }
  if ExtractFilePath(Result) = '' then
    Result := ExeSearch(Result + {$IFDEF WINDOWS}'.exe'{$ELSE}''{$ENDIF},
      GetEnvironmentVariable('PATH'));
end;

procedure WriteFile(const Path, Text: string);
var
  S: TStringList;
begin
  S := TStringList.Create;
  try
    S.Text := Text;
    S.SaveToFile(Path);
  finally
    S.Free;
  end;
end;

{ Зн╕ма╓ звичайн╕ файли теки (без рекурс╕╖ й без символьних посилань). }
procedure DeleteDirContents(const Dir: string);
var
  SR: TSearchRec;
begin
  if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*', faAnyFile, SR) = 0 then
  begin
    repeat
      if (SR.Attr and faDirectory) = 0 then
        DeleteFile(IncludeTrailingPathDelimiter(Dir) + SR.Name);
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;
end;

procedure TestCompiler;
var
  Fpc, Cpus, Fpus, Ver, Tcpu, Tos, Err, Log, Work, Src, Outd, Unitd: string;
  C2, F2, V2, T2, O2: string;
  P: TFpcBuildProfile;
  Level: Byte;
  Built: string;
begin
  Fpc := FindFpc;
  if Fpc = '' then
  begin
    if GetEnvironmentVariable('WSM_REQUIRE_FPC') = '1' then
      Check(False, 'FPC не знайдено, а WSM_REQUIRE_FPC=1')
    else
      WriteLn('SKIP реальний комп╕лятор: fpc не знайдено');
    Exit;
  end;

  Check(ProbeFpc(Fpc, Cpus, Fpus, Ver, Tcpu, Tos, Err), 'ProbeFpc: ' + Err);
  Check(Pos('x86_64', Tcpu) = 1, 'ProbeFpc: ц╕льова CPU x86_64, отримано ' + Tcpu);
  Check(Ver <> '', 'ProbeFpc: верс╕я непорожня');
  Check(Tos <> '', 'ProbeFpc: ОС непорожня');
  { В╕дмови пишуть у власн╕ зм╕нн╕, щоб не затерти результат справжнього проби. }
  Check(not ProbeFpc(Fpc + '-такого-нема', C2, F2, V2, T2, O2, Err),
    'ProbeFpc: в╕дсутн╕й комп╕лятор в╕дхиля╓ться');
  Check((C2 = '') and (F2 = '') and (V2 = '') and (T2 = '') and (O2 = ''),
    'ProbeFpc: при в╕дмов╕ виходи порожн╕');
  Check(Err <> '', 'ProbeFpc: в╕дмова ма╓ причину');
  Check(not ProbeFpc('', C2, F2, V2, T2, O2, Err),
    'ProbeFpc: порожн╕й шлях в╕дхиля╓ться');

  { v1 ╓ в будь-якого FPC для x86_64; саме його й збира╓мо та запуска╓мо. }
  Level := 1;
  Check(SelectFpcBuildProfile(Cpus, Fpus, Level, P, Err),
    'реальний FPC ма╓ ц╕ль v1: ' + Err);
  WriteLn('# FPC ', Ver, ': v1 = -Cp', P.CpuTarget, ' -Cf', P.FpuTarget);

  Work := IncludeTrailingPathDelimiter(GetTempDir) + 'bazar_cpu_build_' +
    IntToStr(GetProcessID);
  Check(not DirectoryExists(Work), 'тимчасова тека не ╕сну╓: ' + Work);
  if DirectoryExists(Work) then
    Exit;
  Src := Work + PathDelim + 'src';
  Outd := Work + PathDelim + 'out';
  Unitd := Work + PathDelim + 'units';
  ForceDirectories(Src);
  WriteFile(Src + PathDelim + 'ok.pas', 'program ok; begin Halt(0); end.');
  WriteFile(Src + PathDelim + 'bad.pas', 'program bad; begin нема_такого; end.');
  { Коректна програма п╕д хибним розширенням: в╕дмовити ма╓ саме розширення. }
  WriteFile(Src + PathDelim + 'note.txt', 'program note; begin end.');
  try
    Check(CompileFpcProject(Fpc, Src, 'ok.pas', Outd, Unitd, 'okbin', P, False,
      Log, Err), 'комп╕ляц╕я ok.pas: ' + Err);
    Built := Outd + PathDelim + 'okbin';
    Check(FileExists(Built), 'результат створено: ' + Built);
    Check(not CompileFpcProject(Fpc, Src, 'ok.pas', Outd, Unitd, 'okbin', P, False,
      Log, Err), 'повторна комп╕ляц╕я не перезапису╓');
    Check(Pos('уже ╕сну╓', Err) > 0, 'причина: уже ╕сну╓: ' + Err);
    Check(CompileFpcProject(Fpc, Src, 'ok.pas', Outd, Unitd, 'okasm', P, True,
      Log, Err), 'комп╕ляц╕я з -a -al: ' + Err);
    Check(not CompileFpcProject(Fpc, Src, 'bad.pas', Outd, Unitd, 'badbin', P,
      False, Log, Err), 'помилка в джерел╕ в╕дхиля╓ться');
    Check(Err <> '', 'помилка комп╕лятора ма╓ текст');
    Check(not FileExists(Outd + PathDelim + 'badbin'), 'п╕сля помилки результату нема');

    { В╕дмови до запуску комп╕лятора. }
    Check(not CompileFpcProject(Fpc, Src, 'sub' + PathDelim + 'ok.pas', Outd,
      Unitd, 'x1', P, False, Log, Err), 'про╓кт з╕ шляхом в╕дхиля╓ться');
    Check(not CompileFpcProject(Fpc, Src, '..' + PathDelim + 'ok.pas', Outd,
      Unitd, 'x2', P, False, Log, Err), 'про╓кт з .. в╕дхиля╓ться');
    Check(not CompileFpcProject(Fpc, Src, 'ok.pas', Outd, Unitd,
      '..' + PathDelim + 'x', P, False, Log, Err), 'вих╕д з╕ шляхом в╕дхиля╓ться');
    Check(not CompileFpcProject(Fpc, Src, 'note.txt', Outd, Unitd, 'x3', P, False,
      Log, Err), 'розширення .txt в╕дхиля╓ться');
    Check(not CompileFpcProject(Fpc, Src, 'нема.pas', Outd, Unitd, 'x4', P, False,
      Log, Err), 'в╕дсутн╕й про╓кт в╕дхиля╓ться');
    Check(not CompileFpcProject(Fpc, Src, 'ok.pas', Src, Unitd, 'x5', P, False,
      Log, Err), 'вих╕д у теку джерел в╕дхиля╓ться');
    Check(not CompileFpcProject(Fpc, Src, 'ok.pas', Outd, Src, 'x6', P, False,
      Log, Err), 'unit-тека = тека джерел в╕дхиля╓ться');
    Check(not CompileFpcProject(Fpc, Work + PathDelim + 'нема', 'ok.pas', Outd,
      Unitd, 'x7', P, False, Log, Err), 'в╕дсутня тека джерел в╕дхиля╓ться');
    FillChar(P, SizeOf(P), 0);
    Check(not CompileFpcProject(Fpc, Src, 'ok.pas', Outd, Unitd, 'x8', P, False,
      Log, Err), 'порожн╕й проф╕ль в╕дхиля╓ться');
  finally
    { Прибира╓мо лише те, що створили. }
    { Тека створена цим процесом (перев╕рено вище), тож зн╕ма╓мо ╖╖ вм╕ст. }
    DeleteDirContents(Unitd);
    DeleteDirContents(Outd);
    DeleteDirContents(Src);
    RemoveDir(Unitd);
    RemoveDir(Outd);
    RemoveDir(Src);
    RemoveDir(Work);
  end;
end;

begin
  Failures := 0;
  Total := 0;
  TestProfiles;
  TestCacheKey;
  TestCompiler;
  WriteLn('перев╕рок: ', Total, ', невдач: ', Failures);
  if Failures = 0 then
    WriteLn('BAZAR_CPU_BUILD_SELFTEST_OK')
  else
  begin
    WriteLn('BAZAR_CPU_BUILD_SELFTEST_FAIL');
    Halt(1);
  end;
end.
