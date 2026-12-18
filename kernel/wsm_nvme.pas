{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: NVMe лише для читання, freestanding FPC-зр[U+2555]з.

  Нав[U+2555]що: на машин[U+2555] власника (Gigabyte H170) системний диск Kingston SNV2S1000G це NVMe.
  Модуль в[U+2555]дпов[U+2555]да[U+2553] за клас PCI 01:08:02 [U+2555] за можливост[U+2555], як[U+2555] контролер сам оголошу[U+2553]
  (рег[U+2555]стри CAP [U+2555] VS, в[U+2555]дпов[U+2555]дь Identify), а не за вендора: окрем[U+2555] виробники й модел[U+2555] тут не
  вгадуються. Усе, чого контролер не пооб[U+2555]цяв, в[U+2555]дхиля[U+2553]ться, а не обходиться.

  Два р[U+2555]вн[U+2555], щоб на справжньому зал[U+2555]з[U+2555] н[U+2555]чого не зм[U+2555]нювати без потреби:
    1. Огляд (WsmNvmeInventory): ЛИШЕ читання рег[U+2555]стр[U+2555]в керування. Н[U+2555]чого не вмика[U+2553], не
       пише й не ч[U+2555]па[U+2553] PCI-команду. Каже верс[U+2555]ю, меж[U+2555] черг, таймаут готовност[U+2555], стан
       CC.EN/CSTS.RDY [U+2555] чи контролер уже в авар[U+2555]йному стан[U+2555].
    2. Робота (WsmNvmeOpen): вимика[U+2553] контролер (CC.EN = 0), ставить власн[U+2555] адм[U+2555]н-черги,
       вмика[U+2553] його, робить Identify, створю[U+2553] одну пару черг вводу-виводу й чита[U+2553] сектор.
       Це ЗМ[U+2564]НЮ[U+2562] стан контролера: прошивка, що вже ним користу[U+2553]ться, втратить його.
       Тому ядро виклика[U+2553] це лише у в[U+2555]ртуальн[U+2555]й машин[U+2555]; на ф[U+2555]зичному зал[U+2555]з[U+2555] це справа
       власника з чекл[U+2555]стом.

  Лише читання за побудовою. Дозволен[U+2555] команди (перев[U+2555]ряються перед кожною в[U+2555]дправкою):
    адм[U+2555]н-черга:  Identify ($06), Create I/O CQ ($05), Create I/O SQ ($01),
                  Delete I/O SQ ($00), Delete I/O CQ ($04)
    черга вводу-виводу: Read ($02)
  Команди Write, Write Zeroes, Dataset Management, Format NVM, Sanitize, Firmware,
  Security та [U+2555]нш[U+2555], що зм[U+2555]нюють нос[U+2555]й, у модул[U+2555] в[U+2555]дсутн[U+2555], а в[U+2555]дправка будь-чого поза
  цим перел[U+2555]ком в[U+2555]дхиля[U+2553]ться ще до запису в чергу. Увага: код $01 це Create I/O SQ в
  адм[U+2555]н-черз[U+2555] й Write у черз[U+2555] вводу-виводу; тому дозв[U+2555]л залежить в[U+2555]д черги.

  Не доведено цим модулем: повед[U+2555]нка справжнього контролера Kingston, к[U+2555]лька простор[U+2555]в
  [U+2555]мен (береться перший активний), метадан[U+2555] (формат [U+2555]з метаданими в[U+2555]дхиля[U+2553]ться),
  сектор не 512 байт[U+2555]в (в[U+2555]дхиля[U+2553]ться), PRP-списки (чита[U+2553]ться один сектор, лише PRP1),
  переривання (опитування), керування живленням.

  Походження: специф[U+2555]кац[U+2555]я NVM Express Base 1.4 (рег[U+2555]стри керування; черги;
  Identify; Create [U+2555] Delete I/O Queue; Read, NVM Command Set 1.0).
  Код новий на FPC, н[U+2555]чого не перенесено; wsm-os-lisp NVMe не ма[U+2553].

  Модуль без SysUtils, Classes [U+2555] купи. Доступ до зал[U+2555]за через явн[U+2555] callback-и.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
{$codepage 21866}

unit wsm_nvme;

interface

uses
  wsm_block;

const
  WSM_NVME_PAGE = 4096;
  WSM_NVME_DMA_PAGES = 6;          { адм[U+2555]н SQ, адм[U+2555]н CQ, I/O SQ, I/O CQ, Identify, дан[U+2555] }
  WSM_NVME_DMA_BYTES = WSM_NVME_PAGE * WSM_NVME_DMA_PAGES;
  WSM_NVME_REG_BYTES = $1000;      { рег[U+2555]стри керування; дверн[U+2555] дзв[U+2555]нки дал[U+2555] }
  WSM_NVME_QDEPTH = 4;             { запис[U+2555]в у кожн[U+2555]й черз[U+2555] }

type
  TNvmeError = (
    neNone,
    neBadArgument,       { порожн[U+2555]й callback, нульова чи невир[U+2555]вняна база, переповнення }
    neMmio,              { callback в[U+2555]дмовив у читанн[U+2555] чи запис[U+2555] рег[U+2555]стра }
    neNotNvme,           { CAP/VS/CSTS читаються як 0 чи вс[U+2555] одиниц[U+2555], мажор верс[U+2555][U+2556] 0 }
    neNoNvmCommandSet,   { CAP.CSS не оголошу[U+2553] наб[U+2555]р команд NVM }
    nePageSize,          { CAP.MPSMIN > 0: стор[U+2555]нка 4096 не п[U+2555]дтриму[U+2553]ться }
    neQueueTooSmall,     { CAP.MQES менше, н[U+2555]ж потр[U+2555]бна глибина черги }
    neBadArena,          { арена порожня, невир[U+2555]вняна або переповню[U+2553]ться }
    neDisableTimeout,    { CSTS.RDY не зник п[U+2555]сля CC.EN = 0 }
    neEnableTimeout,     { CSTS.RDY не з'явився п[U+2555]сля CC.EN = 1 }
    neFatal,             { CSTS.CFS: контролер пов[U+2555]домив про авар[U+2555]ю }
    neNotOpen,           { не в[U+2555]дкрито або вже в стан[U+2555] збою }
    neForbidden,         { спроба в[U+2555]дправити команду поза дозволеним перел[U+2555]ком }
    neCommandTimeout,    { запис у черз[U+2555] завершень не з'явився за бюджет }
    neBadCompletion,     { не той CID чи SQID у запис[U+2555] завершення }
    neCommandStatus,     { контролер завершив команду з ненульовим статусом }
    neIdentifyBad,       { Identify порожн[U+2555]й, суперечливий або без потр[U+2555]бних розм[U+2555]р[U+2555]в запису }
    neNoNamespace,       { нема[U+2553] жодного активного простору [U+2555]мен }
    neSectorSize,        { формат не 512 байт[U+2555]в або з метаданими }
    neEmptyDevice,       { [U+2553]мн[U+2555]сть 0 }
    neOutOfRange         { LBA за межами [U+2553]мност[U+2555] }
  );

  TNvmeMmioRead = function(Context: Pointer; Physical: QWord; Width: Byte;
    out Value: LongWord): Boolean; cdecl;
  TNvmeMmioWrite = function(Context: Pointer; Physical: QWord; Width: Byte;
    Value: LongWord): Boolean; cdecl;
  TNvmeFence = procedure(Context: Pointer);

  TNvmeEnv = record
    Context: Pointer;
    MmioRead: TNvmeMmioRead;
    MmioWrite: TNvmeMmioWrite;
    Fence: TNvmeFence;
  end;

  TNvmeCtrl = record
    Env: TNvmeEnv;
    Base: QWord;
    Cap: QWord;
    Vs, Cc, Csts: LongWord;
    Mqes: LongWord;              { CAP.MQES: найб[U+2555]льша глибина черги м[U+2555]нус 1 }
    TimeoutUnits: LongWord;      { CAP.TO у п[U+2555]всекундах; лише для зв[U+2555]ту }
    Dstrd: LongWord;             { CAP.DSTRD: крок дверних дзв[U+2555]нк[U+2555]в = 4 shl Dstrd }
    NvmCss: Boolean;             { CAP.CSS м[U+2555]стить наб[U+2555]р команд NVM }
    Page4K: Boolean;             { CAP.MPSMIN = 0 }
    Enabled: Boolean;            { CC.EN на момент огляду }
    Ready: Boolean;              { CSTS.RDY на момент огляду }
    Fatal: Boolean;              { CSTS.CFS на момент огляду }
    Inventoried: Boolean;
  end;
  PNvmeCtrl = ^TNvmeCtrl;

  PNvmeDisk = ^TNvmeDisk;

  TNvmeDisk = record
    Ctrl: PNvmeCtrl;
    Mem: PByte;                  { арена, WSM_NVME_DMA_BYTES, вир[U+2555]вняна на 4096 }
    MemPhys: QWord;              { [U+2556][U+2556] ф[U+2555]зична адреса, доведена DMA-доказом, суц[U+2555]льна }
    Budget: LongWord;            { ск[U+2555]льки раз[U+2555]в опитувати до таймауту }
    Opened: Boolean;
    Failed: Boolean;
    IoReady: Boolean;
    NsId: LongWord;
    Sectors: QWord;
    Model: string[40];
    LastError: TNvmeError;
    LastStatus: LongWord;        { SC/SCT останньо[U+2556] в[U+2555]дмови контролера }
    SqTail: array[0..1] of LongWord;
    CqHead: array[0..1] of LongWord;
    Phase: array[0..1] of LongWord;
    NextCid: LongWord;
  end;

{ Лише читання. Заповню[U+2553] C даними контролера. Base це ф[U+2555]зична адреса BAR0. }
function WsmNvmeInventory(var C: TNvmeCtrl; const Env: TNvmeEnv; Base: QWord;
  out Error: TNvmeError): Boolean;

{ Ск[U+2555]льки байт[U+2555]в BAR0 треба в[U+2555]добразити, щоб д[U+2555]статися дверних дзв[U+2555]нк[U+2555]в перших двох пар
  черг: $1000 + 4 кроки. Викликати п[U+2555]сля огляду. }
function WsmNvmeMapBytes(const C: TNvmeCtrl): QWord;

{ Вимкнути контролер, поставити черги, ув[U+2555]мкнути, Identify, створити I/O-черги.
  ЗМ[U+2564]НЮ[U+2562] стан контролера. Mem [U+2555] MemPhys це WSM_NVME_DMA_BYTES суц[U+2555]льно[U+2556] пам'ят[U+2555]. }
function WsmNvmeOpen(var C: TNvmeCtrl; Mem: PByte; MemPhys: QWord; Budget: LongWord;
  var D: TNvmeDisk; out Error: TNvmeError): Boolean;

{ Прочитати один сектор (512 байт[U+2555]в). Контролер ма[U+2553] бути в[U+2555]дкритий. }
function WsmNvmeReadSector(var D: TNvmeDisk; Lba: QWord; var Buffer: TBlockBuffer;
  out Error: TNvmeError): Boolean;

{ Видалити I/O-черги (якщо вдасться) [U+2555] вимкнути контролер. Безпечно викликати дв[U+2555]ч[U+2555]. }
procedure WsmNvmeClose(var D: TNvmeDisk);

{ Блоковий пристр[U+2555]й лише для читання: WriteBlock [U+2555] Flush порожн[U+2555]. }
procedure WsmNvmeAsBlockDevice(var D: TNvmeDisk; out Dev: TBlockDevice);

implementation

const
  { Рег[U+2555]стри керування. }
  R_CAP = $00; R_VS = $08; R_INTMS = $0C; R_CC = $14; R_CSTS = $1C;
  R_AQA = $24; R_ASQ = $28; R_ACQ = $30;
  R_DOORBELL = $1000;

  CC_EN = $00000001;
  CC_IOSQES_6 = $00060000;         { 64-байтов[U+2555] записи SQ }
  CC_IOCQES_4 = $00400000;         { 16-байтов[U+2555] записи CQ }
  CSTS_RDY = $00000001;
  CSTS_CFS = $00000002;

  { Розкладка арени: стор[U+2555]нки. }
  PG_ASQ = 0; PG_ACQ = 1; PG_ISQ = 2; PG_ICQ = 3; PG_IDENT = 4; PG_DATA = 5;

  OP_ADM_DELETE_SQ = $00;
  OP_ADM_CREATE_SQ = $01;
  OP_ADM_DELETE_CQ = $04;
  OP_ADM_CREATE_CQ = $05;
  OP_ADM_IDENTIFY = $06;
  OP_IO_READ = $02;

  QID_ADMIN = 0;
  QID_IO = 1;

  SQ_ENTRY = 64;
  CQ_ENTRY = 16;

function Rd(const C: TNvmeCtrl; Off: LongWord; out V: LongWord): Boolean;
begin
  V := 0;
  if not Assigned(C.Env.MmioRead) then
    Exit(False);
  Result := C.Env.MmioRead(C.Env.Context, C.Base + Off, 4, V);
end;

function Wr(const C: TNvmeCtrl; Off, V: LongWord): Boolean;
begin
  if not Assigned(C.Env.MmioWrite) then
    Exit(False);
  Result := C.Env.MmioWrite(C.Env.Context, C.Base + Off, 4, V);
end;

procedure Fence(const C: TNvmeCtrl);
begin
  if Assigned(C.Env.Fence) then
    C.Env.Fence(C.Env.Context);
end;

function Get32(P: PByte; Off: LongWord): LongWord;
begin
  Result := LongWord(P[Off]) or (LongWord(P[Off + 1]) shl 8) or
    (LongWord(P[Off + 2]) shl 16) or (LongWord(P[Off + 3]) shl 24);
end;

procedure Put32(P: PByte; Off, V: LongWord);
begin
  P[Off] := Byte(V and $FF);
  P[Off + 1] := Byte((V shr 8) and $FF);
  P[Off + 2] := Byte((V shr 16) and $FF);
  P[Off + 3] := Byte((V shr 24) and $FF);
end;

{ ---- огляд ---- }

function WsmNvmeInventory(var C: TNvmeCtrl; const Env: TNvmeEnv; Base: QWord;
  out Error: TNvmeError): Boolean;
var
  Lo, Hi: LongWord;
begin
  Result := False;
  Error := neNone;
  FillChar(C, SizeOf(C), 0);
  if (not Assigned(Env.MmioRead)) or (Base = 0) or ((Base and $FFF) <> 0) or
    (Base > High(QWord) - WSM_NVME_REG_BYTES) then
  begin
    Error := neBadArgument;
    Exit;
  end;
  C.Env := Env;
  C.Base := Base;
  if not (Rd(C, R_CAP, Lo) and Rd(C, R_CAP + 4, Hi) and Rd(C, R_VS, C.Vs) and
    Rd(C, R_CC, C.Cc) and Rd(C, R_CSTS, C.Csts)) then
  begin
    Error := neMmio;
    Exit;
  end;
  C.Cap := (QWord(Hi) shl 32) or Lo;
  { Пристр[U+2555]й, що зник, чита[U+2553]ться вс[U+2555]ма одиницями; ненастро[U+2553]ний BAR чита[U+2553]ться нулями. }
  if ((Lo = $FFFFFFFF) and (Hi = $FFFFFFFF)) or ((Lo = 0) and (Hi = 0)) or
    (C.Vs = $FFFFFFFF) or (C.Vs = 0) or ((C.Vs shr 16) = 0) or (C.Csts = $FFFFFFFF) then
  begin
    Error := neNotNvme;
    Exit;
  end;
  C.Mqes := Lo and $FFFF;
  C.TimeoutUnits := (Lo shr 24) and $FF;
  C.Dstrd := Hi and $F;
  C.NvmCss := ((Hi shr 5) and 1) <> 0;         { CAP б[U+2555]т 37 }
  C.Page4K := ((Hi shr 16) and $F) = 0;        { CAP.MPSMIN, б[U+2555]ти 51:48 }
  C.Enabled := (C.Cc and CC_EN) <> 0;
  C.Ready := (C.Csts and CSTS_RDY) <> 0;
  C.Fatal := (C.Csts and CSTS_CFS) <> 0;
  C.Inventoried := True;
  Result := True;
end;

function WsmNvmeMapBytes(const C: TNvmeCtrl): QWord;
begin
  { Дзв[U+2555]нки: SQ0 tail, CQ0 head, SQ1 tail, CQ1 head, кожен через (4 shl DSTRD) байт[U+2555]в. }
  Result := QWord(R_DOORBELL) + QWord(4) * (QWord(4) shl C.Dstrd);
  Result := (Result + $FFF) and not QWord($FFF);
end;

{ ---- керування станом контролера ---- }

function PollCsts(const C: TNvmeCtrl; Want: LongWord; Budget: LongWord;
  out Mmio: Boolean; out Fatal: Boolean): Boolean;
var
  N, V: LongWord;
begin
  Mmio := True;
  Fatal := False;
  N := 0;
  while N < Budget do
  begin
    if not Rd(C, R_CSTS, V) then
    begin
      Mmio := False;
      Exit(False);
    end;
    if (V and CSTS_RDY) = Want then
      Exit(True);
    if (Want <> 0) and ((V and CSTS_CFS) <> 0) then
    begin
      Fatal := True;
      Exit(False);
    end;
    Inc(N);
  end;
  Result := False;
end;

{ CC.EN = 0 [U+2555] чекати RDY = 0. Решту б[U+2555]т[U+2555]в CC збер[U+2555]га[U+2553]. }
function DisableCtrl(const C: TNvmeCtrl; Budget: LongWord; out Error: TNvmeError): Boolean;
var
  V: LongWord;
  Mmio, Fatal: Boolean;
begin
  Result := False;
  Error := neNone;
  if not Rd(C, R_CC, V) then
  begin
    Error := neMmio;
    Exit;
  end;
  if (V and CC_EN) <> 0 then
    if not Wr(C, R_CC, V and not CC_EN) then
    begin
      Error := neMmio;
      Exit;
    end;
  if not PollCsts(C, 0, Budget, Mmio, Fatal) then
  begin
    if Mmio then Error := neDisableTimeout else Error := neMmio;
    Exit;
  end;
  Result := True;
end;

procedure Poison(var D: TNvmeDisk; E: TNvmeError);
var
  Ignore: TNvmeError;
begin
  D.LastError := E;
  D.Failed := True;
  D.Opened := False;
  D.IoReady := False;
  if D.Ctrl <> nil then
    DisableCtrl(D.Ctrl^, D.Budget, Ignore);
end;

{ ---- черги й команди ---- }

function SqPtr(const D: TNvmeDisk; Q: LongWord): PByte;
begin
  if Q = QID_ADMIN then Result := D.Mem + PG_ASQ * WSM_NVME_PAGE
  else Result := D.Mem + PG_ISQ * WSM_NVME_PAGE;
end;

function CqPtr(const D: TNvmeDisk; Q: LongWord): PByte;
begin
  if Q = QID_ADMIN then Result := D.Mem + PG_ACQ * WSM_NVME_PAGE
  else Result := D.Mem + PG_ICQ * WSM_NVME_PAGE;
end;

function PagePhys(const D: TNvmeDisk; Page: LongWord): QWord;
begin
  Result := D.MemPhys + QWord(Page) * WSM_NVME_PAGE;
end;

function Doorbell(const D: TNvmeDisk; Q: LongWord; IsCq: Boolean): LongWord;
var
  Idx: LongWord;
begin
  Idx := 2 * Q;
  if IsCq then
    Inc(Idx);
  Result := R_DOORBELL + Idx * (LongWord(4) shl D.Ctrl^.Dstrd);
end;

{ Дозволен[U+2555] лише ц[U+2555] пари (черга, код). Усе [U+2555]нше в[U+2555]дхиля[U+2553]ться до запису в чергу. }
function Allowed(Q, Op: LongWord): Boolean;
begin
  if Q = QID_ADMIN then
    Result := (Op = OP_ADM_IDENTIFY) or (Op = OP_ADM_CREATE_CQ) or (Op = OP_ADM_CREATE_SQ) or
      (Op = OP_ADM_DELETE_SQ) or (Op = OP_ADM_DELETE_CQ)
  else if Q = QID_IO then
    Result := Op = OP_IO_READ
  else
    Result := False;
end;

function RunCmd(var D: TNvmeDisk; Q, Op, Nsid: LongWord; Prp1: QWord; Cdw10, Cdw11, Cdw12: LongWord;
  out Error: TNvmeError): Boolean;
var
  C: PNvmeCtrl;
  Sq, Cq, E: PByte;
  Cid, Dw2, Dw3, Tail, N, Csts: LongWord;
begin
  Result := False;
  Error := neNone;
  C := D.Ctrl;
  if (C = nil) or D.Failed or (D.Mem = nil) or ((Q = QID_IO) and (not D.IoReady)) then
  begin
    Error := neNotOpen;
    Exit;
  end;
  if not Allowed(Q, Op) then
  begin
    Error := neForbidden;
    Exit;
  end;
  Sq := SqPtr(D, Q);
  Cq := CqPtr(D, Q);
  Cid := D.NextCid and $FFFF;
  D.NextCid := (D.NextCid + 1) and $FFFF;
  if D.NextCid = 0 then
    D.NextCid := 1;
  Tail := D.SqTail[Q];
  E := Sq + Tail * SQ_ENTRY;
  FillChar(E^, SQ_ENTRY, 0);
  Put32(E, 0, Op or (Cid shl 16));
  Put32(E, 4, Nsid);
  Put32(E, 24, LongWord(Prp1 and $FFFFFFFF));
  Put32(E, 28, LongWord(Prp1 shr 32));
  Put32(E, 40, Cdw10);
  Put32(E, 44, Cdw11);
  Put32(E, 48, Cdw12);
  Fence(C^);
  Tail := (Tail + 1) mod WSM_NVME_QDEPTH;
  D.SqTail[Q] := Tail;
  if not Wr(C^, Doorbell(D, Q, False), Tail) then
  begin
    Error := neMmio;
    Exit;
  end;

  { Опитування запису завершення: б[U+2555]т фази [U+2555]нверту[U+2553]ться щоразу, коли черга обходить коло. }
  E := Cq + D.CqHead[Q] * CQ_ENTRY;
  N := 0;
  repeat
    Fence(C^);
    Dw3 := Get32(E, 12);
    if ((Dw3 shr 16) and 1) = D.Phase[Q] then
      Break;
    Inc(N);
    if (N and $FFF) = 0 then
    begin
      if not Rd(C^, R_CSTS, Csts) then
      begin
        Error := neMmio;
        Exit;
      end;
      if (Csts and CSTS_CFS) <> 0 then
      begin
        Error := neFatal;
        Exit;
      end;
    end;
    if N >= D.Budget then
    begin
      Error := neCommandTimeout;
      Exit;
    end;
  until False;
  Dw2 := Get32(E, 8);
  D.CqHead[Q] := (D.CqHead[Q] + 1) mod WSM_NVME_QDEPTH;
  if D.CqHead[Q] = 0 then
    D.Phase[Q] := D.Phase[Q] xor 1;
  if not Wr(C^, Doorbell(D, Q, True), D.CqHead[Q]) then
  begin
    Error := neMmio;
    Exit;
  end;
  if ((Dw3 and $FFFF) <> Cid) or ((Dw2 shr 16) <> Q) then
  begin
    Error := neBadCompletion;
    Exit;
  end;
  D.LastStatus := Dw3 shr 17;
  if D.LastStatus <> 0 then
  begin
    Error := neCommandStatus;
    Exit;
  end;
  Result := True;
end;

{ Команда з автоматичним переходом у стан збою. }
function Exec(var D: TNvmeDisk; Q, Op, Nsid: LongWord; Prp1: QWord; Cdw10, Cdw11, Cdw12: LongWord;
  out Error: TNvmeError): Boolean;
begin
  Result := RunCmd(D, Q, Op, Nsid, Prp1, Cdw10, Cdw11, Cdw12, Error);
  if (not Result) and (Error <> neNotOpen) and (Error <> neForbidden) then
    Poison(D, Error);
end;

{ ---- Identify ---- }

procedure CleanModel(var D: TNvmeDisk; P: PByte);
var
  I, Len: LongInt;
  Ch: Byte;
begin
  D.Model := '';
  for I := 0 to 39 do
  begin
    Ch := P[24 + I];
    if (Ch < 32) or (Ch > 126) then
      Ch := Ord('?');
    D.Model := D.Model + Char(Ch);
  end;
  Len := Length(D.Model);
  while (Len > 0) and ((D.Model[Len] = ' ') or (D.Model[Len] = '?')) do
    Dec(Len);
  SetLength(D.Model, Len);
end;

function BufZeroOrOnes(P: PByte; N: LongWord): Boolean;
var
  I: LongWord;
  Zero, Ones: Boolean;
begin
  Zero := True;
  Ones := True;
  for I := 0 to N - 1 do
  begin
    if P[I] <> 0 then Zero := False;
    if P[I] <> $FF then Ones := False;
  end;
  Result := Zero or Ones;
end;

function ParseController(var D: TNvmeDisk; out Error: TNvmeError): Boolean;
var
  P: PByte;
  Sqes, Cqes: Byte;
begin
  Result := False;
  Error := neNone;
  P := D.Mem + PG_IDENT * WSM_NVME_PAGE;
  if BufZeroOrOnes(P, 512) then
  begin
    Error := neIdentifyBad;
    Exit;
  end;
  { SQES/CQES: младший н[U+2555]ббл це обов'язковий розм[U+2555]р, старший найб[U+2555]льший. Потр[U+2555]бн[U+2555] 6 [U+2555] 4. }
  Sqes := P[512];
  Cqes := P[513];
  if ((Sqes and $F) > 6) or ((Sqes shr 4) < 6) or ((Cqes and $F) > 4) or ((Cqes shr 4) < 4) then
  begin
    Error := neIdentifyBad;
    Exit;
  end;
  if Get32(P, 516) = 0 then
  begin
    Error := neNoNamespace;
    Exit;
  end;
  CleanModel(D, P);
  Result := True;
end;

function ParseNamespace(var D: TNvmeDisk; out Error: TNvmeError): Boolean;
var
  P: PByte;
  Nlbaf, Flbas, Idx, Lbaf, Lbads, Ms: LongWord;
  Lo, Hi: LongWord;
begin
  Result := False;
  Error := neNone;
  P := D.Mem + PG_IDENT * WSM_NVME_PAGE;
  if BufZeroOrOnes(P, 512) then
  begin
    Error := neNoNamespace;
    Exit;
  end;
  Lo := Get32(P, 0);
  Hi := Get32(P, 4);
  if (Lo = 0) and (Hi = 0) then
  begin
    Error := neEmptyDevice;
    Exit;
  end;
  if Hi >= $10000 then
  begin
    Error := neIdentifyBad;
    Exit;
  end;
  Nlbaf := P[25];
  Flbas := P[26];
  Idx := Flbas and $F;
  if (Idx > Nlbaf) or (Idx > 15) then
  begin
    Error := neIdentifyBad;
    Exit;
  end;
  Lbaf := Get32(P, 128 + 4 * Idx);
  Ms := Lbaf and $FFFF;
  Lbads := (Lbaf shr 16) and $FF;
  if (Lbads <> 9) or (Ms <> 0) then
  begin
    Error := neSectorSize;
    Exit;
  end;
  D.Sectors := (QWord(Hi) shl 32) or Lo;
  Result := True;
end;

{ ---- в[U+2555]дкриття ---- }

function WsmNvmeOpen(var C: TNvmeCtrl; Mem: PByte; MemPhys: QWord; Budget: LongWord;
  var D: TNvmeDisk; out Error: TNvmeError): Boolean;
var
  V: LongWord;
  Mmio, Fatal: Boolean;
  Nsid: LongWord;
  Ident: PByte;
begin
  Result := False;
  Error := neNone;
  FillChar(D, SizeOf(D), 0);
  D.Ctrl := @C;
  D.Mem := Mem;
  D.MemPhys := MemPhys;
  D.Budget := Budget;
  D.NextCid := 1;
  D.Phase[0] := 1;
  D.Phase[1] := 1;
  if (not C.Inventoried) or (not Assigned(C.Env.MmioWrite)) or (not Assigned(C.Env.MmioRead)) or
    (Budget = 0) then
  begin
    Error := neBadArgument;
    Exit;
  end;
  if (Mem = nil) or ((PtrUInt(Mem) and (WSM_NVME_PAGE - 1)) <> 0) or
    ((MemPhys and (WSM_NVME_PAGE - 1)) <> 0) or (MemPhys = 0) or
    (MemPhys > High(QWord) - WSM_NVME_DMA_BYTES) then
  begin
    Error := neBadArena;
    Exit;
  end;
  if not C.NvmCss then
  begin
    Error := neNoNvmCommandSet;
    Exit;
  end;
  if not C.Page4K then
  begin
    Error := nePageSize;
    Exit;
  end;
  if C.Mqes < WSM_NVME_QDEPTH - 1 then
  begin
    Error := neQueueTooSmall;
    Exit;
  end;
  FillChar(Mem^, WSM_NVME_DMA_BYTES, 0);

  { 1. Тихий контролер: EN = 0, RDY = 0. Якщо не вийшло, б[U+2555]льше н[U+2555]чого не ч[U+2555]па[U+2553]мо. }
  if not DisableCtrl(C, Budget, Error) then
    Exit;
  { 2. Ус[U+2555] переривання замаскован[U+2555]: працю[U+2553]мо опитуванням. }
  if not Wr(C, R_INTMS, $FFFFFFFF) then
  begin
    Error := neMmio;
    Exit;
  end;
  { 3. Адм[U+2555]н-черги: AQA (ACQS << 16 | ASQS), ASQ, ACQ. }
  V := ((WSM_NVME_QDEPTH - 1) shl 16) or (WSM_NVME_QDEPTH - 1);
  if not (Wr(C, R_AQA, V) and
    Wr(C, R_ASQ, LongWord(PagePhys(D, PG_ASQ) and $FFFFFFFF)) and
    Wr(C, R_ASQ + 4, LongWord(PagePhys(D, PG_ASQ) shr 32)) and
    Wr(C, R_ACQ, LongWord(PagePhys(D, PG_ACQ) and $FFFFFFFF)) and
    Wr(C, R_ACQ + 4, LongWord(PagePhys(D, PG_ACQ) shr 32))) then
  begin
    Error := neMmio;
    Exit;
  end;
  { 4. Ув[U+2555]мкнути: наб[U+2555]р команд NVM (CSS 0), стор[U+2555]нка 4096 (MPS 0), кругова черга (AMS 0). }
  Fence(C);
  if not Wr(C, R_CC, CC_EN or CC_IOSQES_6 or CC_IOCQES_4) then
  begin
    Error := neMmio;
    Exit;
  end;
  if not PollCsts(C, CSTS_RDY, Budget, Mmio, Fatal) then
  begin
    if Fatal then Error := neFatal
    else if Mmio then Error := neEnableTimeout
    else Error := neMmio;
    Poison(D, Error);
    Exit;
  end;
  D.Opened := True;

  Ident := Mem + PG_IDENT * WSM_NVME_PAGE;

  { 5. Identify Controller (CNS 1). }
  FillChar(Ident^, WSM_NVME_PAGE, 0);
  if not Exec(D, QID_ADMIN, OP_ADM_IDENTIFY, 0, PagePhys(D, PG_IDENT), 1, 0, 0, Error) then
    Exit;
  if not ParseController(D, Error) then
  begin
    Poison(D, Error);
    Exit;
  end;

  { 6. Прост[U+2555]р [U+2555]мен: перший активний [U+2555]з CNS 2 (з NVMe 1.1), [U+2555]накше NSID 1. }
  Nsid := 1;
  if C.Vs >= $00010100 then
  begin
    FillChar(Ident^, WSM_NVME_PAGE, 0);
    if not Exec(D, QID_ADMIN, OP_ADM_IDENTIFY, 0, PagePhys(D, PG_IDENT), 2, 0, 0, Error) then
      Exit;
    Nsid := Get32(Ident, 0);
    if (Nsid = 0) or (Nsid >= $FFFFFFFE) then
    begin
      Poison(D, neNoNamespace);
      Error := neNoNamespace;
      Exit;
    end;
  end;
  D.NsId := Nsid;
  FillChar(Ident^, WSM_NVME_PAGE, 0);
  if not Exec(D, QID_ADMIN, OP_ADM_IDENTIFY, Nsid, PagePhys(D, PG_IDENT), 0, 0, 0, Error) then
    Exit;
  if not ParseNamespace(D, Error) then
  begin
    Poison(D, Error);
    Exit;
  end;

  { 7. Пара черг вводу-виводу: спершу CQ, пот[U+2555]м SQ, що на не[U+2556] посила[U+2553]ться. }
  if not Exec(D, QID_ADMIN, OP_ADM_CREATE_CQ, 0, PagePhys(D, PG_ICQ),
    ((WSM_NVME_QDEPTH - 1) shl 16) or QID_IO, 1, 0, Error) then
    Exit;
  if not Exec(D, QID_ADMIN, OP_ADM_CREATE_SQ, 0, PagePhys(D, PG_ISQ),
    ((WSM_NVME_QDEPTH - 1) shl 16) or QID_IO, 1 or (QID_IO shl 16), 0, Error) then
    Exit;
  D.IoReady := True;
  Result := True;
end;

function WsmNvmeReadSector(var D: TNvmeDisk; Lba: QWord; var Buffer: TBlockBuffer;
  out Error: TNvmeError): Boolean;
var
  P: PByte;
begin
  Result := False;
  Error := neNone;
  if (D.Ctrl = nil) or (not D.Opened) or (not D.IoReady) or D.Failed then
  begin
    Error := neNotOpen;
    Exit;
  end;
  if Lba >= D.Sectors then
  begin
    Error := neOutOfRange;
    Exit;
  end;
  P := D.Mem + PG_DATA * WSM_NVME_PAGE;
  FillChar(P^, WSM_BLOCK_SIZE, 0);
  if not Exec(D, QID_IO, OP_IO_READ, D.NsId, PagePhys(D, PG_DATA),
    LongWord(Lba and $FFFFFFFF), LongWord(Lba shr 32), 0, Error) then
    Exit;
  Move(P^, Buffer[0], WSM_BLOCK_SIZE);
  Result := True;
end;

procedure WsmNvmeClose(var D: TNvmeDisk);
var
  E: TNvmeError;
begin
  if (D.Ctrl = nil) or (not D.Opened) or D.Failed then
    Exit;
  if D.IoReady then
  begin
    { Лише спроба: зб[U+2555]й при видаленн[U+2555] черг не важливий, бо дал[U+2555] контролер вимика[U+2553]ться. }
    if RunCmd(D, QID_ADMIN, OP_ADM_DELETE_SQ, 0, 0, QID_IO, 0, 0, E) then
      RunCmd(D, QID_ADMIN, OP_ADM_DELETE_CQ, 0, 0, QID_IO, 0, 0, E);
    D.IoReady := False;
  end;
  DisableCtrl(D.Ctrl^, D.Budget, E);
  D.Opened := False;
end;

function BlockRead(Context: Pointer; Index: QWord; var Buffer: TBlockBuffer): Boolean;
var
  E: TNvmeError;
begin
  Result := WsmNvmeReadSector(PNvmeDisk(Context)^, Index, Buffer, E);
end;

procedure WsmNvmeAsBlockDevice(var D: TNvmeDisk; out Dev: TBlockDevice);
begin
  FillChar(Dev, SizeOf(Dev), 0);
  Dev.BlockCount := D.Sectors;
  Dev.BlockSize := WSM_BLOCK_SIZE;
  Dev.Context := @D;
  Dev.ReadBlock := @BlockRead;
  Dev.WriteBlock := nil;
  Dev.Flush := nil;
end;

end.
