{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.cpu (ADR 0033, H0): чисте декодування на синтетичних регістрах і одне
  живе читання CPUID реальної машини. Синтетичні вектори не залежать від CPU, на якому
  йде перевірка; живе читання перевіряє лише внутрішню узгодженість. }
program wsm_cpu_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

uses
  wsm.cpu;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name);
    Inc(Failures);
  end;
end;

function Mask(const Bits: array of Integer): LongWord;
var
  K: Integer;
begin
  Result := 0;
  for K := 0 to High(Bits) do
    Result := Result or (LongWord(1) shl Bits[K]);
end;

function Regs(A, B, C, D: LongWord): TWsmCpuidRegs;
begin
  Result.Eax := A; Result.Ebx := B; Result.Ecx := C; Result.Edx := D;
end;

function Has(const I: TWsmCpuInfo; F: TWsmCpuFeatures): Boolean;
begin
  Result := (I.Features and F) = F;
end;

function VendorStr(const I: TWsmCpuInfo): string;
var
  K: Integer;
begin
  Result := '';
  for K := 0 to 11 do
    Result := Result + I.Vendor[K];
end;

const
  { ~Skylake-S~: Intel, AVX2, без AVX-512 (машина власника Gigabyte H170 з i5-6400). }
  Leaf1Ecx = (1 shl 0) or (1 shl 1) or (1 shl 9) or (1 shl 12) or (1 shl 13) or (1 shl 19) or
    (1 shl 20) or (1 shl 22) or (1 shl 23) or (1 shl 25) or (1 shl 26) or (1 shl 27) or
    (1 shl 28) or (1 shl 29) or (1 shl 30);
  Leaf1Edx = 1 shl 26;
  Ex1Ecx = (1 shl 0) or (1 shl 5);
  Ex1Edx = (1 shl 11) or (1 shl 20) or (1 shl 26) or (1 shl 27) or (1 shl 29);
  Avx512Ebx = (1 shl 16) or (1 shl 17) or (1 shl 28) or (1 shl 30) or (1 shl 31);

const
  V2Need: array[0..6] of QWord = (WSM_CPU_CX16, WSM_CPU_LAHF, WSM_CPU_POPCNT, WSM_CPU_SSE3,
    WSM_CPU_SSSE3, WSM_CPU_SSE41, WSM_CPU_SSE42);
  V3Need: array[0..7] of QWord = (WSM_CPU_AVX, WSM_CPU_AVX2, WSM_CPU_BMI1, WSM_CPU_BMI2,
    WSM_CPU_F16C, WSM_CPU_FMA, WSM_CPU_LZCNT, WSM_CPU_MOVBE);
  V4Need: array[0..4] of QWord = (WSM_CPU_AVX512F, WSM_CPU_AVX512BW, WSM_CPU_AVX512CD,
    WSM_CPU_AVX512DQ, WSM_CPU_AVX512VL);

var
  K: Integer;
  AllOk: Boolean;
  Full: TWsmCpuFeatures;
  I: TWsmCpuInfo;
  L0, L1, L7, E0, E1, E7, Zero: TWsmCpuidRegs;
  Live1, Live2: TWsmCpuInfo;
  Skl7: LongWord;

