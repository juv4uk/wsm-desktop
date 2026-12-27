{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самотест NVMe (K6) на хості, з моделлю контролера.

  Модель відтворює правила NVMe, які драйвер обіцяє дотримуватись: порядок вимкнення й
  вмикання (CC.EN/CSTS.RDY), адмін-регістри лише при вимкненому контролері, поля CC,
  формат 64-байтових записів SQ, фаза записів CQ, дверні дзвінки з кроком CAP.DSTRD,
  створення черг у правильному порядку, лише PRP1 у межах арени. Вона записує порушення,
  а не лише відповідає: тест червоніє, якщо драйвер змінив адмін-регістр при працюючому
  контролері, відправив команду поза дозволеним переліком (Write у черзі вводу-виводу
  тощо), вийшов за арену чи запросив більше одного сектора.

  Це доводить логіку драйвера й чесність моделі за специфікацією, а не поведінку
  справжнього Kingston чи будь-якого іншого контролера.
}
program wsm_nvme_selftest;

{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}

uses
  SysUtils, wsm_block, wsm_nvme;

const
  Base = QWord($FEBF0000);
  ArenaBytes = WSM_NVME_DMA_BYTES;
  QD = WSM_NVME_QDEPTH;

type
  TModel = record
    Cap: QWord;
    Vs, Cc, Csts, Intms, Aqa: LongWord;
    Asq, Acq: QWord;
    Mem: PByte;
    MemPhys: QWord;
    Disk: PByte;
    Sectors: QWord;
    NsId: LongWord;              { активний простір імен моделі }
    ListFirst: LongWord;         { що віддає Identify CNS 2 }
    CtrlData, NsData: array[0..4095] of Byte;
    { стан черг пристрою }
    AHead, ACqTail, ACqPhase, ACqHeadSeen: LongWord;
    IoSq, IoCq: QWord;
    IoSqOn, IoCqOn: Boolean;
    IHead, ICqTail, ICqPhase, ICqHeadSeen: LongWord;
    { поведінка пристрою }
    EnableStuck, DisableStuck, FatalOnEnable, NoComplete, WrongCid, WrongSqid: Boolean;
    PlantStale: Boolean;         { садити запізніле завершення попередньої сесії }
    FailOp: LongInt;             { код адмін-команди, що поверне помилку; -1 жодна }
    FailIo: Boolean;
    Dstrd: LongWord;
    CheckArenaBeforeDisable, ArenaClearedEarly: Boolean;
    FailAt: LongInt;             { номер доступу, що відмовить; -1 ніколи }
    { облік }
    Accesses, Writes, Fences: LongInt;
    Violations, Forbidden: LongInt;
    AdminSeen: array[0..255] of LongInt;
    IoSeen: array[0..255] of LongInt;
    Cns2Seen, EnableCount, IoDone: LongInt;
    ReadNsid: LongWord;
    LastViolation: string[100];
  end;
  PModel = ^TModel;

var
  Checks, Failures: LongInt;
  M: TModel;
  Arena: PByte;
  ArenaRaw: Pointer;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

procedure Violate(var Mo: TModel; const S: string);
begin
  Inc(Mo.Violations);
  Mo.LastViolation := S;
end;

function Rd32(P: PByte): LongWord;
begin
  Rd32 := LongWord(P[0]) or (LongWord(P[1]) shl 8) or (LongWord(P[2]) shl 16) or
    (LongWord(P[3]) shl 24);
end;

procedure Wr32(P: PByte; V: LongWord);
begin
  P[0] := Byte(V and $FF);
  P[1] := Byte((V shr 8) and $FF);
  P[2] := Byte((V shr 16) and $FF);
  P[3] := Byte((V shr 24) and $FF);
end;

function InArena(const Mo: TModel; Phys, Len: QWord): Boolean;
begin
  InArena := (Phys >= Mo.MemPhys) and (Phys + Len <= Mo.MemPhys + ArenaBytes);
end;

function PtrOf(const Mo: TModel; Phys: QWord): PByte;
begin
  PtrOf := Mo.Mem + (Phys - Mo.MemPhys);
end;

{ Сторінка арени для запису DMA: вирівняна, у межах, не збігається з жодною чергою. }
function DmaPageOk(var Mo: TModel; Phys: QWord; const What: string): Boolean;
begin
  DmaPageOk := False;
  if (Phys and 4095) <> 0 then
  begin
    Violate(Mo, What + ': PRP1 не вирівняно');
    Exit;
  end;
  if not InArena(Mo, Phys, 4096) then
  begin
    Violate(Mo, What + ': PRP1 поза ареною');
    Exit;
  end;
  DmaPageOk := True;
end;

function IsQueuePage(const Mo: TModel; Phys: QWord): Boolean;
begin
  IsQueuePage := (Phys = Mo.Asq) or (Phys = Mo.Acq) or (Mo.IoSqOn and (Phys = Mo.IoSq)) or
    (Mo.IoCqOn and (Phys = Mo.IoCq));
end;

procedure PostCqe(var Mo: TModel; Q: LongWord; Cid, Status, SqHead: LongWord);
var
  E: PByte;
  Phase, Tail, HeadSeen, UseCid, UseQ: LongWord;
begin
  if Mo.NoComplete then
    Exit;
  if Q = 0 then
  begin
    Phase := Mo.ACqPhase; Tail := Mo.ACqTail; HeadSeen := Mo.ACqHeadSeen;
    E := PtrOf(Mo, Mo.Acq) + Tail * 16;
  end
  else
  begin
    Phase := Mo.ICqPhase; Tail := Mo.ICqTail; HeadSeen := Mo.ICqHeadSeen;
    E := PtrOf(Mo, Mo.IoCq) + Tail * 16;
  end;
  if ((Tail + 1) mod QD) = HeadSeen then
  begin
    Violate(Mo, 'черга завершень переповнена: драйвер не відсунув head');
    Exit;
  end;
  UseCid := Cid;
  UseQ := Q;
  if Mo.WrongCid then UseCid := (Cid + 1) and $FFFF;
  if Mo.WrongSqid then UseQ := 7;
  Wr32(E, 0);
  Wr32(E + 4, 0);
  Wr32(E + 8, SqHead or (UseQ shl 16));
  Wr32(E + 12, UseCid or (Phase shl 16) or (Status shl 17));
  Tail := (Tail + 1) mod QD;
  if Tail = 0 then Phase := Phase xor 1;
  if Q = 0 then
  begin
    Mo.ACqTail := Tail; Mo.ACqPhase := Phase;
  end
  else
  begin
    Mo.ICqTail := Tail; Mo.ICqPhase := Phase;
  end;
end;

{ Запізніле завершення попередньої сесії.

  QEMU 8.2 у nvme_ctrl_reset() звільняє SQ/CQ, не скасовуючи вже відправлені
  запити: nvme_post_cqes() бере sq_id з живої черги, а фазу — з поточної, тож
  завершення сідає в слот 0 нової черги з новою фазою і чужим CID. Саме це
  давало `DISKREAD read=FAIL err=14` на першому читанні вікна «Диски». }
procedure PlantStaleCqe(var Mo: TModel; Q: LongWord);
var
  E: PByte;
