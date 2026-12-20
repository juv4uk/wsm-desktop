{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Один ╕ той самий hot-loop контракт у двох зб╕рках:
    baseline: чотири 128-bit SSE2 psubd на ╕терац╕ю;
    v3:       чотири 256-bit AVX2 vpsubd на ╕терац╕ю.

  Це явн╕ FPC asm-ядра, а не твердження про авто-векторизац╕ю FPC.
  Батьк╕вський wsm_cpu_bench збира╓ обидва вар╕анти з перев╕реними -Cp/-Op/-Cf,
  збер╕га╓ -al та objdump ╕ запуска╓ v3 лише п╕сля перев╕рки сп╕льного ISA CPU.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
{$asmmode intel}

program wsm_cpu_bench_child;

uses
  SysUtils;

{$IFDEF WSM_CPU_BENCH_V3}
const
  BenchVariant = 'v3';
  BenchLanes = 8;
{$ELSE}
const
  BenchVariant = 'baseline';
  BenchLanes = 4;
{$ENDIF}

function WsmCpuBenchHotLoop(Iterations: LongWord): LongInt; assembler;
asm
  mov ecx, Iterations
{$IFDEF WSM_CPU_BENCH_V3}
  vpxor ymm0, ymm0, ymm0
  vpxor ymm2, ymm2, ymm2
  vpxor ymm3, ymm3, ymm3
  vpxor ymm4, ymm4, ymm4
  vpcmpeqd ymm1, ymm1, ymm1
@1:
  vpsubd ymm0, ymm0, ymm1
  vpsubd ymm2, ymm2, ymm1
  vpsubd ymm3, ymm3, ymm1
  vpsubd ymm4, ymm4, ymm1
  dec ecx
  jnz @1
  vmovd @Result, xmm0
  vzeroupper
{$ELSE}
  pxor xmm0, xmm0
  pxor xmm2, xmm2
  pxor xmm3, xmm3
  pxor xmm4, xmm4
  pcmpeqd xmm1, xmm1
@1:
  psubd xmm0, xmm1
  psubd xmm2, xmm1
  psubd xmm3, xmm1
  psubd xmm4, xmm1
  dec ecx
  jnz @1
  movd @Result, xmm0
{$ENDIF}
end;

var
  Iterations: Int64;
  ParseError: Integer;
  StartedAt, FinishedAt: QWord;
  Checksum: LongInt;
begin
  if (ParamCount <> 2) or (ParamStr(1) <> '--sample') then
  begin
    WriteLn(StdErr, 'usage: wsm_cpu_bench_child --sample ITERATIONS');
    Halt(2);
  end;

  Val(ParamStr(2), Iterations, ParseError);
  if (ParseError <> 0) or (Iterations < 1) or
     (Iterations > 1000000000) then
  begin
    WriteLn(StdErr, 'ITERATIONS must be in 1..1000000000');
    Halt(2);
  end;

  StartedAt := GetTickCount64;
  Checksum := WsmCpuBenchHotLoop(LongWord(Iterations));
  FinishedAt := GetTickCount64;

  if Checksum <> LongInt(Iterations) then
  begin
    WriteLn(StdErr, 'hot-loop checksum mismatch');
    Halt(3);
  end;

  WriteLn('WSM_CPU_BENCH_RESULT|', BenchVariant, '|', BenchLanes, '|',
    Iterations, '|', FinishedAt - StartedAt, '|', Checksum);
end.
