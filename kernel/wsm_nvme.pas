{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: NVMe лише для читання, freestanding FPC-зріз.

  Навіщо: на машині власника (Gigabyte H170) системний диск Kingston SNV2S1000G це NVMe.
  Модуль відповідає за клас PCI 01:08:02 і за можливості, які контролер сам оголошує
  (регістри CAP і VS, відповідь Identify), а не за вендора: окремі виробники й моделі тут не
  вгадуються. Усе, чого контролер не пообіцяв, відхиляється, а не обходиться.

  Два рівні, щоб на справжньому залізі нічого не змінювати без потреби:
    1. Огляд (WsmNvmeInventory): ЛИШЕ читання регістрів керування. Нічого не вмикає, не
       пише й не чіпає PCI-команду. Каже версію, межі черг, таймаут готовності, стан
       CC.EN/CSTS.RDY і чи контролер уже в аварійному стані.
    2. Робота (WsmNvmeOpen): вимикає контролер (CC.EN = 0), ставить власні адмін-черги,
       вмикає його, робить Identify, створює одну пару черг вводу-виводу й читає сектор.
       Це ЗМІНЮЄ стан контролера: прошивка, що вже ним користується, втратить його.
       Тому ядро викликає це лише у віртуальній машині; на фізичному залізі це справа
       власника з чеклістом.

  Лише читання за побудовою. Дозволені команди (перевіряються перед кожною відправкою):
    адмін-черга:  Identify ($06), Create I/O CQ ($05), Create I/O SQ ($01),
                  Delete I/O SQ ($00), Delete I/O CQ ($04)
    черга вводу-виводу: Read ($02)
  Команди Write, Write Zeroes, Dataset Management, Format NVM, Sanitize, Firmware,
  Security та інші, що змінюють носій, у модулі відсутні, а відправка будь-чого поза
  цим переліком відхиляється ще до запису в чергу. Увага: код $01 це Create I/O SQ в
  адмін-черзі й Write у черзі вводу-виводу; тому дозвіл залежить від черги.

  Не доведено цим модулем: поведінка справжнього контролера Kingston, кілька просторів
  імен (береться перший активний), метадані (формат із метаданими відхиляється),
  сектор не 512 байтів (відхиляється), PRP-списки (читається один сектор, лише PRP1),
  переривання (опитування), керування живленням.

  Походження: специфікація NVM Express Base 1.4 (регістри керування; черги;
  Identify; Create і Delete I/O Queue; Read, NVM Command Set 1.0).
  Код новий на FPC, нічого не перенесено; wsm-os-lisp NVMe не має.

  Модуль без SysUtils, Classes і купи. Доступ до заліза через явні callback-и.
}
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}

unit wsm_nvme;

interface

uses
  wsm_block;

const
  WSM_NVME_PAGE = 4096;
  WSM_NVME_DMA_PAGES = 6;          { адмін SQ, адмін CQ, I/O SQ, I/O CQ, Identify, дані }
  WSM_NVME_DMA_BYTES = WSM_NVME_PAGE * WSM_NVME_DMA_PAGES;
  WSM_NVME_REG_BYTES = $1000;      { регістри керування; дверні дзвінки далі }
  WSM_NVME_QDEPTH = 4;             { записів у кожній черзі }