begin
  if Q = 0 then
  begin
    if not InArena(Mo, Mo.Acq, 4096) then
      Exit;
    E := PtrOf(Mo, Mo.Acq);
  end
  else
  begin
    if not InArena(Mo, Mo.IoCq, 4096) then
      Exit;
    E := PtrOf(Mo, Mo.IoCq);
  end;
  Wr32(E, 0);
  Wr32(E + 4, 0);
  Wr32(E + 8, 0);                      { SQHD 0, SQID 0 }
  Wr32(E + 12, $BEEF or (1 shl 16));   { чужий CID, фаза 1 }
end;

procedure CopyIdentify(var Mo: TModel; Phys: QWord; Src: PByte);
begin
  Move(Src^, PtrOf(Mo, Phys)^, 4096);
end;

procedure ExecAdmin(var Mo: TModel; NewHead: LongWord);
var
  E: PByte;
  Dw0, Cid, Nsid, D10, D11: LongWord;
  Op: Byte;
  Prp1, Prp2: QWord;
  Status: LongWord;
  Cns: LongWord;
  Tmp: array[0..4095] of Byte;
begin
  E := PtrOf(Mo, Mo.Asq) + Mo.AHead * 64;
  Dw0 := Rd32(E);
  Op := Byte(Dw0 and $FF);
  Cid := Dw0 shr 16;
  if ((Dw0 shr 8) and $FF) <> 0 then
    Violate(Mo, 'FUSE чи резерв у DW0');
  Nsid := Rd32(E + 4);
  Prp1 := QWord(Rd32(E + 24)) or (QWord(Rd32(E + 28)) shl 32);
  Prp2 := QWord(Rd32(E + 32)) or (QWord(Rd32(E + 36)) shl 32);
  D10 := Rd32(E + 40);
  D11 := Rd32(E + 44);
  if Prp2 <> 0 then
    Violate(Mo, 'PRP2 не нуль');
  if (Rd32(E + 48) <> 0) or (Rd32(E + 52) <> 0) or (Rd32(E + 56) <> 0) or (Rd32(E + 60) <> 0) or
    (Rd32(E + 8) <> 0) or (Rd32(E + 12) <> 0) or (Rd32(E + 16) <> 0) or (Rd32(E + 20) <> 0) then
    Violate(Mo, 'ненульові зарезервовані слова команди');
  Inc(Mo.AdminSeen[Op]);
  Status := 0;
  if not (Op in [$00, $01, $04, $05, $06]) then
  begin
    Inc(Mo.Forbidden);
    Status := $01;
  end
  else if (Mo.FailOp >= 0) and (Op = Mo.FailOp) then
    Status := $02
  else
    case Op of
      $06:
        begin
          Cns := D10 and $FF;
          if (D10 shr 8) <> 0 then
            Violate(Mo, 'Identify: CNTID/CNS-поле не нуль');
          if not DmaPageOk(Mo, Prp1, 'Identify') then
            Status := $02
          else
          begin
            if IsQueuePage(Mo, Prp1) then
              Violate(Mo, 'Identify пише в сторінку черги');
            case Cns of
              1:
                begin
                  if Nsid <> 0 then Violate(Mo, 'Identify Controller з NSID');
                  CopyIdentify(Mo, Prp1, @Mo.CtrlData[0]);
                end;
              2:
                begin
                  Inc(Mo.Cns2Seen);
                  if Mo.Vs < $00010100 then
                    Status := $02
                  else
                  begin
                    FillChar(Tmp, SizeOf(Tmp), 0);
                    Wr32(@Tmp[0], Mo.ListFirst);
                    CopyIdentify(Mo, Prp1, @Tmp[0]);
                  end;
                end;
              0:
                begin
                  Mo.ReadNsid := Nsid;
                  if Nsid = Mo.NsId then
                    CopyIdentify(Mo, Prp1, @Mo.NsData[0])
                  else
                  begin
                    FillChar(Tmp, SizeOf(Tmp), 0);
                    CopyIdentify(Mo, Prp1, @Tmp[0]);
                  end;
                end;
            else
              Violate(Mo, 'Identify з несподіваним CNS');
              Status := $02;
            end;
          end;
        end;
      $05:
        begin
          if ((D10 and $FFFF) <> 1) or ((D10 shr 16) <> QD - 1) then
            Violate(Mo, 'Create CQ: QID/QSIZE');
          if (D11 and 1) = 0 then
            Violate(Mo, 'Create CQ: не суцільна');
          if (D11 and 2) <> 0 then
            Violate(Mo, 'Create CQ: переривання ввімкнено');
          if (D11 shr 16) <> 0 then
            Violate(Mo, 'Create CQ: вектор переривання не нуль');
          if not DmaPageOk(Mo, Prp1, 'Create CQ') then
            Status := $02
          else if IsQueuePage(Mo, Prp1) or Mo.IoCqOn then
          begin
            Violate(Mo, 'Create CQ: сторінка зайнята чи черга вже є');
            Status := $02;
          end
          else
          begin
            Mo.IoCq := Prp1; Mo.IoCqOn := True;
            Mo.ICqTail := 0; Mo.ICqPhase := 1; Mo.ICqHeadSeen := 0;
            FillChar(PtrOf(Mo, Prp1)^, 4096, $5A);
          end;
        end;
      $01:
        begin
          if ((D10 and $FFFF) <> 1) or ((D10 shr 16) <> QD - 1) then
            Violate(Mo, 'Create SQ: QID/QSIZE');
          if (D11 and 1) = 0 then
            Violate(Mo, 'Create SQ: не суцільна');
          if ((D11 shr 1) and 3) <> 0 then
            Violate(Mo, 'Create SQ: пріоритет не нуль');
          if not Mo.IoCqOn then
          begin
            Violate(Mo, 'Create SQ раніше за Create CQ');
            Status := $02;
          end
          else if (D11 shr 16) <> 1 then
          begin
            Violate(Mo, 'Create SQ: CQID не 1');
            Status := $02;
          end
          else if not DmaPageOk(Mo, Prp1, 'Create SQ') then
            Status := $02
          else if IsQueuePage(Mo, Prp1) or Mo.IoSqOn then
          begin
            Violate(Mo, 'Create SQ: сторінка зайнята чи черга вже є');
            Status := $02;
          end
          else
          begin
            Mo.IoSq := Prp1; Mo.IoSqOn := True; Mo.IHead := 0;
            if Mo.PlantStale then
              PlantStaleCqe(Mo, 1);
          end;
        end;
      $00:
        begin
          if (D10 and $FFFF) <> 1 then Violate(Mo, 'Delete SQ: не черга 1');
          if not Mo.IoSqOn then Status := $02 else Mo.IoSqOn := False;
        end;
      $04:
        begin
          if (D10 and $FFFF) <> 1 then Violate(Mo, 'Delete CQ: не черга 1');
          if Mo.IoSqOn then
          begin
            Violate(Mo, 'Delete CQ раніше за Delete SQ');
            Status := $02;
          end
          else if not Mo.IoCqOn then Status := $02
          else Mo.IoCqOn := False;
        end;
    end;
  PostCqe(Mo, 0, Cid, Status, NewHead);
end;

procedure ExecIo(var Mo: TModel; NewHead: LongWord);
var
  E: PByte;
  Dw0, Cid, Nsid, Status: LongWord;
  Op: Byte;
  Prp1, Prp2, Slba: QWord;
