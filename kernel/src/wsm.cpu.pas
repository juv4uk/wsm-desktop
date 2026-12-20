{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Знання системи про процесор (ADR 0033, етап H0).

  Усе, що система й пакетний менеджер знають про зал╕зо, почина╓ться тут: зв╕дки
  беруться факти про CPU ╕ як з них виводиться р╕вень набору ╕нструкц╕й
  (x86-64-v1..v4), за яким менеджер вибира╓ вар╕ант пакета.

  Два шари:
    * WsmCpuid ╕ WsmXgetbv0 читають зал╕зо; це вбудований асемблер FPC (блок asm),
      без окремих .s-файл╕в ╕ без RTL;
    * WsmCpuDecode ╕ WsmCpuLevel чист╕: беруть уже прочитан╕ рег╕стри й н╕чого не
      читають, тому перев╕ряються на синтетичних даних без потреби в конкретному CPU.

  Дов╕ряти самому CPUID не можна: AVX ╕ AVX-512 придатн╕, лише коли ОС вв╕мкнула
  збереження ╖хнього стану (XCR0). Тому кожне розширення з векторним станом
  вважа╓ться доступним лише разом ╕з в╕дпов╕дними б╕тами XCR0.

  Без SysUtils, рядк╕в ╕ винятк╕в: модуль придатний до freestanding-зб╕рки ядра. }
unit wsm.cpu;
{$mode objfpc}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
{$asmmode intel}
interface

type
  TWsmCpuidRegs = record
    Eax, Ebx, Ecx, Edx: LongWord;
  end;

  { Наб╕р ознак як QWord-маска: set з понад 32 елемент╕в FPC збира╓ викликами RTL,
    а в ядр╕ RTL нема╓. }
  TWsmCpuFeatures = QWord;

  TWsmCpuInfo = record
    Vendor: array[0..11] of Char;
    MaxLeaf, MaxExtLeaf: LongWord;
    Family, Model, Stepping: LongWord;
    Features: TWsmCpuFeatures;
    { 0 = нижче x86-64-v1; 1..4 = x86-64-v1..v4 }
    Level: Byte;
    Xcr0: QWord;
  end;

const
  WSM_CPU_SSE2 = QWord(1) shl 0;
  WSM_CPU_SSE3 = QWord(1) shl 1;
  WSM_CPU_SSSE3 = QWord(1) shl 2;
  WSM_CPU_SSE41 = QWord(1) shl 3;
  WSM_CPU_SSE42 = QWord(1) shl 4;
  WSM_CPU_POPCNT = QWord(1) shl 5;
  WSM_CPU_CX16 = QWord(1) shl 6;
  WSM_CPU_LAHF = QWord(1) shl 7;
  WSM_CPU_AVX = QWord(1) shl 8;
  WSM_CPU_AVX2 = QWord(1) shl 9;
  WSM_CPU_FMA = QWord(1) shl 10;
  WSM_CPU_BMI1 = QWord(1) shl 11;
  WSM_CPU_BMI2 = QWord(1) shl 12;
  WSM_CPU_LZCNT = QWord(1) shl 13;
  WSM_CPU_MOVBE = QWord(1) shl 14;
  WSM_CPU_F16C = QWord(1) shl 15;
  WSM_CPU_AES = QWord(1) shl 16;
  WSM_CPU_PCLMUL = QWord(1) shl 17;
  WSM_CPU_RDRAND = QWord(1) shl 18;
  WSM_CPU_RDSEED = QWord(1) shl 19;
  WSM_CPU_SHA = QWord(1) shl 20;
  WSM_CPU_ADX = QWord(1) shl 21;
  WSM_CPU_AVX512F = QWord(1) shl 22;
  WSM_CPU_AVX512DQ = QWord(1) shl 23;
  WSM_CPU_AVX512CD = QWord(1) shl 24;
  WSM_CPU_AVX512BW = QWord(1) shl 25;
  WSM_CPU_AVX512VL = QWord(1) shl 26;
  WSM_CPU_XSAVE = QWord(1) shl 27;
  WSM_CPU_NX = QWord(1) shl 28;
  WSM_CPU_PAGE1G = QWord(1) shl 29;
  WSM_CPU_RDTSCP = QWord(1) shl 30;
  WSM_CPU_SYSCALL = QWord(1) shl 31;
  WSM_CPU_INVTSC = QWord(1) shl 32;
  WSM_CPU_HYPERVISOR = QWord(1) shl 33;
  WSM_CPU_LONGMODE = QWord(1) shl 34;

