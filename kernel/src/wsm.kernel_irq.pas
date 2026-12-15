{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Походження: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88,
  src/runtime.s (IRQ0/IDT/PIC/PIT) і src/drivers.s (PS/2 controller); зовнішні
  символи реалізовані у kernel/src/irq.s. }
unit wsm.kernel_irq;

{$mode objfpc}{$H+}{$J-}

interface

function WsmKernelIrqInit: LongInt; cdecl; external name 'wsm_irq_init';
function WsmKernelIrqEnablePs2: LongInt; cdecl; external name 'wsm_irq_enable_ps2';
function WsmKernelIrqTimerSelfTest: LongInt; cdecl; external name 'wsm_irq_timer_selftest';
function WsmKernelIrqPopRaw(out Raw: LongInt): LongInt; cdecl; external name 'wsm_irq_pop_raw';
function WsmKernelIrqTicks: QWord; cdecl; external name 'wsm_irq_ticks_read';
function WsmKernelIrqRawDropped: QWord; cdecl; external name 'wsm_irq_raw_dropped_read';
function WsmKernelPs2Init: LongInt; cdecl; external name 'wsm_ps2_init';

implementation

end.