begin
  E := PtrOf(Mo, Mo.IoSq) + Mo.IHead * 64;
  Dw0 := Rd32(E);
  Op := Byte(Dw0 and $FF);
  Cid := Dw0 shr 16;
  if ((Dw0 shr 8) and $FF) <> 0 then
    Violate(Mo, 'I/O: FUSE чи резерв у DW0');
  Nsid := Rd32(E + 4);
  Prp1 := QWord(Rd32(E + 24)) or (QWord(Rd32(E + 28)) shl 32);
  Prp2 := QWord(Rd32(E + 32)) or (QWord(Rd32(E + 36)) shl 32);
  Slba := QWord(Rd32(E + 40)) or (QWord(Rd32(E + 44)) shl 32);
  Inc(Mo.IoSeen[Op]);
  Status := 0;
  if Op <> $02 then
  begin
    Inc(Mo.Forbidden);
    Status := $01;
  end
  else
  begin
    Inc(Mo.IoDone);
    if Prp2 <> 0 then Violate(Mo, 'Read: PRP2 не нуль');
    if Rd32(E + 48) <> 0 then
      Violate(Mo, 'Read: NLB не нуль (більше одного сектора) чи прапори');
    if Nsid <> Mo.NsId then
    begin
      Violate(Mo, 'Read: не той простір імен');
      Status := $0B;
    end
    else if not DmaPageOk(Mo, Prp1, 'Read') then
      Status := $02
    else if IsQueuePage(Mo, Prp1) then
    begin
      Violate(Mo, 'Read пише в сторінку черги');
      Status := $02;
    end
    else if Mo.FailIo then
      Status := $81
    else if Slba >= Mo.Sectors then
      Status := $80
    else
      Move((Mo.Disk + Slba * 512)^, PtrOf(Mo, Prp1)^, 512);
  end;
  PostCqe(Mo, 1, Cid, Status, NewHead);
end;

procedure RunQueue(var Mo: TModel; Q: LongWord; NewTail: LongWord);
var
  Guard: LongWord;
begin
  if NewTail >= QD then
  begin
    Violate(Mo, 'хвіст SQ поза глибиною');
    Exit;
  end;
  Guard := 0;
  if Q = 0 then
    while Mo.AHead <> NewTail do
    begin
      ExecAdmin(Mo, (Mo.AHead + 1) mod QD);
      Mo.AHead := (Mo.AHead + 1) mod QD;
      Inc(Guard);
      if Guard > QD then Break;
    end
  else
  begin
    if not Mo.IoSqOn then
    begin
      Violate(Mo, 'дзвінок у неіснуючу I/O SQ');
      Exit;
    end;
    while Mo.IHead <> NewTail do
    begin
      ExecIo(Mo, (Mo.IHead + 1) mod QD);
      Mo.IHead := (Mo.IHead + 1) mod QD;
      Inc(Guard);
      if Guard > QD then Break;
    end;
  end;
end;

procedure ResetQueues(var Mo: TModel);
begin
  Mo.AHead := 0; Mo.ACqTail := 0; Mo.ACqPhase := 1; Mo.ACqHeadSeen := 0;
  Mo.IoSqOn := False; Mo.IoCqOn := False;
  Mo.IHead := 0; Mo.ICqTail := 0; Mo.ICqPhase := 1; Mo.ICqHeadSeen := 0;
end;

function MRead(Context: Pointer; Physical: QWord; Width: Byte; var Value: LongWord): Boolean; cdecl;
var
  Mo: PModel;
  Off: QWord;
begin
  Mo := PModel(Context);
  Value := 0;
  Inc(Mo^.Accesses);
  if (Mo^.FailAt >= 0) and (Mo^.Accesses - 1 = Mo^.FailAt) then
    begin MRead := False; Exit; end;
  if Width <> 4 then
    Violate(Mo^, 'доступ не 32-бітний');
  Off := Physical - Base;
  case Off of
    $00: Value := LongWord(Mo^.Cap and $FFFFFFFF);
    $04:
      if Mo^.Cap = QWord($FFFFFFFFFFFFFFFF) then Value := $FFFFFFFF
      else Value := (LongWord(Mo^.Cap shr 32) and not LongWord($F)) or Mo^.Dstrd;
    $08: Value := Mo^.Vs;
    $14: Value := Mo^.Cc;
    $1C: Value := Mo^.Csts;
  else
    Violate(Mo^, 'читання несподіваного регістра');
  end;
  MRead := True;
end;

procedure HandleCc(var Mo: TModel; V: LongWord);
begin
  if ((Mo.Cc and 1) <> 0) and ((V and 1) <> 0) then
    Violate(Mo, 'CC змінено при ввімкненому контролері');
  if ((V and 1) <> 0) and ((Mo.Cc and 1) = 0) then
  begin
    Inc(Mo.EnableCount);
    if ((V shr 16) and $F) <> 6 then Violate(Mo, 'IOSQES не 6');
    if ((V shr 20) and $F) <> 4 then Violate(Mo, 'IOCQES не 4');
    if ((V shr 7) and $F) <> 0 then Violate(Mo, 'MPS не 0');
    if ((V shr 4) and 7) <> 0 then Violate(Mo, 'CSS не 0');
    if ((V shr 11) and 7) <> 0 then Violate(Mo, 'AMS не 0');
    if ((V shr 14) and 3) <> 0 then Violate(Mo, 'SHN не 0');
    if (Mo.Aqa and $FFF) <> QD - 1 then Violate(Mo, 'ASQS не QDEPTH-1');
    if ((Mo.Aqa shr 16) and $FFF) <> QD - 1 then Violate(Mo, 'ACQS не QDEPTH-1');
    if (Mo.Asq = 0) or (Mo.Acq = 0) or (Mo.Asq = Mo.Acq) or (not InArena(Mo, Mo.Asq, 4096)) or
      (not InArena(Mo, Mo.Acq, 4096)) or ((Mo.Asq and 4095) <> 0) or ((Mo.Acq and 4095) <> 0) then
      Violate(Mo, 'ASQ/ACQ не задано, збігаються, поза ареною чи не вирівняні');
    if Mo.Intms <> $FFFFFFFF then
      Violate(Mo, 'переривання не замасковано');
    ResetQueues(Mo);
    Mo.Cc := V;
    if Mo.PlantStale then
      PlantStaleCqe(Mo, 0);
    if Mo.FatalOnEnable then
      Mo.Csts := 2
    else if not Mo.EnableStuck then
      Mo.Csts := Mo.Csts or 1;
  end
  else if (V and 1) = 0 then
  begin

    if Mo.CheckArenaBeforeDisable then
    begin
      if (Mo.Mem = nil) or (Mo.Mem[0] <> $A5) then
        Mo.ArenaClearedEarly := True;
      Mo.CheckArenaBeforeDisable := False;
    end;
    Mo.Cc := V;
    if not Mo.DisableStuck then
      Mo.Csts := Mo.Csts and not LongWord(1);
    ResetQueues(Mo);
  end;
end;

function MWrite(Context: Pointer; Physical: QWord; Width: Byte; Value: LongWord): Boolean; cdecl;
var
  Mo: PModel;
  Off, Rel: QWord;
  Stride: LongWord;
