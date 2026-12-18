{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.cpu (ADR 0033, H0): чисте декодування на синтетичних рег╕страх ╕ одне
  живе читання CPUID реально╖ машини. Синтетичн╕ вектори не залежать в╕д CPU, на якому
  йде перев╕рка; живе читання перев╕ря╓ лише внутр╕шню узгоджен╕сть. }
program wsm_cpu_selftest;
{$mode objfpc}{$H+}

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
  { "Skylake-S": Intel, AVX2, без AVX-512 (машина власника Gigabyte H170 з i5-6400). }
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
  Check(#$D7#$C9#$D2#$CF#$C2#$CE#$C9#$CB' GenuineIntel', VendorStr(I) = 'GenuineIntel');
  Check(#$D3#$A6#$CD#$C5#$CA#$D3#$D4#$D7#$CF' 6, '#$CD#$CF#$C4#$C5#$CC#$D8' 5E, '#$D3#$D4#$D5#$D0#$A6#$CE#$D8' 3 (Skylake-S)',
    (I.Family = 6) and (I.Model = $5E) and (I.Stepping = 3));
  Check('Skylake-S: '#$D2#$A6#$D7#$C5#$CE#$D8' x86-64-v3', I.Level = 3);
  Check('Skylake-S: AVX2, BMI2, FMA, MOVBE, LZCNT '#$A4,
    Has(I, WSM_CPU_AVX2 or WSM_CPU_BMI2 or WSM_CPU_FMA or WSM_CPU_MOVBE or WSM_CPU_LZCNT));
  Check('Skylake-S: AVX-512 '#$CE#$C5#$CD#$C1#$A4, (I.Features and WSM_CPU_AVX512F) = 0);
  Check('Skylake-S: '#$A6#$CE#$D7#$C1#$D2#$A6#$C1#$CE#$D4#$CE#$C9#$CA' TSC '#$A6' RDTSCP', Has(I, WSM_CPU_INVTSC or WSM_CPU_RDTSCP));

  WsmCpuDecode(L0, L1, L7, E0, E1, E7, 3, I);
  Check(#$EF#$F3' '#$CE#$C5' '#$D7#$CD#$C9#$CB#$C1#$A4' AVX (XCR0=3): AVX '#$A6' AVX2 '#$CE#$C5' '#$CF#$C7#$CF#$CC#$CF#$DB#$D5#$C0#$D4#$D8#$D3#$D1,
    (I.Features and (WSM_CPU_AVX or WSM_CPU_AVX2 or WSM_CPU_FMA or WSM_CPU_F16C)) = 0);
  Check(#$EF#$F3' '#$CE#$C5' '#$D7#$CD#$C9#$CB#$C1#$A4' AVX: '#$D2#$A6#$D7#$C5#$CE#$D8' '#$D0#$C1#$C4#$C1#$A4' '#$C4#$CF' v2', I.Level = 2);

  L7 := Regs(0, Skl7 and not LongWord(1 shl 8), 0, 0);
  WsmCpuDecode(L0, L1, L7, E0, E1, E7, 7, I);
  Check(#$C2#$C5#$DA' BMI2 '#$D2#$A6#$D7#$C5#$CE#$D8' v2, '#$CE#$C5' v3', I.Level = 2);

  L7 := Regs(0, Skl7 or Avx512Ebx, 0, 0);
  WsmCpuDecode(L0, L1, L7, E0, E1, E7, $E7, I);
  Check('AVX-512 '#$DA' XCR0=E7: '#$D2#$A6#$D7#$C5#$CE#$D8' v4', (I.Level = 4) and Has(I, WSM_CPU_AVX512F));
  WsmCpuDecode(L0, L1, L7, E0, E1, E7, 7, I);
  Check('AVX-512 '#$C2#$C5#$DA' '#$C4#$CF#$DA#$D7#$CF#$CC#$D5' '#$EF#$F3' (XCR0=7): '#$CE#$C5' '#$CF#$C7#$CF#$CC#$CF#$DB#$D5#$A4#$D4#$D8#$D3#$D1', '#$D2#$A6#$D7#$C5#$CE#$D8' v3',
    (I.Level = 3) and ((I.Features and WSM_CPU_AVX512F) = 0));

  L0 := Regs(4, $756E6547, $6C65746E, $49656E69);
  WsmCpuDecode(L0, L1, L7, E0, E1, E7, 7, I);
  Check(#$CC#$C9#$D3#$D4' 7 '#$CE#$C5' '#$D0#$A6#$C4#$D4#$D2#$C9#$CD#$C1#$CE#$CF': '#$CA#$CF#$C7#$CF' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$C9' '#$A6#$C7#$CE#$CF#$D2#$D5#$C0#$D4#$D8#$D3#$D1' ('#$CE#$C5#$CD#$C1#$A4' AVX2/BMI)',
    ((I.Features and (WSM_CPU_AVX2 or WSM_CPU_BMI1 or WSM_CPU_BMI2)) = 0) and (I.Level = 2));

  L0 := Regs($16, $756E6547, $6C65746E, $49656E69);
  L1 := Regs($00000F00, 0, 0, Leaf1Edx);
  WsmCpuDecode(L0, L1, Zero, E0, E1, Zero, 0, I);
  Check(#$C7#$CF#$CC#$C9#$CA' x86-64 ('#$CC#$C9#$DB#$C5' SSE2 '#$A6' '#$C4#$CF#$D7#$C7#$C9#$CA' '#$D2#$C5#$D6#$C9#$CD'): '#$D2#$A6#$D7#$C5#$CE#$D8' v1', I.Level = 1);

  L1 := Regs($00000F00, 0, 0, 0);
  WsmCpuDecode(L0, L1, Zero, E0, E1, Zero, 0, I);
  Check(#$C2#$C5#$DA' SSE2: '#$CE#$C9#$D6#$DE#$C5' v1 ('#$D2#$A6#$D7#$C5#$CE#$D8' 0)', I.Level = 0);

  L1 := Regs($00000F00, 0, 0, Leaf1Edx);
  E0 := Regs($80000000, 0, 0, 0);
  WsmCpuDecode(L0, L1, Zero, E0, E1, Zero, 0, I);
  Check(#$C2#$C5#$DA' '#$D2#$CF#$DA#$DB#$C9#$D2#$C5#$CE#$C9#$C8' '#$CC#$C9#$D3#$D4#$A6#$D7' '#$C4#$CF#$D7#$C7#$C9#$CA' '#$D2#$C5#$D6#$C9#$CD' '#$CE#$C5' '#$C4#$CF#$D7#$C5#$C4#$C5#$CE#$CF': '#$D2#$A6#$D7#$C5#$CE#$D8' 0', I.Level = 0);

  L0 := Regs($10, $68747541, $444D4163, $69746E65);
  L1 := Regs($00870F10, 0, 0, Leaf1Edx);
  E0 := Regs($80000008, 0, 0, 0);
  WsmCpuDecode(L0, L1, Zero, E0, E1, Zero, 0, I);
  Check('AuthenticAMD, '#$D3#$A6#$CD#$C5#$CA#$D3#$D4#$D7#$CF' 17h, '#$CD#$CF#$C4#$C5#$CC#$D8' 71h ('#$D2#$CF#$DA#$DB#$C9#$D2#$C5#$CE#$A6' '#$D0#$CF#$CC#$D1')',
    (VendorStr(I) = 'AuthenticAMD') and (I.Family = $17) and (I.Model = $71) and (I.Stepping = 0));

  { Кожна ознака р╕вня обов'язкова: зняття будь-яко╖ з повного набору опуска╓ р╕вень. }
  Full := (QWord(1) shl 35) - 1;
  Check(#$D5#$D3#$A6' '#$CF#$DA#$CE#$C1#$CB#$C9': '#$D2#$A6#$D7#$C5#$CE#$D8' v4', WsmCpuLevel(Full) = 4);
  AllOk := True;
  for K := 0 to High(V3Need) do
    if WsmCpuLevel(Full and not V3Need[K]) <> 2 then
    begin
      AllOk := False;
      WriteLn('  '#$CF#$DA#$CE#$C1#$CB#$C1' v3 '#$4E#$6F, K, ' '#$CE#$C5' '#$CF#$C2#$CF#$D7''''''#$D1#$DA#$CB#$CF#$D7#$C1' '#$C4#$CC#$D1' '#$D2#$A6#$D7#$CE#$D1);
    end;
  Check('v3: '#$CB#$CF#$D6#$CE#$C1' '#$DA' '#$D7#$CF#$D3#$D8#$CD#$C9' '#$CF#$DA#$CE#$C1#$CB' '#$CF#$C2#$CF#$D7''''''#$D1#$DA#$CB#$CF#$D7#$C1' ('#$DA#$CE#$D1#$D4#$C1' -> v2)', AllOk);
  AllOk := True;
  for K := 0 to High(V4Need) do
    if WsmCpuLevel(Full and not V4Need[K]) <> 3 then
    begin
      AllOk := False;
      WriteLn('  '#$CF#$DA#$CE#$C1#$CB#$C1' v4 '#$4E#$6F, K, ' '#$CE#$C5' '#$CF#$C2#$CF#$D7''''''#$D1#$DA#$CB#$CF#$D7#$C1' '#$C4#$CC#$D1' '#$D2#$A6#$D7#$CE#$D1);
    end;
  Check('v4: '#$CB#$CF#$D6#$CE#$C1' '#$DA' '#$D0''''''#$D1#$D4#$C9' '#$CF#$DA#$CE#$C1#$CB' AVX-512 '#$CF#$C2#$CF#$D7''''''#$D1#$DA#$CB#$CF#$D7#$C1' ('#$DA#$CE#$D1#$D4#$C1' -> v3)', AllOk);
  AllOk := True;
  for K := 0 to High(V2Need) do
    if WsmCpuLevel(Full and not V2Need[K]) <> 1 then
    begin
      AllOk := False;
      WriteLn('  '#$CF#$DA#$CE#$C1#$CB#$C1' v2 '#$4E#$6F, K, ' '#$CE#$C5' '#$CF#$C2#$CF#$D7''''''#$D1#$DA#$CB#$CF#$D7#$C1' '#$C4#$CC#$D1' '#$D2#$A6#$D7#$CE#$D1);
    end;
  Check('v2: '#$CB#$CF#$D6#$CE#$C1' '#$DA' '#$D3#$C5#$CD#$C9' '#$CF#$DA#$CE#$C1#$CB' '#$CF#$C2#$CF#$D7''''''#$D1#$DA#$CB#$CF#$D7#$C1' ('#$DA#$CE#$D1#$D4#$C1' -> v1)', AllOk);
  Check(#$C2#$C5#$DA' '#$C4#$CF#$D7#$C7#$CF#$C7#$CF' '#$D2#$C5#$D6#$C9#$CD#$D5' '#$D2#$A6#$D7#$C5#$CE#$D8' 0', WsmCpuLevel(Full and not WSM_CPU_LONGMODE) = 0);

{$IFDEF CPUX86_64}
  WsmCpuDetect(Live1);
  WsmCpuDetect(Live2);
  WriteLn(#$D6#$C9#$D7#$C9#$CA' CPU: ', VendorStr(Live1), ' '#$D3#$A6#$CD#$C5#$CA#$D3#$D4#$D7#$CF' ', Live1.Family, ' '#$CD#$CF#$C4#$C5#$CC#$D8' ', Live1.Model,
    ' '#$D3#$D4#$D5#$D0#$A6#$CE#$D8' ', Live1.Stepping, ' '#$D2#$A6#$D7#$C5#$CE#$D8' x86-64-v', Live1.Level);
  Check(#$D6#$C9#$D7#$C9#$CA' CPUID: '#$D7#$C9#$D2#$CF#$C2#$CE#$C9#$CB' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA, Live1.Vendor[0] <> #0);
  Check(#$D6#$C9#$D7#$C9#$CA' CPUID: x86-64 '#$CD#$C1#$A4' '#$D2#$A6#$D7#$C5#$CE#$D8' '#$CE#$C5' '#$CE#$C9#$D6#$DE#$C5' v1', Live1.Level >= 1);
  Check(#$D6#$C9#$D7#$C9#$CA' CPUID: '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$C4#$C1#$A4' '#$D4#$C5' '#$D3#$C1#$CD#$C5,
    (Live1.Features = Live2.Features) and (Live1.Level = Live2.Level) and (Live1.Xcr0 = Live2.Xcr0));
  Check(#$D6#$C9#$D7#$C9#$CA' CPUID: '#$D2#$A6#$D7#$C5#$CE#$D8' v3 '#$D4#$D1#$C7#$CE#$C5' AVX2', (Live1.Level < 3) or Has(Live1, WSM_CPU_AVX2));
  Check(#$D6#$C9#$D7#$C9#$CA' CPUID: '#$D2#$A6#$D7#$C5#$CE#$D8' v4 '#$D4#$D1#$C7#$CE#$C5' AVX-512', (Live1.Level < 4) or Has(Live1, WSM_CPU_AVX512F));
{$ENDIF}

  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, '; '#$D0#$CF#$CD#$C9#$CC#$CF#$CB': ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('WSM_CPU_SELFTEST_OK');
end.