begin
  Zero := Regs(0, 0, 0, 0);
  Skl7 := (1 shl 3) or (1 shl 5) or (1 shl 8) or (1 shl 18) or (1 shl 19);
  L0 := Regs($16, $756E6547, $6C65746E, $49656E69);
  L1 := Regs($000506E3, 0, Leaf1Ecx, Leaf1Edx);
  L7 := Regs(0, Skl7, 0, 0);
  E0 := Regs($80000008, 0, 0, 0);
  E1 := Regs(0, 0, Ex1Ecx, Ex1Edx);
  E7 := Regs(0, 0, 0, 1 shl 8);

  WsmCpuDecode(L0, L1, L7, E0, E1, E7, 7, I);
  Check('виробник GenuineIntel', VendorStr(I) = 'GenuineIntel');
  Check('сімейство 6, модель 5E, ступінь 3 (Skylake-S)',
    (I.Family = 6) and (I.Model = $5E) and (I.Stepping = 3));
  Check('Skylake-S: рівень x86-64-v3', I.Level = 3);
  Check('Skylake-S: AVX2, BMI2, FMA, MOVBE, LZCNT є',
    Has(I, WSM_CPU_AVX2 or WSM_CPU_BMI2 or WSM_CPU_FMA or WSM_CPU_MOVBE or WSM_CPU_LZCNT));
  Check('Skylake-S: AVX-512 немає', (I.Features and WSM_CPU_AVX512F) = 0);
  Check('Skylake-S: інваріантний TSC і RDTSCP', Has(I, WSM_CPU_INVTSC or WSM_CPU_RDTSCP));

  WsmCpuDecode(L0, L1, L7, E0, E1, E7, 3, I);
  Check('ОС не вмикає AVX (XCR0=3): AVX і AVX2 не оголошуються',
    (I.Features and (WSM_CPU_AVX or WSM_CPU_AVX2 or WSM_CPU_FMA or WSM_CPU_F16C)) = 0);
  Check('ОС не вмикає AVX: рівень падає до v2', I.Level = 2);

  L7 := Regs(0, Skl7 and not LongWord(1 shl 8), 0, 0);
  WsmCpuDecode(L0, L1, L7, E0, E1, E7, 7, I);
  Check('без BMI2 рівень v2, не v3', I.Level = 2);

  L7 := Regs(0, Skl7 or Avx512Ebx, 0, 0);
  WsmCpuDecode(L0, L1, L7, E0, E1, E7, $E7, I);
  Check('AVX-512 з XCR0=E7: рівень v4', (I.Level = 4) and Has(I, WSM_CPU_AVX512F));
  WsmCpuDecode(L0, L1, L7, E0, E1, E7, 7, I);
  Check('AVX-512 без дозволу ОС (XCR0=7): не оголошується, рівень v3',
    (I.Level = 3) and ((I.Features and WSM_CPU_AVX512F) = 0));

  L0 := Regs(4, $756E6547, $6C65746E, $49656E69);
  WsmCpuDecode(L0, L1, L7, E0, E1, E7, 7, I);
  Check('лист 7 не підтримано: його регістри ігноруються (немає AVX2/BMI)',
    ((I.Features and (WSM_CPU_AVX2 or WSM_CPU_BMI1 or WSM_CPU_BMI2)) = 0) and (I.Level = 2));

  L0 := Regs($16, $756E6547, $6C65746E, $49656E69);
  L1 := Regs($00000F00, 0, 0, Leaf1Edx);
  WsmCpuDecode(L0, L1, Zero, E0, E1, Zero, 0, I);
  Check('голий x86-64 (лише SSE2 і довгий режим): рівень v1', I.Level = 1);

  L1 := Regs($00000F00, 0, 0, 0);
  WsmCpuDecode(L0, L1, Zero, E0, E1, Zero, 0, I);
  Check('без SSE2: нижче v1 (рівень 0)', I.Level = 0);

  L1 := Regs($00000F00, 0, 0, Leaf1Edx);
  E0 := Regs($80000000, 0, 0, 0);
  WsmCpuDecode(L0, L1, Zero, E0, E1, Zero, 0, I);
  Check('без розширених листів довгий режим не доведено: рівень 0', I.Level = 0);

  L0 := Regs($10, $68747541, $444D4163, $69746E65);
  L1 := Regs($00870F10, 0, 0, Leaf1Edx);
  E0 := Regs($80000008, 0, 0, 0);
  WsmCpuDecode(L0, L1, Zero, E0, E1, Zero, 0, I);
  Check('AuthenticAMD, сімейство 17h, модель 71h (розширені поля)',
    (VendorStr(I) = 'AuthenticAMD') and (I.Family = $17) and (I.Model = $71) and (I.Stepping = 0));

  { Кожна ознака рівня обов'язкова: зняття будь-якої з повного набору опускає рівень. }
  Full := (QWord(1) shl 35) - 1;
  Check('усі ознаки: рівень v4', WsmCpuLevel(Full) = 4);
  AllOk := True;
  for K := 0 to High(V3Need) do
    if WsmCpuLevel(Full and not V3Need[K]) <> 2 then
    begin
      AllOk := False;
      WriteLn('  ознака v3 N', K, ' не обов''язкова для рівня');
    end;
  Check('v3: кожна з восьми ознак обов''язкова (знята -> v2)', AllOk);
  AllOk := True;
  for K := 0 to High(V4Need) do
    if WsmCpuLevel(Full and not V4Need[K]) <> 3 then
    begin
      AllOk := False;
      WriteLn('  ознака v4 N', K, ' не обов''язкова для рівня');
    end;
  Check('v4: кожна з п''яти ознак AVX-512 обов''язкова (знята -> v3)', AllOk);
  AllOk := True;
  for K := 0 to High(V2Need) do
    if WsmCpuLevel(Full and not V2Need[K]) <> 1 then
    begin
      AllOk := False;
      WriteLn('  ознака v2 N', K, ' не обов''язкова для рівня');
    end;
  Check('v2: кожна з семи ознак обов''язкова (знята -> v1)', AllOk);
  Check('без довгого режиму рівень 0', WsmCpuLevel(Full and not WSM_CPU_LONGMODE) = 0);

{$IFDEF CPUX86_64}
  WsmCpuDetect(Live1);
  WsmCpuDetect(Live2);
  WriteLn('живий CPU: ', VendorStr(Live1), ' сімейство ', Live1.Family, ' модель ', Live1.Model,
    ' ступінь ', Live1.Stepping, ' рівень x86-64-v', Live1.Level);
  Check('живий CPUID: виробник не порожній', Live1.Vendor[0] <> #0);
  Check('живий CPUID: x86-64 має рівень не нижче v1', Live1.Level >= 1);
  Check('живий CPUID: повторне читання дає те саме',
    (Live1.Features = Live2.Features) and (Live1.Level = Live2.Level) and (Live1.Xcr0 = Live2.Xcr0));
  Check('живий CPUID: рівень v3 тягне AVX2', (Live1.Level < 3) or Has(Live1, WSM_CPU_AVX2));
  Check('живий CPUID: рівень v4 тягне AVX-512', (Live1.Level < 4) or Has(Live1, WSM_CPU_AVX512F));
{$ENDIF}

  WriteLn('Перевірок: ', Checks, '; помилок: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('WSM_CPU_SELFTEST_OK');
end.