begin
  Mo := PModel(Context);
  Inc(Mo^.Accesses);
  if (Mo^.FailAt >= 0) and (Mo^.Accesses - 1 = Mo^.FailAt) then
    begin MWrite := False; Exit; end;
  Inc(Mo^.Writes);
  if Width <> 4 then
    Violate(Mo^, 'доступ не 32-бітний');
  Off := Physical - Base;
  if Off >= $1000 then
  begin
    Stride := LongWord(4) shl Mo^.Dstrd;
    Rel := Off - $1000;
    if (Rel mod Stride) <> 0 then
      Violate(Mo^, 'дверний дзвінок не на кроці DSTRD')
    else
      case Rel div Stride of
        0: RunQueue(Mo^, 0, Value);
        1:
          begin
            if Value >= QD then Violate(Mo^, 'head CQ0 поза глибиною');
            Mo^.ACqHeadSeen := Value;
          end;
        2: RunQueue(Mo^, 1, Value);
        3:
          begin
            if not Mo^.IoCqOn then Violate(Mo^, 'дзвінок у неіснуючу I/O CQ');
            if Value >= QD then Violate(Mo^, 'head CQ1 поза глибиною');
            Mo^.ICqHeadSeen := Value;
          end;
      else
        Violate(Mo^, 'дзвінок у несподівану чергу');
      end;
    MWrite := True; Exit;
  end;
  case Off of
    $0C: Mo^.Intms := Value;
    $14: HandleCc(Mo^, Value);
    $24, $28, $2C, $30, $34:
      begin
        if (Mo^.Cc and 1) <> 0 then
          Violate(Mo^, 'адмін-регістр змінено при ввімкненому контролері');
        case Off of
          $24: Mo^.Aqa := Value;
          $28: Mo^.Asq := (Mo^.Asq and QWord($FFFFFFFF00000000)) or Value;
          $2C: Mo^.Asq := (Mo^.Asq and $FFFFFFFF) or (QWord(Value) shl 32);
          $30: Mo^.Acq := (Mo^.Acq and QWord($FFFFFFFF00000000)) or Value;
          $34: Mo^.Acq := (Mo^.Acq and $FFFFFFFF) or (QWord(Value) shl 32);
        end;
      end;
  else
    Violate(Mo^, 'запис у несподіваний регістр');
  end;
  MWrite := True;
end;

procedure MFence(Context: Pointer);
begin
  Inc(PModel(Context)^.Fences);
end;

procedure SetStr(P: PByte; const S: string; Len: LongInt);
var
  I: LongInt;
begin
  for I := 0 to Len - 1 do
    if I < Length(S) then P[I] := Ord(S[I + 1]) else P[I] := 32;
end;

procedure DefaultData(var Mo: TModel);
var
  Lo, Hi: LongWord;
begin
  FillChar(Mo.CtrlData, SizeOf(Mo.CtrlData), 0);
  Mo.CtrlData[0] := $0F; Mo.CtrlData[1] := $1D;
  SetStr(@Mo.CtrlData[4], 'SERIAL0123456789', 20);
  SetStr(@Mo.CtrlData[24], 'WSM TEST NVME', 40);
  Mo.CtrlData[512] := $66;
  Mo.CtrlData[513] := $44;
  Wr32(@Mo.CtrlData[516], 1);
  FillChar(Mo.NsData, SizeOf(Mo.NsData), 0);
  Lo := LongWord(Mo.Sectors and $FFFFFFFF);
  Hi := LongWord(Mo.Sectors shr 32);
  Wr32(@Mo.NsData[0], Lo); Wr32(@Mo.NsData[4], Hi);
  Wr32(@Mo.NsData[8], Lo); Wr32(@Mo.NsData[12], Hi);
  Mo.NsData[25] := 1;        { NLBAF: два формати }
  Mo.NsData[26] := 0;        { FLBAS: формат 0 }
  Wr32(@Mo.NsData[128], 9 shl 16);     { формат 0: 512, без метаданих }
  Wr32(@Mo.NsData[132], 12 shl 16);    { формат 1: 4096 }
end;

procedure InitModel(var Mo: TModel; Phys: QWord; Sectors: QWord);
var
  I: QWord;
begin
  FillChar(Mo, SizeOf(Mo), 0);
  { MQES 255, TO 20, DSTRD 0, CSS бит 37 (NVM), MPSMIN 0. }
  Mo.Cap := QWord(255) or (QWord(20) shl 24) or (QWord(1) shl 37);
  Mo.Vs := $00010400;
  Mo.Mem := Arena;
  Mo.MemPhys := Phys;
  Mo.FailAt := -1;
  Mo.FailOp := -1;
  Mo.Sectors := Sectors;
  Mo.NsId := 1;
  Mo.ListFirst := 1;
  Mo.ACqPhase := 1;
  Mo.ICqPhase := 1;
  GetMem(Mo.Disk, Sectors * 512);
  for I := 0 to Sectors * 512 - 1 do
    Mo.Disk[I] := Byte((I * 7 + I div 512) and $FF);
  DefaultData(Mo);
end;

procedure FreeModel(var Mo: TModel);
begin
  if Mo.Disk <> nil then
    FreeMem(Mo.Disk);
  Mo.Disk := nil;
end;

function Env: TNvmeEnv;
begin
  Env.Context := @M;
  Env.MmioRead := @MRead;
  Env.MmioWrite := @MWrite;
  Env.Fence := @MFence;
end;

function DiskSum(const Mo: TModel): LongWord;
var
  I: QWord;
begin
  DiskSum := 0;
  for I := 0 to Mo.Sectors * 512 - 1 do
    DiskSum := DiskSum * 31 + Mo.Disk[I];
end;

var
  C: TNvmeCtrl;
  D: TNvmeDisk;
  Er: TNvmeError;
  Buf: TBlockBuffer;
  Dev: TBlockDevice;
  Sum0: LongWord;
  K, I: LongInt;
  Ok: Boolean;
  TotalAccesses, InvAccesses: LongInt;
  TotalForbidden, TotalViolations: LongInt;
  Payload: TBlockPayload;
  PLen: LongWord;
  BErr: TBlockError;
  EnvNoRead, EnvNoWrite: TNvmeEnv;
  Swallowed, Running, NoCode: LongInt;

  Lba: QWord;
  AllSame: Boolean;

function RamWrite(Context: Pointer; Index: QWord; const Buffer: TBlockBuffer): Boolean;
begin
  Move(Buffer[0], (PByte(Context) + Index * 512)^, 512);
  RamWrite := True;
end;

function RamFlush(Context: Pointer): Boolean;
begin
  RamFlush := True;
end;

function SameBytes(A: PByte; const B: TBlockBuffer): Boolean;
begin
  SameBytes := CompareByte(A^, B[0], 512) = 0;
end;

procedure NewModel(Phys: QWord; Sectors: QWord);
begin
  FillChar(Arena^, ArenaBytes, $A5);
  InitModel(M, Phys, Sectors);
end;

procedure Acc;
begin
  Inc(TotalForbidden, M.Forbidden);
  Inc(TotalViolations, M.Violations);
  if M.Violations <> 0 then
    WriteLn('  порушення моделі: ', M.LastViolation);
  FreeModel(M);
end;

