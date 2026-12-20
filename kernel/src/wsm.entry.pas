{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  H5 (ADR 0033): ×È¦Ä ÑÄÒÁ ÎÁ ×ÂÕÄÏ×ÁÎÏÍÕ ÁÓÅÍÂÌÅÒ¦ FPC ÚÁÍ¦ÓÔØ ÏËÒÅÍÏÇÏ entry.s.
  ðÏÈÏÄÖÅÎÎÑ ÍÅÈÁÎ¦ÚÍÕ: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88, src/entry.s.

  _start ÏÔÒÉÍÕ¤ BootInfo × RDI, ÐÅÒÅÈÏÄÉÔØ ÎÁ ×ÌÁÓÎÉÊ ÓÔÅË 1 í¦â ¦ ×ÉËÌÉËÁ¤ KMain.
  ôÕÔ ÖÅ ËÌÁÄÅÔØÓÑ × ÓÅËÃ¦À .bootloader-config ÎÁÌÁÛÔÕ×ÁÎÎÑ ÚÁ×ÁÎÔÁÖÕ×ÁÞÁ; ÊÏÇÏ ÂÁÊÔÉ
  ÇÅÎÅÒÕ¤ build-uefi-image.sh ¦Ú ÚÁËÒ¦ÐÌÅÎÏÇÏ ÆÁÊÌÕ.
}
unit wsm.entry;

{$mode objfpc}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
{$asmmode intel}

interface

implementation

uses
  wsm.serial,
  wsm.hwreport,
  wsm.runtime,
  wsm.desktop,
  wsm.kernel_input,
  wsm.kernel_irq,
  wsm.rtc,
  wsm.kernel_virtio,
  wsm.kernel_ahci,
  wsm.kernel_nvme,
  wsm.kernel_xhci,
  wsm.kernel_disks,
  wsm_block_info,
  vy_os_types,
  vy_os,
  wsm.input;

const
  StackBytes = 1024 * 1024;
  BootConfigBytes = 133;

var
  Stack: array[0..StackBytes - 1] of Byte;
  SavedBootInfo: Pointer;
  BootConfig: array[0..BootConfigBytes - 1] of Byte = (
    {$I bootloader_config.inc}
  ); public name 'wsm_bootloader_config'; section '.bootloader-config';

procedure Stop;
begin
  asm
    cli
  @again:
    hlt
    jmp @again
  end;
end;

{ í¦ÓÔ ~ÛÁÒ -> RTC~. vy_clock ÐÉÔÁ¤ ÞÁÓ ÞÅÒÅÚ OsClockNow; Õ ÑÄÒ¦
  ÄÖÅÒÅÌÏ - CMOS. çÏÄÉÎÎÉË ÄÁ¤ ÌÉÛÅ ÇÏÄÉÎÉ Ê È×ÉÌÉÎÉ, ÒÅÛÔÉ ÎÅÍÁ¤ -
  ÔÏÍÕ ÎÕÌ¦ × Y/Mo/D/S ÞÅÓÎ¦: ÑÄÒÏ ÓÐÒÁ×Ä¦ §È ÎÅ ÚÎÁ¤. }
function KernelClock(out Y, Mo, D, H, Mi, S: LongInt): Boolean;
var
  Hour, Min: LongInt;
begin
  Y := 0; Mo := 0; D := 0; H := 0; Mi := 0; S := 0;
  Result := WsmRtcRead(Hour, Min);
  if Result then
  begin
    H := Hour;
    Mi := Min;
  end;
end;