{ Читання зал╕за: вбудований асемблер FPC. Виконуються лише на x86-64. }
procedure WsmCpuid(Leaf, Sub: LongWord; out R: TWsmCpuidRegs);
{ XCR0. Викликати лише коли OSXSAVE встановлено, ╕накше процесор вида╓ #UD. }
function WsmXgetbv0: QWord;

{ Збира╓ факти про процесор з реального зал╕за. }
procedure WsmCpuDetect(out Info: TWsmCpuInfo);

{ Чисте декодування вже прочитаних рег╕стр╕в. L0/L1/L7 це листи 0, 1, 7,
  EX0/EX1/EX7 це 80000000h, 80000001h, 80000007h. Якщо старший лист не п╕дтримано,
  в╕дпов╕дн╕ рег╕стри ╕гноруються. }
procedure WsmCpuDecode(const L0, L1, L7, EX0, EX1, EX7: TWsmCpuidRegs; Xcr0: QWord;
  out Info: TWsmCpuInfo);

{ x86-64-v1..v4 за набором ознак; 0, якщо нема╓ нав╕ть SSE2 ╕ довгого режиму. }
function WsmCpuLevel(F: TWsmCpuFeatures): Byte;

implementation

procedure WsmCpuid(Leaf, Sub: LongWord; out R: TWsmCpuidRegs);
var
  Ra, Rb, Rc, Rd: LongWord;
begin
  asm
    mov eax, Leaf
    mov ecx, Sub
    cpuid
    mov Ra, eax
    mov Rb, ebx
    mov Rc, ecx
    mov Rd, edx
  end ['EAX', 'EBX', 'ECX', 'EDX'];
  R.Eax := Ra;
  R.Ebx := Rb;
  R.Ecx := Rc;
  R.Edx := Rd;
end;

function WsmXgetbv0: QWord;
var
  Lo, Hi: LongWord;
begin
  asm
    xor ecx, ecx
    xgetbv
    mov Lo, eax
    mov Hi, edx
  end ['EAX', 'ECX', 'EDX'];
  Result := (QWord(Hi) shl 32) or Lo;
end;

function Bit(V: LongWord; N: Integer): Boolean;
begin
  Result := ((V shr N) and 1) <> 0;
end;

procedure PutVendor(var Info: TWsmCpuInfo; const L0: TWsmCpuidRegs);
var
  K: Integer;
begin
  for K := 0 to 3 do
  begin
    Info.Vendor[K] := Char((L0.Ebx shr (8 * K)) and $FF);
    Info.Vendor[4 + K] := Char((L0.Edx shr (8 * K)) and $FF);
    Info.Vendor[8 + K] := Char((L0.Ecx shr (8 * K)) and $FF);
  end;
end;

procedure WsmCpuDecode(const L0, L1, L7, EX0, EX1, EX7: TWsmCpuidRegs; Xcr0: QWord;
  out Info: TWsmCpuInfo);
var
  F: TWsmCpuFeatures;
  AvxOk, Avx512Ok, HasL7, HasE1, HasE7: Boolean;
  BaseFam, ExtFam, BaseMod, ExtMod: LongWord;
  K: Integer;
begin
  for K := 0 to 11 do
    Info.Vendor[K] := #0;
  Info.MaxLeaf := L0.Eax;
  Info.MaxExtLeaf := EX0.Eax;
  Info.Xcr0 := Xcr0;
  PutVendor(Info, L0);

  HasL7 := L0.Eax >= 7;
  HasE1 := EX0.Eax >= $80000001;
  HasE7 := EX0.Eax >= $80000007;

  BaseFam := (L1.Eax shr 8) and $F;
  ExtFam := (L1.Eax shr 20) and $FF;
  BaseMod := (L1.Eax shr 4) and $F;
  ExtMod := (L1.Eax shr 16) and $F;
  Info.Family := BaseFam;
  if BaseFam = $F then
    Info.Family := BaseFam + ExtFam;
  Info.Model := BaseMod;
  if (BaseFam = 6) or (BaseFam = $F) then
    Info.Model := BaseMod + (ExtMod shl 4);
  Info.Stepping := L1.Eax and $F;

  F := 0;
  if Bit(L1.Edx, 26) then F := F or WSM_CPU_SSE2;
  if Bit(L1.Ecx, 0) then F := F or WSM_CPU_SSE3;
  if Bit(L1.Ecx, 9) then F := F or WSM_CPU_SSSE3;
  if Bit(L1.Ecx, 13) then F := F or WSM_CPU_CX16;
  if Bit(L1.Ecx, 19) then F := F or WSM_CPU_SSE41;
  if Bit(L1.Ecx, 20) then F := F or WSM_CPU_SSE42;
  if Bit(L1.Ecx, 22) then F := F or WSM_CPU_MOVBE;
  if Bit(L1.Ecx, 23) then F := F or WSM_CPU_POPCNT;
  if Bit(L1.Ecx, 25) then F := F or WSM_CPU_AES;
  if Bit(L1.Ecx, 1) then F := F or WSM_CPU_PCLMUL;
  if Bit(L1.Ecx, 26) then F := F or WSM_CPU_XSAVE;
  if Bit(L1.Ecx, 30) then F := F or WSM_CPU_RDRAND;
  if Bit(L1.Ecx, 31) then F := F or WSM_CPU_HYPERVISOR;

  { Векторний стан: лише з дозволу ОС (OSXSAVE ╕ б╕ти XCR0). }
  AvxOk := Bit(L1.Ecx, 26) and Bit(L1.Ecx, 27) and Bit(L1.Ecx, 28) and ((Xcr0 and 6) = 6);
  Avx512Ok := AvxOk and ((Xcr0 and $E6) = $E6);
  if AvxOk then
  begin
    F := F or WSM_CPU_AVX;
    if Bit(L1.Ecx, 12) then F := F or WSM_CPU_FMA;
    if Bit(L1.Ecx, 29) then F := F or WSM_CPU_F16C;
  end;

  if HasL7 then
  begin
    if Bit(L7.Ebx, 3) then F := F or WSM_CPU_BMI1;
    if Bit(L7.Ebx, 8) then F := F or WSM_CPU_BMI2;
    if Bit(L7.Ebx, 18) then F := F or WSM_CPU_RDSEED;
    if Bit(L7.Ebx, 19) then F := F or WSM_CPU_ADX;
    if Bit(L7.Ebx, 29) then F := F or WSM_CPU_SHA;
    if AvxOk and Bit(L7.Ebx, 5) then F := F or WSM_CPU_AVX2;
    if Avx512Ok then
    begin
      if Bit(L7.Ebx, 16) then F := F or WSM_CPU_AVX512F;
      if Bit(L7.Ebx, 17) then F := F or WSM_CPU_AVX512DQ;
      if Bit(L7.Ebx, 28) then F := F or WSM_CPU_AVX512CD;
      if Bit(L7.Ebx, 30) then F := F or WSM_CPU_AVX512BW;
      if Bit(L7.Ebx, 31) then F := F or WSM_CPU_AVX512VL;
    end;
  end;

  if HasE1 then
  begin
    if Bit(EX1.Ecx, 0) then F := F or WSM_CPU_LAHF;
    if Bit(EX1.Ecx, 5) then F := F or WSM_CPU_LZCNT;
    if Bit(EX1.Edx, 11) then F := F or WSM_CPU_SYSCALL;
    if Bit(EX1.Edx, 20) then F := F or WSM_CPU_NX;
    if Bit(EX1.Edx, 26) then F := F or WSM_CPU_PAGE1G;
    if Bit(EX1.Edx, 27) then F := F or WSM_CPU_RDTSCP;
    if Bit(EX1.Edx, 29) then F := F or WSM_CPU_LONGMODE;
  end;
  if HasE7 and Bit(EX7.Edx, 8) then
    F := F or WSM_CPU_INVTSC;

  Info.Features := F;
  Info.Level := WsmCpuLevel(F);
end;

function WsmCpuLevel(F: TWsmCpuFeatures): Byte;
const
  V1 = WSM_CPU_SSE2 or WSM_CPU_LONGMODE;
  V2 = V1 or WSM_CPU_CX16 or WSM_CPU_LAHF or WSM_CPU_POPCNT or WSM_CPU_SSE3 or
    WSM_CPU_SSSE3 or WSM_CPU_SSE41 or WSM_CPU_SSE42;
  V3 = V2 or WSM_CPU_AVX or WSM_CPU_AVX2 or WSM_CPU_BMI1 or WSM_CPU_BMI2 or
    WSM_CPU_F16C or WSM_CPU_FMA or WSM_CPU_LZCNT or WSM_CPU_MOVBE;
  V4 = V3 or WSM_CPU_AVX512F or WSM_CPU_AVX512BW or WSM_CPU_AVX512CD or
    WSM_CPU_AVX512DQ or WSM_CPU_AVX512VL;
begin
  Result := 0;
  if (F and V1) = V1 then Result := 1 else Exit;
  if (F and V2) = V2 then Result := 2 else Exit;
  if (F and V3) = V3 then Result := 3 else Exit;
  if (F and V4) = V4 then Result := 4;
end;

procedure WsmCpuDetect(out Info: TWsmCpuInfo);
var
  L0, L1, L7, EX0, EX1, EX7, Z: TWsmCpuidRegs;
  Xcr0: QWord;
begin
  Z.Eax := 0; Z.Ebx := 0; Z.Ecx := 0; Z.Edx := 0;
  L1 := Z; L7 := Z; EX1 := Z; EX7 := Z;
  WsmCpuid(0, 0, L0);
  WsmCpuid($80000000, 0, EX0);
  if L0.Eax >= 1 then WsmCpuid(1, 0, L1);
  if L0.Eax >= 7 then WsmCpuid(7, 0, L7);
  if EX0.Eax >= $80000001 then WsmCpuid($80000001, 0, EX1);
  if EX0.Eax >= $80000007 then WsmCpuid($80000007, 0, EX7);
  Xcr0 := 0;
  if Bit(L1.Ecx, 27) then
    Xcr0 := WsmXgetbv0;
  WsmCpuDecode(L0, L1, L7, EX0, EX1, EX7, Xcr0, Info);
end;

end.