function TryOpen(Phys: QWord; Budget: LongWord): Boolean;
begin
  if not WsmNvmeInventory(C, Env, Base, Er) then
    begin TryOpen := False; Exit; end;
  TryOpen := WsmNvmeOpen(C, Arena, Phys, Budget, D, Er);
end;

begin
  Checks := 0; Failures := 0;
  TotalForbidden := 0; TotalViolations := 0;
  GetMem(ArenaRaw, ArenaBytes + 4096);
  Arena := PByte((PtrUInt(ArenaRaw) + 4095) and not PtrUInt(4095));

  { ================= огляд ================= }
  NewModel($200000, 64);
  Ok := WsmNvmeInventory(C, Env, Base, Er);
  Check('огляд: контролер розпізнано', Ok and (Er = neNone) and C.Inventoried);
  Check('огляд: огляд нічого не пише в регістри', M.Writes = 0);
  Check('огляд: версія 1.4', C.Vs = $00010400);
  Check('огляд: CAP розібрано (MQES 255, TO 20, DSTRD 0)', (C.Mqes = 255) and (C.TimeoutUnits = 20) and
    (C.Dstrd = 0));
  Check('огляд: набір команд NVM і сторінка 4К видно', C.NvmCss and C.Page4K);
  Check('огляд: вимкнений, не готовий, без аварії', (not C.Enabled) and (not C.Ready) and (not C.Fatal));
  Check('огляд: дверні дзвінки вміщаються в 2 сторінки', WsmNvmeMapBytes(C) = $2000);
  Check('огляд: жодних порушень моделі', M.Violations = 0);
  Acc;

  NewModel($200000, 64); M.Dstrd := 4; M.Cc := 1; M.Csts := 1;
  WsmNvmeInventory(C, Env, Base, Er);
  Check('огляд: DSTRD 4 і працюючий контролер видно', (C.Dstrd = 4) and C.Enabled and C.Ready);
  Check('огляд: карта дзвінків росте з DSTRD', WsmNvmeMapBytes(C) = $2000);
  Acc;
  NewModel($200000, 64); M.Dstrd := 15;
  WsmNvmeInventory(C, Env, Base, Er);
  Check('огляд: DSTRD 15 дає велике відображення', WsmNvmeMapBytes(C) = $1000 + 4 * 131072);
  Acc;
  NewModel($200000, 64); M.Csts := 2;
  WsmNvmeInventory(C, Env, Base, Er);
  Check('огляд: аварію (CFS) видно', C.Fatal);
  Acc;

  NewModel($200000, 64);
  EnvNoRead := Env; EnvNoRead.MmioRead := nil;
  Check('огляд: порожній MmioRead відхилено', (not WsmNvmeInventory(C, EnvNoRead, Base, Er)) and
    (Er = neBadArgument));
  Check('огляд: нульова база', (not WsmNvmeInventory(C, Env, 0, Er)) and (Er = neBadArgument));
  Check('огляд: невирівняна база', (not WsmNvmeInventory(C, Env, Base + 4, Er)) and (Er = neBadArgument));
  Check('огляд: переповнення бази', (not WsmNvmeInventory(C, Env, High(QWord) - 16, Er)) and
    (Er = neBadArgument));
  Acc;

  NewModel($200000, 64); M.Cap := 0;
  Check('огляд: CAP=0 це не NVMe', (not WsmNvmeInventory(C, Env, Base, Er)) and (Er = neNotNvme) and
    (not C.Inventoried));
  Acc;
  NewModel($200000, 64); M.Cap := QWord($FFFFFFFFFFFFFFFF);
  Check('огляд: CAP=усі одиниці (знятий пристрій)', (not WsmNvmeInventory(C, Env, Base, Er)) and
    (Er = neNotNvme));
  Acc;
  NewModel($200000, 64); M.Vs := 0;
  Check('огляд: VS=0', (not WsmNvmeInventory(C, Env, Base, Er)) and (Er = neNotNvme));
  Acc;
  NewModel($200000, 64); M.Vs := $0000FFFF;
  Check('огляд: мажор версії 0', (not WsmNvmeInventory(C, Env, Base, Er)) and (Er = neNotNvme));
  Acc;
  NewModel($200000, 64); M.Vs := $FFFFFFFF;
  Check('огляд: VS=усі одиниці', (not WsmNvmeInventory(C, Env, Base, Er)) and (Er = neNotNvme));
  Acc;
  NewModel($200000, 64); M.Csts := $FFFFFFFF;
  Check('огляд: CSTS=усі одиниці', (not WsmNvmeInventory(C, Env, Base, Er)) and (Er = neNotNvme));
  Acc;

  { відмова MMIO на кожному читанні огляду }
  NewModel($200000, 64);
  WsmNvmeInventory(C, Env, Base, Er);
  TotalAccesses := M.Accesses;
  Acc;
  for K := 0 to TotalAccesses - 1 do
  begin
    NewModel($200000, 64);
    M.FailAt := K;
    Ok := WsmNvmeInventory(C, Env, Base, Er);
    if Ok or C.Inventoried or (Er <> neMmio) then
      Check('огляд: збій MMIO на доступі ' + IntToStr(K) + ' не дає готового огляду', False);
    Acc;
  end;
  Check('огляд: збій на кожному з ' + IntToStr(TotalAccesses) + ' доступів відхилено', True);

  { ================= відкриття, читання ================= }
  NewModel($200000, 64);
  Sum0 := DiskSum(M);
  Ok := TryOpen($200000, 1000);
  Check('відкриття: контролер відкрито', Ok and (Er = neNone) and D.Opened and D.IoReady);
  Check('відкриття: ємність і простір імен з Identify', (D.Sectors = 64) and (D.NsId = 1));
  Check('відкриття: модель із Identify, пробіли обрізано', D.Model = 'WSM TEST NVME');
  Check('відкриття: контролер ввімкнено один раз', (M.EnableCount = 1) and ((M.Cc and 1) = 1));
  Check('відкриття: адмін-черги задано', (M.Asq = $200000) and (M.Acq = $201000));
  Check('відкриття: I/O-черги створено на своїх сторінках', M.IoCqOn and M.IoSqOn and
    (M.IoSq = $202000) and (M.IoCq = $203000));
  Check('відкриття: адмін-команди лише Identify x3 (CNS 1, 2, 0), Create CQ, Create SQ',
    (M.AdminSeen[$06] = 3) and (M.AdminSeen[$05] = 1) and (M.AdminSeen[$01] = 1) and
    (M.AdminSeen[$00] = 0) and (M.AdminSeen[$04] = 0));
  Check('відкриття: Identify CNS 2 використано', M.Cns2Seen = 1);
  Check('відкриття: серійний номер не збережено в моделі диска', Pos('SERIAL', D.Model) = 0);
  Check('відкриття: жодної команди вводу-виводу', M.IoDone = 0);
  Check('відкриття: модель не бачить порушень', M.Violations = 0);
  Check('відкриття: бар''єри ставилися', M.Fences >= 5);
  Ok := WsmNvmeReadSector(D, 0, Buf, Er);
  Check('читання: сектор 0', Ok and SameBytes(M.Disk, Buf));
  Ok := WsmNvmeReadSector(D, 63, Buf, Er);
  Check('читання: останній сектор', Ok and SameBytes(M.Disk + 63 * 512, Buf));
  Ok := WsmNvmeReadSector(D, 17, Buf, Er);
  Check('читання: довільний сектор', Ok and SameBytes(M.Disk + 17 * 512, Buf));
  Check('читання: три команди Read', M.IoSeen[2] = 3);
  Ok := WsmNvmeReadSector(D, 64, Buf, Er);
  Check('читання: LBA за межею відхилено без команди', (not Ok) and (Er = neOutOfRange) and
    (M.IoSeen[2] = 3) and (not D.Failed));
  Ok := WsmNvmeReadSector(D, QWord($FFFFFFFFFFFF), Buf, Er);
  Check('читання: величезний LBA відхилено', (not Ok) and (Er = neOutOfRange));
  AllSame := True;
  for I := 0 to 40 do
  begin
    Lba := (I * 5) mod 64;
    if not (WsmNvmeReadSector(D, Lba, Buf, Er) and SameBytes(M.Disk + Lba * 512, Buf)) then
      AllSame := False;
  end;
  Check('читання: 41 читання поспіль (черга й фаза обходять коло багато разів)', AllSame);
  Check('читання: після обходів порушень немає', M.Violations = 0);
  WsmNvmeAsBlockDevice(D, Dev);
  Check('блок: розмір і кількість', (Dev.BlockSize = 512) and (Dev.BlockCount = 64));
  Check('блок: запису й flush немає', (not Assigned(Dev.WriteBlock)) and (not Assigned(Dev.Flush)));
  Check('блок: читання через адаптер', Dev.ReadBlock(Dev.Context, 5, Buf) and SameBytes(M.Disk + 5 * 512, Buf));
  Check('диск побайтово той самий', DiskSum(M) = Sum0);
  WsmNvmeClose(D);
  Check('закриття: I/O-черги видалено в порядку SQ, потім CQ', (M.AdminSeen[$00] = 1) and
    (M.AdminSeen[$04] = 1) and (not M.IoSqOn) and (not M.IoCqOn));
  Check('закриття: контролер вимкнено', ((M.Cc and 1) = 0) and ((M.Csts and 1) = 0));
  Check('закриття: порушень немає', M.Violations = 0);
  Ok := WsmNvmeReadSector(D, 0, Buf, Er);
  Check('читання після закриття: neNotOpen', (not Ok) and (Er = neNotOpen));
  WsmNvmeClose(D);
  Check('закриття вдруге безпечне й нічого не шле', (M.AdminSeen[$00] = 1) and (M.Violations = 0));
  Acc;

  { Repeat six full open/read/close cycles on the same controller. }
  NewModel($200000, 64);
  AllSame := True;
  for I := 0 to 5 do
  begin
    if not TryOpen($200000, 1000) then
      AllSame := False
    else
    begin
      if not WsmNvmeReadSector(D, QWord(I), Buf, Er) then
        AllSame := False
      else if not SameBytes(M.Disk + I * 512, Buf) then
        AllSame := False;
      WsmNvmeClose(D);
    end;
  end;
  Check('K6 NVMe reopen after six close cycles: correct data and controller disabled',
    AllSame and ((M.Cc and 1) = 0) and ((M.Csts and 1) = 0) and (M.Violations = 0));
  Acc;

  { Межа сесії: у черзі завершень уже лежить запис попередньої сесії (або
    попереднього власника контролера). Черга наша, команди в ній ще немає, тож
    драйвер мусить почати з чистого аркуша — інакше чужий запис убиває сесію
    neBadCompletion (err=14), як у QEMU 8.2. Перевірка CID/SQID при цьому не
    послаблюється: чуже завершення під час опитування далі валить пробу. }
  NewModel($200000, 64);
  M.PlantStale := True;
  Ok := TryOpen($200000, 1000);
  Check('запізніле завершення попередньої сесії: відкриття проходить', Ok and (Er = neNone));
  Check('запізніле завершення: прибрано обидві черги', Ok and (D.StaleCq = 2));
  Check('запізніле завершення: DW3 прибраного запису названо', Ok and (D.StaleDw3 <> 0));
  Ok := WsmNvmeReadSector(D, 0, Buf, Er);
  Check('запізніле завершення: читання після нього проходить',
    Ok and SameBytes(M.Disk, Buf) and (M.Violations = 0));
  WsmNvmeClose(D);
  Acc;

  { Чиста арена: прибирати нічого, лічильник мусить лишитися нулем. }
  NewModel($200000, 64);
  Ok := TryOpen($200000, 1000);
  Check('чиста арена: жодного прибраного запису', Ok and (D.StaleCq = 0));
  WsmNvmeClose(D);
  Acc;

  { The DMA queue arena must remain intact until the controller is disabled. }
  NewModel($200000, 64);
  FillChar(Arena^, ArenaBytes, $A5);
  M.Cc := 1; M.Csts := 1;
  M.CheckArenaBeforeDisable := True;
  Ok := TryOpen($200000, 1000);
  Check('NVMe DMA arena is preserved until controller disable',
    Ok and (not M.ArenaClearedEarly) and ((M.Cc and 1) = 1) and (M.Violations = 0));
  WsmNvmeClose(D);
  Acc;

  { кадр WSMB, прочитаний через блоковий шар }
  NewModel($200000, 64);
  FillChar(Payload, SizeOf(Payload), 0);
  Move('WSM-K6 SCRATCH INITIAL'[1], Payload[0], 22);
  FillChar(Dev, SizeOf(Dev), 0);
  Dev.BlockCount := 64; Dev.BlockSize := 512; Dev.Context := M.Disk;
  Dev.WriteBlock := @RamWrite;
  Dev.Flush := @RamFlush;
  Check('кадр: записано у файл моделі через блоковий шар', WsmBlockWrite(Dev, 0, Payload, 22, BErr));
  Sum0 := DiskSum(M);
  Ok := TryOpen($200000, 1000);
  WsmNvmeAsBlockDevice(D, Dev);
  FillChar(Payload, SizeOf(Payload), 0);
  Check('кадр: прочитано через NVMe і блоковий шар', Ok and WsmBlockRead(Dev, 0, Payload, PLen, BErr) and
    (PLen = 22) and (CompareByte(Payload[0], 'WSM-K6 SCRATCH INITIAL'[1], 22) = 0));
  Check('кадр: сектор без кадру дає помилку блокового шару, а не сміття',
    (not WsmBlockRead(Dev, 3, Payload, PLen, BErr)));
  Check('кадр: диск не змінився після читання', DiskSum(M) = Sum0);
  Acc;

  { ================= великі й нестандартні параметри ================= }
  NewModel($200000, 64); M.Dstrd := 3;
  Ok := TryOpen($200000, 1000);
  Check('DSTRD 3: відкриття й читання проходять на правильних дзвінках', Ok and
    WsmNvmeReadSector(D, 9, Buf, Er) and SameBytes(M.Disk + 9 * 512, Buf) and (M.Violations = 0));
  Acc;

  NewModel($100000000000, 64);
  Ok := TryOpen($100000000000, 1000);
  Check('64 біти: арена вище 4 ГіБ працює', Ok and WsmNvmeReadSector(D, 1, Buf, Er) and
    (M.Asq = $100000000000) and (M.Violations = 0));
  Acc;

  NewModel($200000, 64); M.Vs := $00010000; M.NsId := 1;
  Ok := TryOpen($200000, 1000);
  Check('NVMe 1.0: простір імен 1 без CNS 2', Ok and (M.Cns2Seen = 0) and (D.NsId = 1));
  Acc;

  NewModel($200000, 64); M.NsId := 7; M.ListFirst := 7;
  Ok := TryOpen($200000, 1000);
  Check('перший активний простір імен із CNS 2 (NSID 7)', Ok and (D.NsId = 7) and
    WsmNvmeReadSector(D, 3, Buf, Er) and SameBytes(M.Disk + 3 * 512, Buf) and (M.Violations = 0));
  Acc;

  NewModel($200000, 64); M.ListFirst := 0;
  Check('порожній список просторів імен: neNoNamespace і контролер вимкнено',
    (not TryOpen($200000, 1000)) and (Er = neNoNamespace) and ((M.Cc and 1) = 0) and D.Failed);
  Acc;

  { прошивка залишила контролер працюючим }
  NewModel($200000, 64); M.Cc := 1; M.Csts := 1;
  Ok := TryOpen($200000, 1000);
  Check('контролер уже працював: вимкнено, потім налаштовано й увімкнено', Ok and (M.EnableCount = 1) and
    (M.Violations = 0));
  Acc;
  NewModel($200000, 64); M.Cc := 1; M.Csts := 1; M.DisableStuck := True;
  Ok := TryOpen($200000, 200);
  Check('RDY не зникає: neDisableTimeout, адмін-регістри не чіпались', (not Ok) and (Er = neDisableTimeout) and
    (M.Aqa = 0) and (M.Asq = 0) and (M.Acq = 0) and (M.Intms = 0) and (M.EnableCount = 0) and
    (M.Violations = 0));
  Acc;
  NewModel($200000, 64); M.EnableStuck := True;
  Ok := TryOpen($200000, 200);
  Check('RDY не з''являється: neEnableTimeout, контролер вимкнено', (not Ok) and (Er = neEnableTimeout) and
    ((M.Cc and 1) = 0) and D.Failed and (not D.Opened));
  Acc;
  NewModel($200000, 64); M.FatalOnEnable := True;
  Ok := TryOpen($200000, 1000);
  Check('CFS при вмиканні: neFatal, контролер вимкнено', (not Ok) and (Er = neFatal) and ((M.Cc and 1) = 0));
  Acc;

  { ================= негативні відкриття ================= }
  NewModel($200000, 64);
  FillChar(C, SizeOf(C), 0);
  Check('без огляду: neBadArgument', (not WsmNvmeOpen(C, Arena, $200000, 100, D, Er)) and (Er = neBadArgument));
  WsmNvmeInventory(C, Env, Base, Er);
  EnvNoWrite := Env; EnvNoWrite.MmioWrite := nil;
  C.Env := EnvNoWrite;
  Check('порожній MmioWrite: neBadArgument', (not WsmNvmeOpen(C, Arena, $200000, 100, D, Er)) and
    (Er = neBadArgument));
  C.Env := Env;
  Check('бюджет 0: neBadArgument', (not WsmNvmeOpen(C, Arena, $200000, 0, D, Er)) and (Er = neBadArgument));
  Check('арена nil: neBadArena', (not WsmNvmeOpen(C, nil, $200000, 100, D, Er)) and (Er = neBadArena));
  Check('арена невирівняна (віртуальна): neBadArena', (not WsmNvmeOpen(C, Arena + 8, $200000, 100, D, Er)) and
    (Er = neBadArena));
  Check('арена невирівняна (фізична): neBadArena', (not WsmNvmeOpen(C, Arena, $200800, 100, D, Er)) and
    (Er = neBadArena));
  Check('арена за адресою 0: neBadArena', (not WsmNvmeOpen(C, Arena, 0, 100, D, Er)) and (Er = neBadArena));
  Check('арена переповнює адресний простір: neBadArena',
    (not WsmNvmeOpen(C, Arena, QWord($FFFFFFFFFFFFF000), 100, D, Er)) and (Er = neBadArena));
  Check('відмови до дії не торкаються регістрів', (M.Writes = 0) and (M.Violations = 0));
  Acc;

  NewModel($200000, 64); M.Cap := M.Cap and not (QWord(1) shl 37);
  Check('CAP.CSS без NVM: neNoNvmCommandSet', (not TryOpen($200000, 100)) and (Er = neNoNvmCommandSet) and
    (M.Writes = 0));
  Acc;
  NewModel($200000, 64); M.Cap := M.Cap or (QWord(1) shl 48);
  Check('CAP.MPSMIN=1: nePageSize', (not TryOpen($200000, 100)) and (Er = nePageSize) and (M.Writes = 0));
  Acc;
  NewModel($200000, 64); M.Cap := (M.Cap and not QWord($FFFF)) or 2;
  Check('MQES=2 мало для глибини 4: neQueueTooSmall', (not TryOpen($200000, 100)) and (Er = neQueueTooSmall) and
    (M.Writes = 0));
  Acc;

  { ---- Identify, що не пройшов перевірку ---- }
  NewModel($200000, 64); FillChar(M.CtrlData, SizeOf(M.CtrlData), 0);
  Ok := TryOpen($200000, 1000);
  Check('Identify Controller з нулів: neIdentifyBad, вимкнено', (not Ok) and (Er = neIdentifyBad) and
    ((M.Cc and 1) = 0) and D.Failed);
  Acc;
  NewModel($200000, 64); FillChar(M.CtrlData, SizeOf(M.CtrlData), $FF);
  Check('Identify Controller з одиниць: neIdentifyBad', (not TryOpen($200000, 1000)) and (Er = neIdentifyBad));
  Acc;
  NewModel($200000, 64); M.CtrlData[512] := $56;
  Check('SQES: найбільший розмір 5 < 6: neIdentifyBad', (not TryOpen($200000, 1000)) and (Er = neIdentifyBad));
  Acc;
  NewModel($200000, 64); M.CtrlData[512] := $67;
  Check('SQES обов''язковий 7 > 6: neIdentifyBad', (not TryOpen($200000, 1000)) and (Er = neIdentifyBad));
  Acc;
  NewModel($200000, 64); M.CtrlData[513] := $34;
  Check('CQES: найбільший розмір 3 < 4: neIdentifyBad', (not TryOpen($200000, 1000)) and (Er = neIdentifyBad));
  Acc;
  NewModel($200000, 64); M.CtrlData[513] := $45;
  Check('CQES: обов''язковий розмір 5 > 4: neIdentifyBad', (not TryOpen($200000, 1000)) and (Er = neIdentifyBad));
  Acc;
  NewModel($200000, 64); M.CtrlData[512] := $86;
  Check('SQES 6..8 допустимо', TryOpen($200000, 1000));
  Acc;
  NewModel($200000, 64); Wr32(@M.CtrlData[516], 0);
  Check('NN=0: neNoNamespace', (not TryOpen($200000, 1000)) and (Er = neNoNamespace));
  Acc;
  NewModel($200000, 64);
  M.CtrlData[24] := 1; M.CtrlData[25] := 200; M.CtrlData[26] := Ord('A'); M.CtrlData[27] := Ord(' ');
  M.CtrlData[28] := Ord(' ');
  FillChar(M.CtrlData[29], 35, 32);
  Ok := TryOpen($200000, 1000);
  Check('модель: недруковані байти замінено на ?', Ok and (D.Model = '??A'));
  Acc;

  NewModel($200000, 64); FillChar(M.NsData, SizeOf(M.NsData), 0);
  Check('Identify NS з нулів: neNoNamespace', (not TryOpen($200000, 1000)) and (Er = neNoNamespace));
  Acc;
  NewModel($200000, 64); FillChar(M.NsData[0], 16, 0);
  Check('NSZE=0: neEmptyDevice', (not TryOpen($200000, 1000)) and (Er = neEmptyDevice));
  Acc;
  NewModel($200000, 64); Wr32(@M.NsData[4], $10000);
  Check('NSZE>=2^48: neIdentifyBad', (not TryOpen($200000, 1000)) and (Er = neIdentifyBad));
  Acc;
  NewModel($200000, 64); M.NsData[26] := 1;
  Check('формат 4096 (4Kn): neSectorSize', (not TryOpen($200000, 1000)) and (Er = neSectorSize) and
    ((M.Cc and 1) = 0));
  Acc;
  NewModel($200000, 64); Wr32(@M.NsData[128], (9 shl 16) or 8);
  Check('метадані 8 байтів: neSectorSize', (not TryOpen($200000, 1000)) and (Er = neSectorSize));
  Acc;
  NewModel($200000, 64); M.NsData[26] := 5;
  Check('FLBAS поза NLBAF: neIdentifyBad', (not TryOpen($200000, 1000)) and (Er = neIdentifyBad));
  Acc;
  NewModel($200000, 64); M.NsData[26] := $10;
  Check('FLBAS біт 4 (метадані у кінці) ігнорується, індекс 0', TryOpen($200000, 1000));
  Acc;

  { ---- збої контролера під час команд ---- }
  for K := 0 to 5 do
  begin
    NewModel($200000, 64);
    case K of
      0: M.FailOp := $06;
      1: M.FailOp := $05;
      2: M.FailOp := $01;
    end;
    if K = 3 then M.NoComplete := True;
    if K = 4 then M.WrongCid := True;
    if K = 5 then M.WrongSqid := True;
    Ok := TryOpen($200000, 300);
    case K of
      0: Check('Identify відхилено контролером: neCommandStatus', (not Ok) and (Er = neCommandStatus));
      1: Check('Create CQ відхилено: neCommandStatus', (not Ok) and (Er = neCommandStatus));
      2: Check('Create SQ відхилено: neCommandStatus', (not Ok) and (Er = neCommandStatus));
      3: Check('завершення не приходить: neCommandTimeout', (not Ok) and (Er = neCommandTimeout));
      4: Check('чужий CID у завершенні: neBadCompletion', (not Ok) and (Er = neBadCompletion));
      5: Check('чужий SQID у завершенні: neBadCompletion', (not Ok) and (Er = neBadCompletion));
    end;
    { Діагностика чужого запису: поля мусять називати те, що надіслала модель,
      інакше черговий червоний прогін у QEMU знову дасть лише err=14 status=0. }
    if K in [4, 5] then
    begin
      Check('діагностика: чужий CID записано',
        (K <> 4) or (D.BadCid <> D.BadWantedCid));
      Check('діагностика: чужий SQID записано',
        (K <> 5) or (D.BadSqid <> D.BadWantedSqid));
      Check('діагностика: чеканий CID записано', D.BadWantedCid <> 0);
      Check('діагностика: сирі DW2/DW3 записано',
        (D.BadDw2 <> 0) or (D.BadDw3 <> 0));
    end;
    Check('після збою контролер вимкнено, стан збою', ((M.Cc and 1) = 0) and D.Failed and (not D.Opened));
    Check('після збою читання відмовляє neNotOpen', (not WsmNvmeReadSector(D, 0, Buf, Er)) and (Er = neNotOpen));
    Check('після збою порушень моделі немає', M.Violations = 0);
    Acc;
  end;
  NewModel($200000, 64);
  Ok := TryOpen($200000, 1000);
  M.FailIo := True;
  Ok := WsmNvmeReadSector(D, 0, Buf, Er);
  Check('Read відхилено контролером: neCommandStatus, стан збою, контролер вимкнено',
    (not Ok) and (Er = neCommandStatus) and D.Failed and ((M.Cc and 1) = 0) and (D.LastStatus = $81));
  Check('після збою Read далі neNotOpen', (not WsmNvmeReadSector(D, 1, Buf, Er)) and (Er = neNotOpen));
  Acc;
  NewModel($200000, 64);
  TryOpen($200000, 1000);
  M.NoComplete := True;
  Ok := WsmNvmeReadSector(D, 0, Buf, Er);
  Check('Read без завершення: neCommandTimeout', (not Ok) and (Er = neCommandTimeout) and D.Failed);
  Acc;
  NewModel($200000, 64);
  TryOpen($200000, 1000);
  M.Csts := M.Csts or 2; M.NoComplete := True; D.Budget := 20000;
  Ok := WsmNvmeReadSector(D, 0, Buf, Er);
  Check('CFS під час очікування: neFatal', (not Ok) and (Er = neFatal));
  Acc;

  { ================= збій MMIO на кожному доступі відкриття й читання ================= }
  NewModel($200000, 64);
  WsmNvmeInventory(C, Env, Base, Er);
  InvAccesses := M.Accesses;
  Ok := WsmNvmeOpen(C, Arena, $200000, 1000, D, Er);
  Ok := Ok and WsmNvmeReadSector(D, 1, Buf, Er);
  TotalAccesses := M.Accesses - InvAccesses;
  Acc;
  Check('MMIO: щасливий шлях робить багато доступів (' + IntToStr(TotalAccesses) + ')', Ok and (TotalAccesses > 20));
  Swallowed := 0; Running := 0; NoCode := 0;
  for K := 0 to TotalAccesses - 1 do
  begin
    NewModel($200000, 64);
    WsmNvmeInventory(C, Env, Base, Er);
    M.FailAt := M.Accesses + K;
    Ok := WsmNvmeOpen(C, Arena, $200000, 1000, D, Er);
    if Ok then
      Ok := WsmNvmeReadSector(D, 1, Buf, Er);
    if Ok then Inc(Swallowed);
    if (not Ok) and ((M.Cc and 1) <> 0) then Inc(Running);
    if (not Ok) and (Er = neNone) then Inc(NoCode);
    Acc;
  end;
  Check('MMIO: збій на жодному з ' + IntToStr(TotalAccesses) + ' доступів не пройшов непомічено', Swallowed = 0);
  Check('MMIO: після жодного збою контролер не лишився ввімкненим', Running = 0);
  Check('MMIO: кожен збій дав код помилки', NoCode = 0);

  { ================= читання не змінює диск, нічого зайвого ================= }
  Check('жодна модель не бачила заборонених команд (адмін 0,1,4,5,6; I/O лише 2)', TotalForbidden = 0);
  Check('жодна модель не бачила порушень', TotalViolations = 0);

  FreeMem(ArenaRaw);
  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures = 0 then
    WriteLn('WSM_NVME_SELFTEST_OK')
  else
    Halt(1);
end.
