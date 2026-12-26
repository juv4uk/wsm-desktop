{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Один і той самий hot-loop контракт у двох збірках:
    baseline: чотири 128-bit SSE2 psubd на ітерацію;
    v3:       чотири 256-bit AVX2 vpsubd на ітерацію.

  Це явні FPC asm-ядра, а не твердження про авто-векторизацію FPC.
  Батьківський wsm_cpu_bench збирає обидва варіанти з перевіреними -Cp/-Op/-Cf,
  зберігає -al та objdump і запускає v3 лише після перевірки спільного ISA CPU.
}
{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}
{$asmmode intel}

program wsm_cpu_bench_child;

uses
  SysUtils, cwstring;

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
  ParseError: LongInt;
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