procedure KMain; cdecl;
var
  Status: LongInt;
  StorageLine: AnsiString;
  StorageIdx: LongInt;
  Event: TWsmInputEvent;
  MovePending: Boolean;
  MoveX, MoveY: LongInt;
  ClockSeen: QWord;
  ClockY, ClockMo, ClockD, ClockH, ClockMi, ClockS: LongInt;
  MoveLogged: QWord;

  { òÕÈ ÍÉÛ¦ ÐÉÛÅÍÏ × ÐÏÒÔ ÎÅ ÞÁÓÔ¦ÛÅ Î¦Ö ÒÁÚ ÎÁ 200 ÔÁËÔ¦× (PIT 1000 çÃ, ÔÏÂÔÏ 0,2 Ó): ×É×¦Ä ËÏÖÎÏÇÏ
    ÐÁËÅÔÁ ÇÁÌØÍÕ¤ ËÕÒÓÏÒ. ïÓÔÁÎÎÑ ÐÏÚÉÃ¦Ñ ÚÁ×ÖÄÉ ÄÏÈÏÄÉÔØ. }
  procedure FlushMove;
  begin
    if not MovePending then
      Exit;
    MovePending := False;
    MoveLogged := WsmKernelIrqTicksRead;
    Say('WSM-K1 MOUSE x=');
    SayDec(MoveX);
    Say(' y=');
    SayDec(MoveY);
    Say(#10);
  end;

begin
  SerialInit;
  WsmRuntimeInit;
  { âÅÚ ÃØÏÇÏ vy_clock Õ ÑÄÒ¦ ÐÏËÁÚÕ×Á× ÂÉ ÎÕÌ¦: ÛÁÒ ÍÁ¤ ÄÖÅÒÅÌÏ ÞÁÓÕ,
    ÌÉÛÅ ÑËÝÏ ÊÏÇÏ Ð¦ÄÓÔÁ×ÉÌÉ. }
  OsSetClockHook(@KernelClock);
  { ÷¦ËÎÏ ~óÉÓÔÅÍÁ~ ÂÅÒÅ ÒÑÄÏË ÐÒÏ ÄÉÓË Ú×¦ÄÓÉ: ÑÄÒÏ ËÁÖÅ ÌÉÛÅ ÔÅ, ÝÏ ÄÏ×ÅÌÁ ÐÒÏÂÁ K6. }
  OsSetStorageHook(@WsmStorageLine);
  { ÷¦ËÎÏ ~äÉÓËÉ~ ÞÉÔÁ¤ ÓÅËÔÏÒÉ ÌÉÛÅ ÞÅÒÅÚ ÒÅ¤ÓÔÒ, ÑËÉÊ ÎÁÐÏ×ÎÀÀÔØ ÐÒÏÂÉ K6 Õ ×¦ÒÔÕÁÌØÎ¦Ê ÍÁÛÉÎ¦. }
  WsmKernelDisksInstall;
  { íÁÒËÅÒ ÄÌÑ ÐÒÉÊÍÁÌØÎ¦. íÁÌÏ Ð¦ÄÓÔÁ×ÉÔÉ ÄÖÅÒÅÌÏ - ÔÒÅÂÁ ÚÎÁÔÉ, ÝÏ
    ×ÏÎÏ ÷¶ääá´. ôÏÍÕ ÄÒÕËÕ¤ÍÏ ÔÅ, ÝÏ ÐÒÏÞÉÔÁÌÉ Ú CMOS: ÐÒÉÊÍÁÌØÎÑ
    ÐÅÒÅ×¦ÒÉÔØ, ÝÏ ÇÏÄÉÎÉ Ê È×ÉÌÉÎÉ × ÍÅÖÁÈ ¦ ÝÏ ÃÅ ÎÅ ÓÍ¦ÔÔÑ. }
  Say('WSM-K1 CLOCK source=rtc');
  if OsClockNow(ClockY, ClockMo, ClockD, ClockH, ClockMi, ClockS) then
  begin
    Say(' hh=');
    SayDec(QWord(ClockH));
    Say(' mm=');
    SayDec(QWord(ClockMi));
  end
  else
    Say(' hh=-1 mm=-1');
  Say(#10);
  Status := WsmDesktopInit(SavedBootInfo);
  if Status <> 0 then
  begin
    Say('WSM-K0 FRAME status=fail code=');
    SayDec(Status);
    Say(#10);
    Stop;
  end;

  { H1 is emitted before the stable K0 success marker. }
  WsmKernelHwReport(SavedBootInfo);
  Say('WSM-K0 FRAME status=ok'#10);

  Status := WsmKernelInputInit(SavedBootInfo);
  if Status <> 0 then
  begin
    Say('WSM-K1 FAIL input-init=');
    SayDec(Status);
    Say(#10);
    Stop;
  end;

  WsmDesktopInputReady;
  WsmKernelIrqInit;
  Say('WSM-K1 EXCEPTIONS=READY'#10);
  if WsmKernelIrqTimerSelfTest = 0 then
  begin
    Say('WSM-K1 FAIL timer'#10);
    Stop;
  end;
  Say('WSM-K1 TIMER=PASS'#10);

  if WsmKernelPs2Init = 0 then
  begin
    Say('WSM-K1 FAIL ps2-init'#10);
    Stop;
  end;
  WsmKernelIrqEnablePs2;
  Say('WSM-K1 INPUT=READY'#10);

  { K6: VirtIO-ÄÉÓË. ð¦ÓÌÑ ×ÓÔÁÎÏ×ÌÅÎÎÑ ÏÂÒÏÂÎÉË¦× ×ÉÎÑÔË¦×, ÝÏÂ ÚÂ¦Ê ÂÕ× ×ÉÄÎÏ ÍÁÒËÅÒÏÍ
    WSM-EXCEPTION, Á ÎÅ ÍÏ×ÞÁÚÎÉÍ ÐÅÒÅÚÁÐÕÓËÏÍ. ÷¦ÄÍÏ×Á ÐÒÏÂÉ ÎÅ ÚÕÐÉÎÑ¤ ÑÄÒÏ. }
  WsmKernelVirtioBlkProbe(SavedBootInfo);
  { K6: SATA. îÁ Æ¦ÚÉÞÎ¦Ê ÍÁÛÉÎ¦ ÌÉÛÅ ÏÇÌÑÄ ÒÅÇ¦ÓÔÒ¦×, Õ ×¦ÒÔÕÁÌØÎ¦Ê ÝÅ Ê ÞÉÔÁÎÎÑ ÓÅËÔÏÒ¦×. }
  WsmKernelAhciProbe(SavedBootInfo);
  { K6: NVMe. îÁ Æ¦ÚÉÞÎ¦Ê ÍÁÛÉÎ¦ ÌÉÛÅ ÏÇÌÑÄ ÒÅÇ¦ÓÔÒ¦×, Õ ×¦ÒÔÕÁÌØÎ¦Ê ÝÅ Ê ÞÉÔÁÎÎÑ ÓÅËÔÏÒÁ. }
  WsmKernelNvmeProbe(SavedBootInfo);
  WsmKernelXhciProbe(SavedBootInfo);
  { ôÅ, ÝÏ ÐÏÂÁÞÉÔØ ×¦ËÎÏ ~óÉÓÔÅÍÁ~: ÔÏÊ ÓÁÍÉÊ ÈÕË, ÑËÉÊ ×ÏÎÁ ×ÉËÌÉÞÅ. ðÒÉÊÍÁÌØÎÑ Ú×¦ÒÑ¤. }
  for StorageIdx := 0 to OsStorageLines - 1 do
  if OsStorageLine(StorageIdx, StorageLine) then
  begin
    Say('WSM-K6 WINDOW line=');
    Say(PAnsiChar(StorageLine));
    Say(''#10);
  end;
  { ôÅ, ÝÏ ÐÏËÁÖÅ ×¦ËÎÏ ~äÉÓËÉ~: Ô¦ ÓÁÍ¦ ÒÑÄËÉ ÐÅÒÅÇÌÑÄÕ, ÝÏ ÍÁÌÀ¤ ÐÒÏÇÒÁÍÁ. }
  WsmKernelDisksReport;

  MovePending := False;
  MoveLogged := 0;
  MoveX := 0;
  MoveY := 0;
  ClockSeen := 0;
  asm sti end;
  Say('WSM-K1 LOOP=READY'#10);
  while True do
  begin
    { ðÅÒÅÒÉ×ÁÎÎÑ ÔÁÊÍÅÒÁ ÂÕÄÉÔØ ÃÉËÌ ÝÏÍ¦Ì¦ÓÅËÕÎÄÉ; ÇÏÄÉÎÎÉË ÞÉÔÁ¤ÍÏ ÒÁÚ ÎÁ ÓÅËÕÎÄÕ. }
    if WsmKernelIrqTicksRead - ClockSeen >= 1000 then
    begin
      ClockSeen := WsmKernelIrqTicksRead;
      WsmDesktopTick;
    end;
    { ðÅÒÅ×¦ÒËÁ ÞÅÒÇÉ Ú ×ÉÍËÎÅÎÉÍÉ ÐÅÒÅÒÉ×ÁÎÎÑÍÉ: sti ÏÄÒÁÚÕ ÐÅÒÅÄ hlt ÎÅ ÄÁ¤
      ÐÒÏÐÕÓÔÉÔÉ ÂÁÊÔ, ÝÏ ÐÒÉÊÛÏ× Í¦Ö ÐÅÒÅ×¦ÒËÏÀ ÔÁ ÓÎÏÍ. }
    asm cli end;
    if WsmKernelInputPoll(Event) <> 0 then
    begin
      asm sti end;
      WsmDesktopEvent(Event);
      if Event.Kind <> WSM_EV_MOUSE_MOVE then
        FlushMove;
      case Event.Kind of
        WSM_EV_KEY:
          Say('WSM-K1 KEY'#10);
        WSM_EV_MOUSE_MOVE:
          begin
            MovePending := True;
            MoveX := Event.X;
            MoveY := Event.Y;
          end;
        WSM_EV_MOUSE_DOWN:
          begin
            Say('WSM-K1 BUTTON'#10);
            Say('WSM-K1 BUTTON_DOWN'#10);
          end;
        WSM_EV_MOUSE_UP:
          begin
            Say('WSM-K1 BUTTON'#10);
            Say('WSM-K1 BUTTON_UP'#10);
          end;
        WSM_EV_MOUSE_MENU:
          Say('WSM-K1 BUTTON_MENU'#10);
      end;
      WsmKernelInputDrawCursor;
      if WsmKernelIrqTicksRead - MoveLogged >= 200 then
        FlushMove;
    end
    else if MovePending and (WsmKernelIrqTicksRead - MoveLogged >= 200) then
    begin
      asm sti end;
      FlushMove;
    end
    else
      asm
        sti
        hlt
      end;
  end;
end;

procedure WsmStart; assembler; nostackframe; public name '_start';
asm
  cli
  mov qword ptr [rip + SavedBootInfo], rdi
  // îÅ ÐÏËÌÁÄÁ¤ÍÏÓØ ÎÁ ×ÉÒ¦×ÎÀ×ÁÎÎÑ Ê ÔÒÉ×ÁÌ¦ÓÔØ ÓÔÅËÁ, Ú ÑËÉÍ ÐÒÉÊÛÌÉ.
  lea rax, [rip + Stack]
  add rax, StackBytes
  and rax, -16
  mov rsp, rax
  xor rbp, rbp
  call KMain
@hang:
  hlt
  jmp @hang
end;

end.
