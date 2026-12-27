{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Самотест bazar_cpu_build: вибір профілю -Cp/-Op/-Cf, ключ кешу, обмежена
  компіляція.

  Імена цілей не вгадуються: профіль вибирається лише з імен, які сам
  компілятор вказав у fpc -ic та fpc -if. Списки нижче (FPC 3.2.2) зняті з
  реального fpc; список із X86-64-V* штучний і NOT_VERIFIED: що саме друкує
  FPC 3.3.1, перевіряє блок "реальний компілятор", якщо fpc є.

  Блок "реальний компілятор" бере FPC із змінної FPC або з PATH. Якщо
  компілятора нема, друкує SKIP; змінна WSM_REQUIRE_FPC=1 робить це
  помилкою (так запускає CI).
}
program bazar_cpu_build_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}BaseUnix, {$ENDIF}
  SysUtils, Classes, bazar_cpu_build, bazar_sha256, cwstring, wsm_utf8_locale;

const
  { Зняті з fpc 3.2.2 (x86_64-linux). }
  CPUS_322 = 'ATHLON64'#10'COREI'#10'COREAVX'#10'COREAVX2'#10;
  FPUS_322 = 'SSE64'#10'SSE3'#10'SSSE3'#10'SSE41'#10'SSE42'#10'AVX'#10'AVX2'#10;
  { Штучні: так виглядав би FPC зі стандартними рівнями. NOT_VERIFIED. }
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
  var P: TFpcBuildProfile; var Err: string): Boolean;
begin
  Select := SelectFpcBuildProfile(Cpus, Fpus, Level, P, Err);
end;

procedure ExpectProfile(const Name, Cpus, Fpus: string; Level: Byte;
  const WantCpu, WantFpu: string);
var
  P: TFpcBuildProfile;
  Err: string;
begin
  Check(Select(Cpus, Fpus, Level, P, Err), Name + ': профіль має вибратись: ' + Err);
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
  Check(not Select(Cpus, Fpus, Level, P, Err), Name + ': має бути відмова');
  Check(Err <> '', Name + ': відмова має мати причину');
  Check((P.HardwareLevel = 0) and (P.CpuTarget = '') and (P.FpuTarget = ''),
    Name + ': при відмові профіль порожній');
end;