type
  TNvmeError = (
    neNone,
    neBadArgument,       { порожній callback, нульова чи невирівняна база, переповнення }
    neMmio,              { callback відмовив у читанні чи записі регістра }
    neNotNvme,           { CAP/VS/CSTS читаються як 0 чи всі одиниці, мажор версії 0 }
    neNoNvmCommandSet,   { CAP.CSS не оголошує набір команд NVM }
    nePageSize,          { CAP.MPSMIN > 0: сторінка 4096 не підтримується }
    neQueueTooSmall,     { CAP.MQES менше, ніж потрібна глибина черги }
    neBadArena,          { арена порожня, невирівняна або переповнюється }
    neDisableTimeout,    { CSTS.RDY не зник після CC.EN = 0 }
    neEnableTimeout,     { CSTS.RDY не з'явився після CC.EN = 1 }
    neFatal,             { CSTS.CFS: контролер повідомив про аварію }
    neNotOpen,           { не відкрито або вже в стані збою }
    neForbidden,         { спроба відправити команду поза дозволеним переліком }
    neCommandTimeout,    { запис у черзі завершень не з'явився за бюджет }
    neBadCompletion,     { не той CID чи SQID у записі завершення }
    neCommandStatus,     { контролер завершив команду з ненульовим статусом }
    neIdentifyBad,       { Identify порожній, суперечливий або без потрібних розмірів запису }
    neNoNamespace,       { немає жодного активного простору імен }
    neSectorSize,        { формат не 512 байтів або з метаданими }
    neEmptyDevice,       { ємність 0 }
    neOutOfRange         { LBA за межами ємності }
  );

  TNvmeMmioRead = function(Context: Pointer; Physical: QWord; Width: Byte;
    var Value: LongWord): Boolean; cdecl;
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
    Mqes: LongWord;              { CAP.MQES: найбільша глибина черги мінус 1 }
    TimeoutUnits: LongWord;      { CAP.TO у півсекундах; лише для звіту }
    Dstrd: LongWord;             { CAP.DSTRD: крок дверних дзвінків = 4 shl Dstrd }
    NvmCss: Boolean;             { CAP.CSS містить набір команд NVM }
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
    Mem: PByte;                  { арена, WSM_NVME_DMA_BYTES, вирівняна на 4096 }
    MemPhys: QWord;              { її фізична адреса, доведена DMA-доказом, суцільна }
    Budget: LongWord;            { скільки разів опитувати до таймауту }
    Opened: Boolean;
    Failed: Boolean;
    IoReady: Boolean;
    NsId: LongWord;
    Sectors: QWord;
    Model: string[40];
    LastError: TNvmeError;
    LastStatus: LongWord;        { SC/SCT останньої відмови контролера }
    { Діагностика neBadCompletion: що саме лежало в записі завершення, коли
      драйвер чекав свій CID. Друкує приймальня, коли відкриття впало цим
      кодом. Без цих полів чужий запис у черзі неможливо назвати в лозі. }
    BadDw2: LongWord;            { DW2 запису завершення }
    BadDw3: LongWord;            { DW3 запису завершення }
    BadCid: LongWord;            { CID із запису (біти 15:0 DW3) }
    BadSqid: LongWord;           { SQID із запису (біти 31:16 DW2) }
    BadWantedCid: LongWord;      { який CID чекав драйвер }
    BadWantedSqid: LongWord;     { яку чергу чекав драйвер }
    { Записи завершень, що вже лежали в черзі до першої нашої команди в ній:
      слід попередньої сесії або попереднього власника контролера. Друкує
      приймальня; 0 означає, що черга починалася з чистого аркуша. }
    StaleCq: LongWord;           { скільки записів прибрано на межі сесії }
    StaleDw3: LongWord;          { DW3 останнього прибраного запису }
    SqTail: array[0..1] of LongWord;
    CqHead: array[0..1] of LongWord;
    Phase: array[0..1] of LongWord;
    NextCid: LongWord;
  end;

{ Лише читання. Заповнює C даними контролера. Base це фізична адреса BAR0. }
function WsmNvmeInventory(var C: TNvmeCtrl; const Env: TNvmeEnv; Base: QWord;
  var Error: TNvmeError): Boolean;

{ Скільки байтів BAR0 треба відобразити, щоб дістатися дверних дзвінків перших двох пар
  черг: $1000 + 4 кроки. Викликати після огляду. }
function WsmNvmeMapBytes(const C: TNvmeCtrl): QWord;

{ Вимкнути контролер, поставити черги, увімкнути, Identify, створити I/O-черги.
  ЗМІНЮЄ стан контролера. Mem і MemPhys це WSM_NVME_DMA_BYTES суцільної пам'яті. }
function WsmNvmeOpen(var C: TNvmeCtrl; Mem: PByte; MemPhys: QWord; Budget: LongWord;
  var D: TNvmeDisk; var Error: TNvmeError): Boolean;

{ Прочитати один сектор (512 байтів). Контролер має бути відкритий. }
function WsmNvmeReadSector(var D: TNvmeDisk; Lba: QWord; var Buffer: TBlockBuffer;
  var Error: TNvmeError): Boolean;

{ Видалити I/O-черги (якщо вдасться) і вимкнути контролер. Безпечно викликати двічі. }
procedure WsmNvmeClose(var D: TNvmeDisk);

{ Блоковий пристрій лише для читання: WriteBlock і Flush порожні. }
procedure WsmNvmeAsBlockDevice(var D: TNvmeDisk; var Dev: TBlockDevice);

implementation

const
  { Регістри керування. }
  R_CAP = $00; R_VS = $08; R_INTMS = $0C; R_CC = $14; R_CSTS = $1C;
  R_AQA = $24; R_ASQ = $28; R_ACQ = $30;
  R_DOORBELL = $1000;

  CC_EN = $00000001;
  CC_IOSQES_6 = $00060000;         { 64-байтові записи SQ }
  CC_IOCQES_4 = $00400000;         { 16-байтові записи CQ }
  CSTS_RDY = $00000001;
  CSTS_CFS = $00000002;

  { Розкладка арени: сторінки. }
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

function Rd(const C: TNvmeCtrl; Off: LongWord; var V: LongWord): Boolean;
begin
  V := 0;
  if not Assigned(C.Env.MmioRead) then
    begin Rd := False; Exit; end;
  Rd := C.Env.MmioRead(C.Env.Context, C.Base + Off, 4, V);
end;

function Wr(const C: TNvmeCtrl; Off, V: LongWord): Boolean;
begin
  if not Assigned(C.Env.MmioWrite) then
    begin Wr := False; Exit; end;
  Wr := C.Env.MmioWrite(C.Env.Context, C.Base + Off, 4, V);
end;

procedure Fence(const C: TNvmeCtrl);
begin
  if Assigned(C.Env.Fence) then
    C.Env.Fence(C.Env.Context);
end;

function Get32(P: PByte; Off: LongWord): LongWord;
begin
  Get32 := LongWord(P[Off]) or (LongWord(P[Off + 1]) shl 8) or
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
  var Error: TNvmeError): Boolean;
var
  Lo, Hi: LongWord;
begin
  WsmNvmeInventory := False;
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
  { Пристрій, що зник, читається всіма одиницями; ненастроєний BAR читається нулями. }
  if ((Lo = $FFFFFFFF) and (Hi = $FFFFFFFF)) or ((Lo = 0) and (Hi = 0)) or
    (C.Vs = $FFFFFFFF) or (C.Vs = 0) or ((C.Vs shr 16) = 0) or (C.Csts = $FFFFFFFF) then
  begin
    Error := neNotNvme;
    Exit;
  end;
  C.Mqes := Lo and $FFFF;
  C.TimeoutUnits := (Lo shr 24) and $FF;
  C.Dstrd := Hi and $F;
  C.NvmCss := ((Hi shr 5) and 1) <> 0;         { CAP біт 37 }
  C.Page4K := ((Hi shr 16) and $F) = 0;        { CAP.MPSMIN, біти 51:48 }
  C.Enabled := (C.Cc and CC_EN) <> 0;
  C.Ready := (C.Csts and CSTS_RDY) <> 0;
  C.Fatal := (C.Csts and CSTS_CFS) <> 0;
  C.Inventoried := True;
  WsmNvmeInventory := True;
end;

function WsmNvmeMapBytes(const C: TNvmeCtrl): QWord;
begin
  { Дзвінки: SQ0 tail, CQ0 head, SQ1 tail, CQ1 head, кожен через (4 shl DSTRD) байтів. }
  WsmNvmeMapBytes := QWord(R_DOORBELL) + QWord(4) * (QWord(4) shl C.Dstrd);
  WsmNvmeMapBytes := (WsmNvmeMapBytes + $FFF) and not QWord($FFF);
end;

{ ---- керування станом контролера ---- }

function PollCsts(const C: TNvmeCtrl; Want: LongWord; Budget: LongWord;
  var Mmio: Boolean; var Fatal: Boolean): Boolean;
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
      PollCsts := False; Exit;
    end;
    if (V and CSTS_RDY) = Want then
      begin PollCsts := True; Exit; end;
    if (Want <> 0) and ((V and CSTS_CFS) <> 0) then
    begin
      Fatal := True;
      PollCsts := False; Exit;
    end;
    Inc(N);
  end;
  PollCsts := False;
end;

{ CC.EN = 0 і чекати RDY = 0. Решту бітів CC зберігає. }
function DisableCtrl(const C: TNvmeCtrl; Budget: LongWord; var Error: TNvmeError): Boolean;
var
  V: LongWord;
  Mmio, Fatal: Boolean;
begin
  DisableCtrl := False;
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
  DisableCtrl := True;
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
  if Q = QID_ADMIN then SqPtr := D.Mem + PG_ASQ * WSM_NVME_PAGE
  else SqPtr := D.Mem + PG_ISQ * WSM_NVME_PAGE;
end;

function CqPtr(const D: TNvmeDisk; Q: LongWord): PByte;
begin
  if Q = QID_ADMIN then CqPtr := D.Mem + PG_ACQ * WSM_NVME_PAGE
  else CqPtr := D.Mem + PG_ICQ * WSM_NVME_PAGE;
end;

function PagePhys(const D: TNvmeDisk; Page: LongWord): QWord;
begin
  PagePhys := D.MemPhys + QWord(Page) * WSM_NVME_PAGE;
end;

{ Прибрати записи завершень, що дісталися цій сесії від попередньої.

  Викликається лише на межі сесії: у черзі Q ще немає жодної нашої команди, тож
  контролер не має права тримати в ній записи завершень. Запис із нашою фазою,
  що вже лежить у черзі, не може бути відповіддю на нашу команду — він від
  попередньої сесії або від попереднього власника контролера (у QEMU 8.2
  nvme_ctrl_reset не скасовує вже відправлені запити, і запізніле завершення
  сідає в слот 0 нової черги з новою фазою).

  Пам'ять черги наша, тож приводимо її до початкового стану — рівно те, що
  зробив би контролер, який поважає скидання. Перевірку CID/SQID це не
  послаблює: чуже завершення під час опитування далі дає neBadCompletion, а
  справжня відмова пристрою — neCommandTimeout. }
procedure ClearStaleCq(var D: TNvmeDisk; Q: LongWord);
var
  Cq, E: PByte;
  I, Dw3: LongWord;
  Found: Boolean;
begin
  { Обидва виклики стаються до першої команди в черзі, коли Phase = 1. Із
    Phase = 0 порожні слоти теж збіглися б із фазою, і драйвер «прибрав» би
    чотири неіснуючі записи — тому перевіряємо, а не припускаємо. }
  if D.Phase[Q] <> 1 then
    Exit;
  Cq := CqPtr(D, Q);
  Found := False;
  for I := 0 to WSM_NVME_QDEPTH - 1 do
  begin
    E := Cq + I * CQ_ENTRY;
    Dw3 := Get32(E, 12);
    if ((Dw3 shr 16) and 1) = D.Phase[Q] then
    begin
      D.StaleDw3 := Dw3;
      Inc(D.StaleCq);
      Found := True;
    end;
  end;
  if Found then
  begin
    FillChar(Cq^, WSM_NVME_PAGE, 0);
    if D.Ctrl <> nil then
      Fence(D.Ctrl^);
  end;
end;

function Doorbell(const D: TNvmeDisk; Q: LongWord; IsCq: Boolean): LongWord;
var
  Idx: LongWord;
begin
  Idx := 2 * Q;
  if IsCq then
    Inc(Idx);
  Doorbell := R_DOORBELL + Idx * (LongWord(4) shl D.Ctrl^.Dstrd);
end;

{ Дозволені лише ці пари (черга, код). Усе інше відхиляється до запису в чергу. }
function Allowed(Q, Op: LongWord): Boolean;
begin
  if Q = QID_ADMIN then
    Allowed := (Op = OP_ADM_IDENTIFY) or (Op = OP_ADM_CREATE_CQ) or (Op = OP_ADM_CREATE_SQ) or
      (Op = OP_ADM_DELETE_SQ) or (Op = OP_ADM_DELETE_CQ)
  else if Q = QID_IO then
    Allowed := Op = OP_IO_READ
  else
    Allowed := False;
end;

function RunCmd(var D: TNvmeDisk; Q, Op, Nsid: LongWord; Prp1: QWord; Cdw10, Cdw11, Cdw12: LongWord;
  var Error: TNvmeError): Boolean;
var
  C: PNvmeCtrl;
  Sq, Cq, E: PByte;
  Cid, Dw2, Dw3, Tail, N, Csts: LongWord;
begin
  RunCmd := False;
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

  { Опитування запису завершення: біт фази інвертується щоразу, коли черга обходить коло. }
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
    { Запам'ятати чужий запис, щоб приймальня могла його назвати. Поведінка
      не змінюється: це й далі відмова neBadCompletion. }
    D.BadDw2 := Dw2;
    D.BadDw3 := Dw3;
    D.BadCid := Dw3 and $FFFF;
    D.BadSqid := Dw2 shr 16;
    D.BadWantedCid := Cid;
    D.BadWantedSqid := Q;
    Error := neBadCompletion;
    Exit;
  end;
  D.LastStatus := Dw3 shr 17;
  if D.LastStatus <> 0 then
  begin
    Error := neCommandStatus;
    Exit;
  end;
  RunCmd := True;
end;

{ Команда з автоматичним переходом у стан збою. }
function Exec(var D: TNvmeDisk; Q, Op, Nsid: LongWord; Prp1: QWord; Cdw10, Cdw11, Cdw12: LongWord;
  var Error: TNvmeError): Boolean;
begin
  Exec := RunCmd(D, Q, Op, Nsid, Prp1, Cdw10, Cdw11, Cdw12, Error);
  if (not Exec) and (Error <> neNotOpen) and (Error <> neForbidden) then
    Poison(D, Error);
end;

{ ---- Identify ---- }

procedure CleanModel(var D: TNvmeDisk; P: PByte);
var
  I, Len: LongInt;
  Ch: Byte;
begin
  { Довжина - до останнього видимого знака: хвіст пробілів і сміття не беремо. }
  Len := 0;
  for I := 0 to 39 do
  begin
    Ch := P[24 + I];
    if (Ch > 32) and (Ch <= 126) and (Ch <> Ord('?')) then
      Len := I + 1;
  end;
  D.Model := '';
  for I := 0 to Len - 1 do
  begin
    Ch := P[24 + I];
    if (Ch < 32) or (Ch > 126) then
      Ch := Ord('?');
    D.Model := D.Model + Char(Ch);
  end;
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
  BufZeroOrOnes := Zero or Ones;
end;

function ParseController(var D: TNvmeDisk; var Error: TNvmeError): Boolean;
var
  P: PByte;
  Sqes, Cqes: Byte;
begin
  ParseController := False;
  Error := neNone;
  P := D.Mem + PG_IDENT * WSM_NVME_PAGE;
  if BufZeroOrOnes(P, 512) then
  begin
    Error := neIdentifyBad;
    Exit;
  end;
  { SQES/CQES: младший ніббл це обов'язковий розмір, старший найбільший. Потрібні 6 і 4. }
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
  ParseController := True;
end;

function ParseNamespace(var D: TNvmeDisk; var Error: TNvmeError): Boolean;
var
  P: PByte;
  Nlbaf, Flbas, Idx, Lbaf, Lbads, Ms: LongWord;
  Lo, Hi: LongWord;
begin
  ParseNamespace := False;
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
  ParseNamespace := True;
end;

{ ---- відкриття ---- }

function WsmNvmeOpen(var C: TNvmeCtrl; Mem: PByte; MemPhys: QWord; Budget: LongWord;
  var D: TNvmeDisk; var Error: TNvmeError): Boolean;
var
  V: LongWord;
  Mmio, Fatal: Boolean;
  Nsid: LongWord;
  Ident: PByte;
begin
  WsmNvmeOpen := False;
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

  { 1. Тихий контролер: EN = 0, RDY = 0. Якщо не вийшло, більше нічого не чіпаємо. }
  if not DisableCtrl(C, Budget, Error) then
    Exit;
  { Do not touch queue memory until the previous controller session is quiescent. }
  Fence(C);
  FillChar(Mem^, WSM_NVME_DMA_BYTES, 0);
  Fence(C);
  { 2. Усі переривання замасковані: працюємо опитуванням. }
  if not Wr(C, R_INTMS, $FFFFFFFF) then
  begin
    Error := neMmio;
    Exit;
  end;
  { 3. Адмін-черги: AQA (ACQS << 16 | ASQS), ASQ, ACQ. }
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
  { 4. Увімкнути: набір команд NVM (CSS 0), сторінка 4096 (MPS 0), кругова черга (AMS 0). }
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

  { 5. Identify Controller (CNS 1). Перед першою командою в адмін-черзі
    пересвідчимось, що в її черзі завершень не лежить чужий запис. }
  ClearStaleCq(D, QID_ADMIN);
  FillChar(Ident^, WSM_NVME_PAGE, 0);
  if not Exec(D, QID_ADMIN, OP_ADM_IDENTIFY, 0, PagePhys(D, PG_IDENT), 1, 0, 0, Error) then
    Exit;
  if not ParseController(D, Error) then
  begin
    Poison(D, Error);
    Exit;
  end;

  { 6. Простір імен: перший активний із CNS 2 (з NVMe 1.1), інакше NSID 1. }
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

  { 7. Пара черг вводу-виводу: спершу CQ, потім SQ, що на неї посилається. }
  if not Exec(D, QID_ADMIN, OP_ADM_CREATE_CQ, 0, PagePhys(D, PG_ICQ),
    ((WSM_NVME_QDEPTH - 1) shl 16) or QID_IO, 1, 0, Error) then
    Exit;
  if not Exec(D, QID_ADMIN, OP_ADM_CREATE_SQ, 0, PagePhys(D, PG_ISQ),
    ((WSM_NVME_QDEPTH - 1) shl 16) or QID_IO, 1 or (QID_IO shl 16), 0, Error) then
    Exit;
  D.IoReady := True;
  { Те саме для I/O-черги: чужий запис міг сісти в неї, поки контролер
    перезапускався, і тоді перше читання вікна впало б neBadCompletion. }
  ClearStaleCq(D, QID_IO);
  WsmNvmeOpen := True;
end;

function WsmNvmeReadSector(var D: TNvmeDisk; Lba: QWord; var Buffer: TBlockBuffer;
  var Error: TNvmeError): Boolean;
var
  P: PByte;
begin
  WsmNvmeReadSector := False;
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
  WsmNvmeReadSector := True;
end;

procedure WsmNvmeClose(var D: TNvmeDisk);
var
  E: TNvmeError;
begin
  if (D.Ctrl = nil) or (not D.Opened) or D.Failed then
    Exit;
  if D.IoReady then
  begin
    { Лише спроба: збій при видаленні черг не важливий, бо далі контролер вимикається. }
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
  BlockRead := WsmNvmeReadSector(PNvmeDisk(Context)^, Index, Buffer, E);
end;

procedure WsmNvmeAsBlockDevice(var D: TNvmeDisk; var Dev: TBlockDevice);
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