procedure TestProfiles;
begin
  ExpectProfile('3.2.2 v1', CPUS_322, FPUS_322, 1, 'ATHLON64', 'SSE64');
  ExpectProfile('3.2.2 v2', CPUS_322, FPUS_322, 2, 'COREI', 'SSE42');
  ExpectProfile('3.2.2 v3', CPUS_322, FPUS_322, 3, 'COREAVX2', 'AVX2');
  ExpectNoProfile('3.2.2 v4 (нема ціли)', CPUS_322, FPUS_322, 4);
  ExpectProfile('стандартні v1', CPUS_STD, FPUS_STD, 1, 'X86-64-V1', 'X86-64-V1');
  ExpectProfile('стандартні v3', CPUS_STD, FPUS_STD, 3, 'X86-64-V3', 'X86-64-V3');
  ExpectProfile('стандартні v4', CPUS_STD, FPUS_STD, 4, 'X86-64-V4', 'X86-64-V4');
  { Стандартна назва в одному списку, але не в іншому: падіння на застарілу пару. }
  ExpectProfile('v3: -Cp стандартний, -Cf ні, береться стара пара',
    CPUS_322 + 'X86-64-V3'#10, FPUS_322, 3, 'COREAVX2', 'AVX2');
  ExpectNoProfile('v3: стандартний лише -Cp, старої пари нема',
    CPUS_STD, FPUS_322, 3);
  ExpectNoProfile('v4: лише -Cp стандартний', CPUS_STD, FPUS_322, 4);
  ExpectNoProfile('v3: CPU є, FPU нема', 'COREAVX2'#10, 'SSE64'#10, 3);
  ExpectNoProfile('v3: FPU є, CPU нема', 'ATHLON64'#10, 'AVX2'#10, 3);
  ExpectNoProfile('порожні списки', '', '', 1);
  { Назва це ціле слово: COREI7 не дає COREI, AVX2 не дає AVX. }
  ExpectNoProfile('COREI7 не COREI', 'COREI7'#10, 'SSE42'#10, 2);
  ExpectNoProfile('SSE42X не SSE42', 'COREI'#10, 'SSE42X'#10, 2);
  { Регістр і префікси -Cp/-Cf у виводі. }
  ExpectProfile('малі літери', 'athlon64'#10, 'sse64'#10, 1, 'ATHLON64', 'SSE64');
  ExpectProfile('вивід у рядок з пробілами', 'ATHLON64 COREI COREAVX2',
    'SSE64 SSE42 AVX2', 3, 'COREAVX2', 'AVX2');
  ExpectProfile('префікс -Cp/-Cf', '-CpATHLON64'#10, '-CfSSE64'#10, 1,
    'ATHLON64', 'SSE64');
  ExpectNoProfile('рівень 0', CPUS_STD, FPUS_STD, 0);
  ExpectNoProfile('рівень 5', CPUS_STD, FPUS_STD, 5);
  { Навіть якщо компілятор "має" такі назви, рівнів поза v1..v4 не існує. }
  ExpectNoProfile('рівень 5 при наявній назві X86-64-V5',
    CPUS_STD + 'X86-64-V5'#10, FPUS_STD + 'X86-64-V5'#10, 5);
  ExpectNoProfile('рівень 0 при наявній назві X86-64-V0',
    CPUS_STD + 'X86-64-V0'#10, FPUS_STD + 'X86-64-V0'#10, 0);
  ExpectNoProfile('рівень 255', CPUS_STD, FPUS_STD, 255);
end;

function ProfileV3: TFpcBuildProfile;
var
  Err: string;
begin
  if not Select(CPUS_322, FPUS_322, 3, ProfileV3, Err) then
    Halt(2);
end;

function KeyOf(const Stem, Hash, Ver, Cpu, Os: string;
  const P: TFpcBuildProfile): string;
var
  Err: string;
begin
  if not FpcBuildCacheKey(Stem, Hash, Ver, Cpu, Os, P, KeyOf, Err) then
    KeyOf := '';
end;

function KeyRaises(const Stem, Hash, Ver, Cpu, Os: string;
  const P: TFpcBuildProfile): Boolean;
begin
  KeyRaises := KeyOf(Stem, Hash, Ver, Cpu, Os, P) = '';
end;

function KeyOfWithDefines(const Stem, Hash, Ver, Cpu, Os: string;
  const P: TFpcBuildProfile; const DefinesCsv: string): string;
var
  Err: string;
begin
  if not FpcBuildCacheKeyWithDefines(Stem, Hash, Ver, Cpu, Os, P,
    DefinesCsv, KeyOfWithDefines, Err) then
    KeyOfWithDefines := '';
end;

function KeyOfWithCompiler(const Stem, Hash, Ver, CompilerPath,
  CompilerHash, BackendPath, BackendHash, Cpu, Os: string;
  const P: TFpcBuildProfile; const DefinesCsv: string): string;
var
  Err: string;
begin
  if not FpcBuildCacheKeyWithCompilerAndDefines(Stem, Hash, Ver,
    CompilerPath, CompilerHash, BackendPath, BackendHash, Cpu, Os,
    P, DefinesCsv, KeyOfWithCompiler, Err) then
    KeyOfWithCompiler := '';
end;

procedure TestCacheKey;
var
  P, Q: TFpcBuildProfile;
  Base, K, CompilerHash, ChangedCompilerHash: string;
  I: LongInt;
begin
  P := ProfileV3;
  Base := KeyOf('hodynnyk-1.0', HASH, '3.2.2+dfsg-32', 'x86_64', 'linux', P);
  Check(Pos('v3-', Base) = 1, 'ключ починається з класу: ' + Base);
  Check(Length(Base) = 3 + 64, 'ключ = клас + 64 hex: ' + Base);
  for I := 4 to Length(Base) do
    if not (Base[I] in ['0'..'9', 'a'..'f']) then
    begin
      Check(False, 'ключ має бути малим hex: ' + Base);
      Break;
    end;
  Check(Base = KeyOf('hodynnyk-1.0', HASH, '3.2.2+dfsg-32', 'x86_64', 'linux', P),
    'ключ детермінований');
  Check(Base = KeyOf('hodynnyk-1.0', UpperCase(HASH), '3.2.2+dfsg-32', 'x86_64',
    'linux', P), 'регістр хешу джерела не змінює ключ');
  Check(Base = KeyOfWithDefines('hodynnyk-1.0', HASH, '3.2.2+dfsg-32',
    'x86_64', 'linux', P, ''),
    'порожні defines зберігають старий cache key');
  K := KeyOfWithDefines('kernel-0.1', HASH, '3.2.2+dfsg-32',
    'x86_64', 'linux', P, 'WSM_KERNEL');
  Check((K <> '') and (K <> KeyOf('kernel-0.1', HASH, '3.2.2+dfsg-32',
    'x86_64', 'linux', P)), 'WSM_KERNEL змінює cache key');
  Check(KeyOfWithDefines('kernel-0.1', HASH, '3.2.2+dfsg-32',
    'x86_64', 'linux', P, 'WSM_BOOT') <> K,
    'інший набір defines має інший cache key');
  Check(KeyOfWithDefines('kernel-0.1', HASH, '3.2.2+dfsg-32',
    'x86_64', 'linux', P, 'WSM_KERNEL,WSM_KERNEL') = '',
    'дубльований define не допускається');
  Check(KeyOfWithDefines('kernel-0.1', HASH, '3.2.2+dfsg-32',
    'x86_64', 'linux', P, 'WSM_KERNEL;rm') = '',
    'shell-подібний define не допускається');
  Check(KeyOfWithDefines('kernel-0.1', HASH, '3.2.2+dfsg-32',
    'x86_64', 'linux', P, 'CPU64') = '',
    'CPU64 не можна підробити через -d');
  Check(KeyOfWithDefines('kernel-0.1', HASH, '3.2.2+dfsg-32',
    'x86_64', 'linux', P, 'ENDIAN_LITTLE') = '',
    'ENDIAN_LITTLE не можна підробити через -d');
  Check(KeyOfWithDefines('kernel-0.1', HASH, '3.2.2+dfsg-32',
    'x86_64', 'linux', P, 'WSM_CPU_V4') = '',
    'WSM_CPU_V4 не можна підробити через -d');
  Check(KeyOfWithDefines('kernel-0.1', HASH, '3.2.2+dfsg-32',
    'x86_64', 'linux', P, 'WSM_TARGET_UEFI') = '',
    'WSM_TARGET_UEFI не можна підробити через -d');
  Check(KeyOfWithDefines('kernel-0.1', HASH, '3.2.2+dfsg-32',
    'x86_64', 'linux', P, 'WSM_ABI_SYSV') = '',
    'WSM_ABI_SYSV не можна підробити через -d');
  Check(KeyOfWithDefines('kernel-0.1', HASH, '3.2.2+dfsg-32',
    'x86_64', 'linux', P, 'WSM_ARCH_AMD64') = '',
    'WSM_ARCH_AMD64 не можна підробити через -d');
  Check(KeyOfWithDefines('kernel-0.1', HASH, '3.2.2+dfsg-32',
    'x86_64', 'linux', P, 'WSM_OS_LINUX') = '',
    'WSM_OS_LINUX не можна підробити через -d');
  Check(KeyOfWithDefines('kernel-0.1', HASH, '3.2.2+dfsg-32',
    'x86_64', 'linux', P, 'WSM_ENDIAN_LE') = '',
    'WSM_ENDIAN_LE не можна підробити через -d');
  Check(BuildDefinesValid('WSM_KERNEL,WSM_BOOT') and
    (BuildDefinesCount('WSM_KERNEL,WSM_BOOT') = 2) and
    (BuildDefineAt('WSM_KERNEL,WSM_BOOT', 1) = 'WSM_BOOT'),
    'compile defines розбираються на окремі ідентифікатори');

  CompilerHash := StringOfChar('a', 64);
  ChangedCompilerHash := StringOfChar('b', 64);
  K := KeyOfWithCompiler('kernel-0.1', HASH, 'kistochka',
    '/opt/kistochka/bin/kistochka', CompilerHash, '', '',
    'x86_64', 'linux', P, 'WSM_KERNEL');
  Check(K <> '', 'compiler SHA-256 приймається без окремого backend');
  Check(K = KeyOfWithCompiler('kernel-0.1', HASH, 'kistochka',
    '/opt/kistochka/bin/kistochka', CompilerHash, '', '',
    'x86_64', 'linux', P, 'WSM_KERNEL'),
    'той самий compiler path і SHA-256 дають стабільний ключ');
  Check(KeyOfWithCompiler('kernel-0.1', HASH, 'kistochka',
    '/opt/kistochka/bin/kistochka', ChangedCompilerHash, '', '',
    'x86_64', 'linux', P, 'WSM_KERNEL') <> K,
    'зміна compiler SHA-256 змінює ключ пакета');
  Check(KeyOfWithCompiler('kernel-0.1', HASH, 'kistochka',
    '/opt/kistochka/bin/kistochka-v2', CompilerHash, '', '',
    'x86_64', 'linux', P, 'WSM_KERNEL') <> K,
    'зміна resolved compiler path змінює ключ пакета');
  Check(KeyOfWithCompiler('kernel-0.1', HASH, 'kistochka',
    '/opt/kistochka/bin/kistochka', CompilerHash, '', '',
    'x86_64', 'linux', P, 'WSM_KERNEL') <>
    KeyOfWithCompiler('kernel-0.1', HASH, 'kistochka',
    '/opt/kistochka/bin/kistochka', CompilerHash, '', '',
    'x86_64', 'uefi', P, 'WSM_KERNEL'),
    'зміна target OS змінює ключ Кісточки');

  K := KeyOfWithCompiler('kernel-0.1', HASH, '3.2.2',
    '/opt/fpc/bin/fpc', CompilerHash, '/opt/fpc/lib/ppcx64', ChangedCompilerHash,
    'x86_64', 'linux', P, '');
  Check(K <> '', 'FPC frontend і backend приймають окремі fingerprint');
  Check(K = KeyOfWithCompiler('kernel-0.1', HASH, '3.2.2',
    '/opt/fpc/bin/fpc', CompilerHash, '/opt/fpc/lib/ppcx64', ChangedCompilerHash,
    'x86_64', 'linux', P, ''),
    'той самий backend path і SHA-256 дають стабільний ключ');
  Check(KeyOfWithCompiler('kernel-0.1', HASH, '3.2.2',
    '/opt/fpc/bin/fpc', CompilerHash, '/opt/fpc/lib/ppcx64', CompilerHash,
    'x86_64', 'linux', P, '') <> K,
    'зміна лише backend SHA-256 змінює ключ пакета');
  Check(KeyOfWithCompiler('kernel-0.1', HASH, '3.2.2',
    '/opt/fpc/bin/fpc', CompilerHash, '/opt/fpc/lib/ppcx64-v2', ChangedCompilerHash,
    'x86_64', 'linux', P, '') <> K,
    'зміна лише backend path змінює ключ пакета');
  Check(KeyOfWithCompiler('kernel-0.1', HASH, '3.2.2',
    '/opt/fpc/bin/fpc', CompilerHash, '', ChangedCompilerHash,
    'x86_64', 'linux', P, '') = '',
    'backend digest без backend path відхиляється');
  Check(KeyOfWithCompiler('kernel-0.1', HASH, 'kistochka',
    '/opt/kistochka/bin/kistochka', Copy(CompilerHash, 1, 63), '', '',
    'x86_64', 'linux', P, 'WSM_KERNEL') = '',
    'неповний compiler SHA-256 відхиляється');

  { Кожен вхід змінює ключ. }
  K := KeyOf('hodynnyk-1.1', HASH, '3.2.2+dfsg-32', 'x86_64', 'linux', P);
  Check(K <> Base, 'інший пакет: інший ключ');
  K := KeyOf('hodynnyk-1.0', StringOfChar('a', 64), '3.2.2+dfsg-32', 'x86_64',
    'linux', P);
  Check(K <> Base, 'інше джерело: інший ключ');
  K := KeyOf('hodynnyk-1.0', HASH, '3.3.1', 'x86_64', 'linux', P);
  Check(K <> Base, 'інша версія FPC: інший ключ');
  K := KeyOf('hodynnyk-1.0', HASH, '3.2.2+dfsg-32', 'i386', 'linux', P);
  Check(K <> Base, 'інша цільова CPU: інший ключ');
  K := KeyOf('hodynnyk-1.0', HASH, '3.2.2+dfsg-32', 'x86_64', 'win64', P);
  Check(K <> Base, 'інша ОС: інший ключ');
  Q := P;
  Q.HardwareLevel := 2;
  K := KeyOf('hodynnyk-1.0', HASH, '3.2.2+dfsg-32', 'x86_64', 'linux', Q);
  Check(K <> Base, 'інший апаратний клас: інший ключ');
  Check(Pos('v2-', K) = 1, 'клас у ключі збігається з профілем: ' + K);
  Q := P;
  Q.CpuTarget := 'COREI';
  Check(KeyOf('hodynnyk-1.0', HASH, '3.2.2+dfsg-32', 'x86_64', 'linux', Q) <> Base,
    'інший -Cp: інший ключ');
  Q := P;
  Q.OptimizationTarget := 'COREI';
  Check(KeyOf('hodynnyk-1.0', HASH, '3.2.2+dfsg-32', 'x86_64', 'linux', Q) <> Base,
    'інший -Op: інший ключ');
  Q := P;
  Q.FpuTarget := 'SSE42';
  Check(KeyOf('hodynnyk-1.0', HASH, '3.2.2+dfsg-32', 'x86_64', 'linux', Q) <> Base,
    'інший -Cf: інший ключ');

  { Відхилення небезпечних входів: ключ іде в імена файлів. }
  Check(KeyRaises('', HASH, '3', 'x86_64', 'linux', P), 'порожнє ім''я пакета');
  Check(KeyRaises('.hidden', HASH, '3', 'x86_64', 'linux', P), 'ім''я з крапки');
  Check(KeyRaises('../x', HASH, '3', 'x86_64', 'linux', P), 'ім''я зі слешем');
  Check(KeyRaises('a b', HASH, '3', 'x86_64', 'linux', P), 'ім''я з пробілом');
  Check(KeyRaises(StringOfChar('a', 128), HASH, '3', 'x86_64', 'linux', P),
    'задовге ім''я пакета');
  Check(not KeyRaises(StringOfChar('a', 127), HASH, '3', 'x86_64', 'linux', P),
    'ім''я 127 символів допустиме');
  Check(KeyRaises('p', Copy(HASH, 1, 63), '3', 'x86_64', 'linux', P), 'хеш 63 hex');
  Check(KeyRaises('p', HASH + '0', '3', 'x86_64', 'linux', P), 'хеш 65 hex');
  Check(KeyRaises('p', StringOfChar('g', 64), '3', 'x86_64', 'linux', P), 'хеш не hex');
  Check(KeyRaises('p', HASH, '', 'x86_64', 'linux', P), 'порожня версія FPC');
  Check(KeyRaises('p', HASH, '3'#10'x', 'x86_64', 'linux', P), 'версія з переводом рядка');
  Check(KeyRaises('p', HASH, '3'#127, 'x86_64', 'linux', P), 'версія з DEL');
  Check(KeyRaises('p', HASH, StringOfChar('3', 129), 'x86_64', 'linux', P),
    'версія задовга');
  Check(KeyRaises('p', HASH, '3', '', 'linux', P), 'порожня цільова CPU');
  Check(KeyRaises('p', HASH, '3', 'x86 64', 'linux', P), 'цільова CPU з пробілом');
  Check(KeyRaises('p', HASH, '3', 'x86_64', '', P), 'порожня ОС');
  Check(KeyRaises('p', HASH, '3', 'x86_64', StringOfChar('l', 33), P), 'ОС задовга');
  Q := P;
  Q.HardwareLevel := 0;
  Check(KeyRaises('p', HASH, '3', 'x86_64', 'linux', Q), 'клас 0');
  Q.HardwareLevel := 5;
  Check(KeyRaises('p', HASH, '3', 'x86_64', 'linux', Q), 'клас 5');
  Q := P;
  Q.CpuTarget := '';
  Check(KeyRaises('p', HASH, '3', 'x86_64', 'linux', Q), 'порожній -Cp');
  Q := P;
  Q.OptimizationTarget := 'a b';
  Check(KeyRaises('p', HASH, '3', 'x86_64', 'linux', Q), '-Op з пробілом');
  Q := P;
  Q.FpuTarget := 'a;b';
  Check(KeyRaises('p', HASH, '3', 'x86_64', 'linux', Q), '-Cf із символом');
end;

{ ---- реальний компілятор ---- }

function FindFpc: string;
begin
  FindFpc := GetEnvironmentVariable('FPC');
  if FindFpc = '' then
    FindFpc := 'fpc';
  { Просте ім'я (як у make: FPC=fpc) шукаємо в PATH, бо TProcess шлях не шукає. }
  if ExtractFilePath(FindFpc) = '' then
    FindFpc := ExeSearch(FindFpc + {$IFDEF WINDOWS}'.exe'{$ELSE}''{$ENDIF},
      GetEnvironmentVariable('PATH'));
end;

procedure WriteFile(const Path, Text: string);
var
  S: TStringList;
begin
  S := TStringList.Create;
  S.Text := Text;
  S.SaveToFile(Path);
  S.Free;
end;

{ Знімає звичайні файли теки (без рекурсії й без символьних посилань). }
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
  Fpc, ResolvedFpc, ResolvedAgain, FpcHash, FpcHashAgain: string;
  BackendPath, BackendHash, BackendAgain, BackendHashAgain: string;
  Cpus, Fpus, Ver, Tcpu, Tos, Err, Log, Work, Src, Outd, Unitd: string;
  C2, F2, V2, T2, O2, RunOutput: string;
  CompilerFixture, CompilerLink, CompilerDirectoryLink, CompilerCycleA,
    CompilerCycleB, FixtureResolved, FixtureHash, FixtureHashAfter,
    FixtureHashFromLink: string;
  P: TFpcBuildProfile;
  Level: Byte;
  Built: string;
  ExitCode: LongInt;
begin
  Fpc := FindFpc;
  if Fpc = '' then
  begin
    if GetEnvironmentVariable('WSM_REQUIRE_FPC') = '1' then
      Check(False, 'FPC не знайдено, а WSM_REQUIRE_FPC=1')
    else
      WriteLn('SKIP реальний компілятор: fpc не знайдено');
    Exit;
  end;

  Check(ProbeFpc(Fpc, Cpus, Fpus, Ver, Tcpu, Tos, Err), 'ProbeFpc: ' + Err);
  Check(Pos('x86_64', Tcpu) = 1, 'ProbeFpc: цільова CPU x86_64, отримано ' + Tcpu);
  Check(Ver <> '', 'ProbeFpc: версія непорожня');
  Check(Tos <> '', 'ProbeFpc: ОС непорожня');
  Check(FpcCompilerFingerprint(Fpc, ResolvedFpc, FpcHash, Err),
    'fingerprint реального FPC driver: ' + Err);
  Check((ResolvedFpc <> '') and (Length(FpcHash) = 64),
    'fingerprint FPC driver має повний шлях і SHA-256');
  Check(FpcCompilerFingerprint(ResolvedFpc, ResolvedAgain, FpcHashAgain, Err) and
    (ResolvedAgain = ResolvedFpc) and (FpcHashAgain = FpcHash),
    'повторний fingerprint того самого FPC driver стабільний');
  if ResolvedFpc <> '' then
    Fpc := ResolvedFpc;
  Check(FpcBackendFingerprint(Fpc, BackendPath, BackendHash, Err),
    'fingerprint вибраного FPC backend через -PB: ' + Err);
  Check((BackendPath <> '') and (Length(BackendHash) = 64),
    'FPC backend має повний шлях і SHA-256');
  Check(FpcBackendFingerprint(Fpc, BackendAgain, BackendHashAgain, Err) and
    (BackendAgain = BackendPath) and (BackendHashAgain = BackendHash),
    'повторний fingerprint FPC backend стабільний');
  { Відмови пишуть у власні змінні, щоб не затерти результат справжнього проби. }
  Check(not ProbeFpc(Fpc + '-такого-нема', C2, F2, V2, T2, O2, Err),
    'ProbeFpc: відсутній компілятор відхиляється');
  Check((C2 = '') and (F2 = '') and (V2 = '') and (T2 = '') and (O2 = ''),
    'ProbeFpc: при відмові виходи порожні');
  Check(Err <> '', 'ProbeFpc: відмова має причину');
  Check(not ProbeFpc('', C2, F2, V2, T2, O2, Err),
    'ProbeFpc: порожній шлях відхиляється');

  { v1 є в будь-якого FPC для x86_64; саме його й збираємо та запускаємо. }
  Level := 1;
  Check(SelectFpcBuildProfile(Cpus, Fpus, Level, P, Err),
    'реальний FPC має ціль v1: ' + Err);
  WriteLn('# FPC ', Ver, ': v1 = -Cp', P.CpuTarget, ' -Cf', P.FpuTarget);

  Work := IncludeTrailingPathDelimiter(GetTempDir) + 'bazar_cpu_build_' +
    IntToStr(GetProcessID);
  Check(not DirectoryExists(Work), 'тимчасова тека не існує: ' + Work);
  if DirectoryExists(Work) then
    Exit;
  Src := Work + PathDelim + 'src';
  Outd := Work + PathDelim + 'out';
  Unitd := Work + PathDelim + 'units';
  ForceDirectories(Src);
{$IFDEF UNIX}
  CompilerFixture := Work + PathDelim + 'fingerprint-tool';
  WriteFile(CompilerFixture, '#!/bin/sh' + LineEnding + 'exit 0' + LineEnding);
  Check(fpChmod(PChar(CompilerFixture), &755) = 0,
    'fixture executable отримує право виконання');
  Check(FpcCompilerFingerprint(CompilerFixture, ResolvedFpc, FixtureHash, Err),
    'звичайний executable приймається: ' + Err);
  WriteFile(CompilerFixture, '#!/bin/sh' + LineEnding + 'exit 1' + LineEnding);
  Check(FpcCompilerFingerprint(CompilerFixture, ResolvedFpc, FixtureHashAfter, Err),
    'змінений executable повторно хешується: ' + Err);
  Check((FixtureHash <> '') and (FixtureHashAfter <> '') and
    (FixtureHash <> FixtureHashAfter),
    'зміна байта executable змінює fingerprint');
  CompilerLink := Work + PathDelim + 'fingerprint-link';
  Check(fpSymlink(PChar(CompilerFixture), PChar(CompilerLink)) = 0,
    'створено symlink fixture');
  Check(FpcCompilerFingerprint(CompilerLink, FixtureResolved,
    FixtureHashFromLink, Err),
    'symlink до звичайного executable розв''язується: ' + Err);
  Check((FixtureResolved = ExpandFileName(CompilerFixture)) and
    (FixtureHashFromLink = FixtureHashAfter),
    'symlink fingerprint закріплює кінцевий файл, а не посилання');

  CompilerDirectoryLink := Work + PathDelim + 'fingerprint-directory-link';
  Check(fpSymlink(PChar(Work), PChar(CompilerDirectoryLink)) = 0,
    'створено symlink на каталог');
  Check(not FpcCompilerFingerprint(CompilerDirectoryLink,
    FixtureResolved, FixtureHash, Err) and (Err <> ''),
    'посилання на каталог відхиляється');

  CompilerCycleA := Work + PathDelim + 'fingerprint-cycle-a';
  CompilerCycleB := Work + PathDelim + 'fingerprint-cycle-b';
  Check(fpSymlink(PChar(CompilerCycleB), PChar(CompilerCycleA)) = 0,
    'створено першу ланку symlink cycle');
  Check(fpSymlink(PChar(CompilerCycleA), PChar(CompilerCycleB)) = 0,
    'створено другу ланку symlink cycle');
  Check(not FpcCompilerFingerprint(CompilerCycleA,
    FixtureResolved, FixtureHash, Err) and (Err <> ''),
    'цикл symlink компілятора відхиляється');
{$ENDIF}
  WriteFile(Src + PathDelim + 'ok.pas', 'program ok; begin Halt(0); end.');
  WriteFile(Src + PathDelim + 'bad.pas', 'program bad; begin нема_такого; end.');
  WriteFile(Src + PathDelim + 'define.lpr',
    '{$mode fpc}' + LineEnding +
    'program define_test;' + LineEnding +
    'begin' + LineEnding +
    '{$ifdef WSM_KERNEL}' + LineEnding +
    '  WriteLn(''KERNEL'');' + LineEnding +
    '{$else}' + LineEnding +
    '  WriteLn(''HOST'');' + LineEnding +
    '{$endif}' + LineEnding +
    'end.');
  { Коректна програма під хибним розширенням: відмовити має саме розширення. }
  WriteFile(Src + PathDelim + 'note.txt', 'program note; begin end.');
  Check(CompileFpcProject(Fpc, Src, 'ok.pas', Outd, Unitd, 'okbin', P, False,
    Log, Err), 'компіляція ok.pas: ' + Err);
  Built := Outd + PathDelim + 'okbin';
  Check(FileExists(Built), 'результат створено: ' + Built);

  Check(CompileFpcProjectWithDefines(Fpc, Src, 'define.lpr', Outd, Unitd,
    'kernelbin', P, 'WSM_KERNEL', False, Log, Err),
    'FPC приймає WSM_KERNEL як окремий define: ' + Err);
  Check(RunCapture(Outd + PathDelim + 'kernelbin', Outd, [], RunOutput,
    ExitCode, Err) and (ExitCode = 0) and (Trim(RunOutput) = 'KERNEL'),
    'WSM_KERNEL реально обирає kernel branch: ' + RunOutput);
  Check(CompileFpcProjectWithDefines(Fpc, Src, 'define.lpr', Outd, Unitd,
    'hostbin', P, '', False, Log, Err),
    'FPC збирає той самий source без define: ' + Err);
  Check(RunCapture(Outd + PathDelim + 'hostbin', Outd, [], RunOutput,
    ExitCode, Err) and (ExitCode = 0) and (Trim(RunOutput) = 'HOST'),
    'без define залишається host branch: ' + RunOutput);

  Check(not CompileFpcProject(Fpc, Src, 'ok.pas', Outd, Unitd, 'okbin', P, False,
    Log, Err), 'повторна компіляція не перезаписує');
  Check(Pos('уже існує', Err) > 0, 'причина: уже існує: ' + Err);
  Check(CompileFpcProject(Fpc, Src, 'ok.pas', Outd, Unitd, 'okasm', P, True,
    Log, Err), 'компіляція з -a -al: ' + Err);
  Check(not CompileFpcProject(Fpc, Src, 'bad.pas', Outd, Unitd, 'badbin', P,
    False, Log, Err), 'помилка в джерелі відхиляється');
  Check(Err <> '', 'помилка компілятора має текст');
  Check(not FileExists(Outd + PathDelim + 'badbin'), 'після помилки результату нема');

  { Відмови до запуску компілятора. }
  Check(not CompileFpcProject(Fpc, Src, 'sub' + PathDelim + 'ok.pas', Outd,
    Unitd, 'x1', P, False, Log, Err), 'проєкт зі шляхом відхиляється');
  Check(not CompileFpcProject(Fpc, Src, '..' + PathDelim + 'ok.pas', Outd,
    Unitd, 'x2', P, False, Log, Err), 'проєкт з .. відхиляється');
  Check(not CompileFpcProject(Fpc, Src, 'ok.pas', Outd, Unitd,
    '..' + PathDelim + 'x', P, False, Log, Err), 'вихід зі шляхом відхиляється');
  Check(not CompileFpcProject(Fpc, Src, 'note.txt', Outd, Unitd, 'x3', P, False,
    Log, Err), 'розширення .txt відхиляється');
  Check(not CompileFpcProject(Fpc, Src, 'нема.pas', Outd, Unitd, 'x4', P, False,
    Log, Err), 'відсутній проєкт відхиляється');
  Check(not CompileFpcProject(Fpc, Src, 'ok.pas', Src, Unitd, 'x5', P, False,
    Log, Err), 'вихід у теку джерел відхиляється');
  Check(not CompileFpcProject(Fpc, Src, 'ok.pas', Outd, Src, 'x6', P, False,
    Log, Err), 'unit-тека = тека джерел відхиляється');
  Check(not CompileFpcProject(Fpc, Work + PathDelim + 'нема', 'ok.pas', Outd,
    Unitd, 'x7', P, False, Log, Err), 'відсутня тека джерел відхиляється');
  FillChar(P, SizeOf(P), 0);
  Check(not CompileFpcProject(Fpc, Src, 'ok.pas', Outd, Unitd, 'x8', P, False,
    Log, Err), 'порожній профіль відхиляється');
  { Прибираємо лише те, що створили. }
  { Тека створена цим процесом (перевірено вище), тож знімаємо її вміст. }
  DeleteDirContents(Unitd);
  DeleteDirContents(Outd);
  DeleteDirContents(Src);
  RemoveDir(Unitd);
  RemoveDir(Outd);
  RemoveDir(Src);
  RemoveDir(Work);
end;

begin
  Failures := 0;
  Total := 0;
  TestProfiles;
  TestCacheKey;
  TestCompiler;
  WriteLn('перевірок: ', Total, ', невдач: ', Failures);
  if Failures = 0 then
    WriteLn('BAZAR_CPU_BUILD_SELFTEST_OK')
  else
  begin
    WriteLn('BAZAR_CPU_BUILD_SELFTEST_FAIL');
    Halt(1);
  end;
end.
