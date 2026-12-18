{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самотест NVMe (K6) на хост╕, з моделлю контролера.

  Модель в╕дтворю╓ правила NVMe, як╕ драйвер об╕ця╓ дотримуватись: порядок вимкнення й
  вмикання (CC.EN/CSTS.RDY), адм╕н-рег╕стри лише при вимкненому контролер╕, поля CC,
  формат 64-байтових запис╕в SQ, фаза запис╕в CQ, дверн╕ дзв╕нки з кроком CAP.DSTRD,
  створення черг у правильному порядку, лише PRP1 у межах арени. Вона запису╓ порушення,
  а не лише в╕дпов╕да╓: тест червон╕╓, якщо драйвер зм╕нив адм╕н-рег╕стр при працюючому
  контролер╕, в╕дправив команду поза дозволеним перел╕ком (Write у черз╕ вводу-виводу
  тощо), вийшов за арену чи запросив б╕льше одного сектора.

  Це доводить лог╕ку драйвера й чесн╕сть модел╕ за специф╕кац╕╓ю, а не повед╕нку
  справжнього Kingston чи будь-якого ╕ншого контролера.
}
program wsm_nvme_selftest;

{$mode objfpc}{$H+}{$Q-}{$R-}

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
    NsId: LongWord;              { активний прост╕р ╕мен модел╕ }
    ListFirst: LongWord;         { що в╕дда╓ Identify CNS 2 }
    CtrlData, NsData: array[0..4095] of Byte;
    { стан черг пристрою }
    AHead, ACqTail, ACqPhase, ACqHeadSeen: LongWord;
    IoSq, IoCq: QWord;
    IoSqOn, IoCqOn: Boolean;
    IHead, ICqTail, ICqPhase, ICqHeadSeen: LongWord;
    { повед╕нка пристрою }
    EnableStuck, DisableStuck, FatalOnEnable, NoComplete, WrongCid, WrongSqid: Boolean;
    FailOp: LongInt;             { код адм╕н-команди, що поверне помилку; -1 жодна }
    FailIo: Boolean;
    Dstrd: LongWord;
    FailAt: LongInt;             { номер доступу, що в╕дмовить; -1 н╕коли }
    { обл╕к }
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
  Result := LongWord(P[0]) or (LongWord(P[1]) shl 8) or (LongWord(P[2]) shl 16) or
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
  Result := (Phys >= Mo.MemPhys) and (Phys + Len <= Mo.MemPhys + ArenaBytes);
end;

function PtrOf(const Mo: TModel; Phys: QWord): PByte;
begin
  Result := Mo.Mem + (Phys - Mo.MemPhys);
end;

{ Стор╕нка арени для запису DMA: вир╕вняна, у межах, не зб╕га╓ться з жодною чергою. }
function DmaPageOk(var Mo: TModel; Phys: QWord; const What: string): Boolean;
begin
  Result := False;
  if (Phys and 4095) <> 0 then
  begin
    Violate(Mo, What + ': PRP1 '#$CE#$C5' '#$D7#$C9#$D2#$A6#$D7#$CE#$D1#$CE#$CF'');
    Exit;
  end;
  if not InArena(Mo, Phys, 4096) then
  begin
    Violate(Mo, What + ': PRP1 '#$D0#$CF#$DA#$C1' '#$C1#$D2#$C5#$CE#$CF#$C0'');
    Exit;
  end;
  Result := True;
end;

function IsQueuePage(const Mo: TModel; Phys: QWord): Boolean;
begin
  Result := (Phys = Mo.Asq) or (Phys = Mo.Acq) or (Mo.IoSqOn and (Phys = Mo.IoSq)) or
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
    Violate(Mo, #$DE#$C5#$D2#$C7#$C1' '#$DA#$C1#$D7#$C5#$D2#$DB#$C5#$CE#$D8' '#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$C1': '#$C4#$D2#$C1#$CA#$D7#$C5#$D2' '#$CE#$C5' '#$D7#$A6#$C4#$D3#$D5#$CE#$D5#$D7' head');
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
    Violate(Mo, 'FUSE '#$DE#$C9' '#$D2#$C5#$DA#$C5#$D2#$D7' '#$D5' DW0');
  Nsid := Rd32(E + 4);
  Prp1 := QWord(Rd32(E + 24)) or (QWord(Rd32(E + 28)) shl 32);
  Prp2 := QWord(Rd32(E + 32)) or (QWord(Rd32(E + 36)) shl 32);
  D10 := Rd32(E + 40);
  D11 := Rd32(E + 44);
  if Prp2 <> 0 then
    Violate(Mo, 'PRP2 '#$CE#$C5' '#$CE#$D5#$CC#$D8'');
  if (Rd32(E + 48) <> 0) or (Rd32(E + 52) <> 0) or (Rd32(E + 56) <> 0) or (Rd32(E + 60) <> 0) or
    (Rd32(E + 8) <> 0) or (Rd32(E + 12) <> 0) or (Rd32(E + 16) <> 0) or (Rd32(E + 20) <> 0) then
    Violate(Mo, #$CE#$C5#$CE#$D5#$CC#$D8#$CF#$D7#$A6' '#$DA#$C1#$D2#$C5#$DA#$C5#$D2#$D7#$CF#$D7#$C1#$CE#$A6' '#$D3#$CC#$CF#$D7#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C9'');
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
            Violate(Mo, 'Identify: CNTID/CNS-'#$D0#$CF#$CC#$C5' '#$CE#$C5' '#$CE#$D5#$CC#$D8'');
          if not DmaPageOk(Mo, Prp1, 'Identify') then
            Status := $02
          else
          begin
            if IsQueuePage(Mo, Prp1) then
              Violate(Mo, 'Identify '#$D0#$C9#$DB#$C5' '#$D7' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$D5' '#$DE#$C5#$D2#$C7#$C9'');
            case Cns of
              1:
                begin
                  if Nsid <> 0 then Violate(Mo, 'Identify Controller '#$DA' NSID');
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
              Violate(Mo, 'Identify '#$DA' '#$CE#$C5#$D3#$D0#$CF#$C4#$A6#$D7#$C1#$CE#$C9#$CD' CNS');
              Status := $02;
            end;
          end;
        end;
      $05:
        begin
          if ((D10 and $FFFF) <> 1) or ((D10 shr 16) <> QD - 1) then
            Violate(Mo, 'Create CQ: QID/QSIZE');
          if (D11 and 1) = 0 then
            Violate(Mo, 'Create CQ: '#$CE#$C5' '#$D3#$D5#$C3#$A6#$CC#$D8#$CE#$C1'');
          if (D11 and 2) <> 0 then
            Violate(Mo, 'Create CQ: '#$D0#$C5#$D2#$C5#$D2#$C9#$D7#$C1#$CE#$CE#$D1' '#$D7#$D7#$A6#$CD#$CB#$CE#$C5#$CE#$CF'');
          if (D11 shr 16) <> 0 then
            Violate(Mo, 'Create CQ: '#$D7#$C5#$CB#$D4#$CF#$D2' '#$D0#$C5#$D2#$C5#$D2#$C9#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$CE#$D5#$CC#$D8'');
          if not DmaPageOk(Mo, Prp1, 'Create CQ') then
            Status := $02
          else if IsQueuePage(Mo, Prp1) or Mo.IoCqOn then
          begin
            Violate(Mo, 'Create CQ: '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' '#$DA#$C1#$CA#$CE#$D1#$D4#$C1' '#$DE#$C9' '#$DE#$C5#$D2#$C7#$C1' '#$D7#$D6#$C5' '#$A4'');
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
            Violate(Mo, 'Create SQ: '#$CE#$C5' '#$D3#$D5#$C3#$A6#$CC#$D8#$CE#$C1'');
          if ((D11 shr 1) and 3) <> 0 then
            Violate(Mo, 'Create SQ: '#$D0#$D2#$A6#$CF#$D2#$C9#$D4#$C5#$D4' '#$CE#$C5' '#$CE#$D5#$CC#$D8'');
          if not Mo.IoCqOn then
          begin
            Violate(Mo, 'Create SQ '#$D2#$C1#$CE#$A6#$DB#$C5' '#$DA#$C1' Create CQ');
            Status := $02;
          end
          else if (D11 shr 16) <> 1 then
          begin
            Violate(Mo, 'Create SQ: CQID '#$CE#$C5' 1');
            Status := $02;
          end
          else if not DmaPageOk(Mo, Prp1, 'Create SQ') then
            Status := $02
          else if IsQueuePage(Mo, Prp1) or Mo.IoSqOn then
          begin
            Violate(Mo, 'Create SQ: '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' '#$DA#$C1#$CA#$CE#$D1#$D4#$C1' '#$DE#$C9' '#$DE#$C5#$D2#$C7#$C1' '#$D7#$D6#$C5' '#$A4'');
            Status := $02;
          end
          else
          begin
            Mo.IoSq := Prp1; Mo.IoSqOn := True; Mo.IHead := 0;
          end;
        end;
      $00:
        begin
          if (D10 and $FFFF) <> 1 then Violate(Mo, 'Delete SQ: '#$CE#$C5' '#$DE#$C5#$D2#$C7#$C1' 1');
          if not Mo.IoSqOn then Status := $02 else Mo.IoSqOn := False;
        end;
      $04:
        begin
          if (D10 and $FFFF) <> 1 then Violate(Mo, 'Delete CQ: '#$CE#$C5' '#$DE#$C5#$D2#$C7#$C1' 1');
          if Mo.IoSqOn then
          begin
            Violate(Mo, 'Delete CQ '#$D2#$C1#$CE#$A6#$DB#$C5' '#$DA#$C1' Delete SQ');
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
    Violate(Mo, 'I/O: FUSE '#$DE#$C9' '#$D2#$C5#$DA#$C5#$D2#$D7' '#$D5' DW0');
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
    if Prp2 <> 0 then Violate(Mo, 'Read: PRP2 '#$CE#$C5' '#$CE#$D5#$CC#$D8'');
    if Rd32(E + 48) <> 0 then
      Violate(Mo, 'Read: NLB '#$CE#$C5' '#$CE#$D5#$CC#$D8' ('#$C2#$A6#$CC#$D8#$DB#$C5' '#$CF#$C4#$CE#$CF#$C7#$CF' '#$D3#$C5#$CB#$D4#$CF#$D2#$C1') '#$DE#$C9' '#$D0#$D2#$C1#$D0#$CF#$D2#$C9'');
    if Nsid <> Mo.NsId then
    begin
      Violate(Mo, 'Read: '#$CE#$C5' '#$D4#$CF#$CA' '#$D0#$D2#$CF#$D3#$D4#$A6#$D2' '#$A6#$CD#$C5#$CE'');
      Status := $0B;
    end
    else if not DmaPageOk(Mo, Prp1, 'Read') then
      Status := $02
    else if IsQueuePage(Mo, Prp1) then
    begin
      Violate(Mo, 'Read '#$D0#$C9#$DB#$C5' '#$D7' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$D5' '#$DE#$C5#$D2#$C7#$C9'');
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
    Violate(Mo, #$C8#$D7#$A6#$D3#$D4' SQ '#$D0#$CF#$DA#$C1' '#$C7#$CC#$C9#$C2#$C9#$CE#$CF#$C0'');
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
      Violate(Mo, #$C4#$DA#$D7#$A6#$CE#$CF#$CB' '#$D5' '#$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$D5' I/O SQ');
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

function MRead(Context: Pointer; Physical: QWord; Width: Byte; out Value: LongWord): Boolean; cdecl;
var
  Mo: PModel;
  Off: QWord;
begin
  Mo := PModel(Context);
  Value := 0;
  Inc(Mo^.Accesses);
  if (Mo^.FailAt >= 0) and (Mo^.Accesses - 1 = Mo^.FailAt) then
    Exit(False);
  if Width <> 4 then
    Violate(Mo^, #$C4#$CF#$D3#$D4#$D5#$D0' '#$CE#$C5' 32-'#$C2#$A6#$D4#$CE#$C9#$CA'');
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
    Violate(Mo^, #$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$CE#$C5#$D3#$D0#$CF#$C4#$A6#$D7#$C1#$CE#$CF#$C7#$CF' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$C1'');
  end;
  Result := True;
end;

procedure HandleCc(var Mo: TModel; V: LongWord);
begin
  if ((Mo.Cc and 1) <> 0) and ((V and 1) <> 0) then
    Violate(Mo, 'CC '#$DA#$CD#$A6#$CE#$C5#$CE#$CF' '#$D0#$D2#$C9' '#$D7#$D7#$A6#$CD#$CB#$CE#$C5#$CE#$CF#$CD#$D5' '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2#$A6'');
  if ((V and 1) <> 0) and ((Mo.Cc and 1) = 0) then
  begin
    Inc(Mo.EnableCount);
    if ((V shr 16) and $F) <> 6 then Violate(Mo, 'IOSQES '#$CE#$C5' 6');
    if ((V shr 20) and $F) <> 4 then Violate(Mo, 'IOCQES '#$CE#$C5' 4');
    if ((V shr 7) and $F) <> 0 then Violate(Mo, 'MPS '#$CE#$C5' 0');
    if ((V shr 4) and 7) <> 0 then Violate(Mo, 'CSS '#$CE#$C5' 0');
    if ((V shr 11) and 7) <> 0 then Violate(Mo, 'AMS '#$CE#$C5' 0');
    if ((V shr 14) and 3) <> 0 then Violate(Mo, 'SHN '#$CE#$C5' 0');
    if (Mo.Aqa and $FFF) <> QD - 1 then Violate(Mo, 'ASQS '#$CE#$C5' QDEPTH-1');
    if ((Mo.Aqa shr 16) and $FFF) <> QD - 1 then Violate(Mo, 'ACQS '#$CE#$C5' QDEPTH-1');
    if (Mo.Asq = 0) or (Mo.Acq = 0) or (Mo.Asq = Mo.Acq) or (not InArena(Mo, Mo.Asq, 4096)) or
      (not InArena(Mo, Mo.Acq, 4096)) or ((Mo.Asq and 4095) <> 0) or ((Mo.Acq and 4095) <> 0) then
      Violate(Mo, 'ASQ/ACQ '#$CE#$C5' '#$DA#$C1#$C4#$C1#$CE#$CF', '#$DA#$C2#$A6#$C7#$C1#$C0#$D4#$D8#$D3#$D1', '#$D0#$CF#$DA#$C1' '#$C1#$D2#$C5#$CE#$CF#$C0' '#$DE#$C9' '#$CE#$C5' '#$D7#$C9#$D2#$A6#$D7#$CE#$D1#$CE#$A6'');
    if Mo.Intms <> $FFFFFFFF then
      Violate(Mo, #$D0#$C5#$D2#$C5#$D2#$C9#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$C1#$CD#$C1#$D3#$CB#$CF#$D7#$C1#$CE#$CF'');
    ResetQueues(Mo);
    Mo.Cc := V;
    if Mo.FatalOnEnable then
      Mo.Csts := 2
    else if not Mo.EnableStuck then
      Mo.Csts := Mo.Csts or 1;
  end
  else if (V and 1) = 0 then
  begin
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
    Exit(False);
  Inc(Mo^.Writes);
  if Width <> 4 then
    Violate(Mo^, #$C4#$CF#$D3#$D4#$D5#$D0' '#$CE#$C5' 32-'#$C2#$A6#$D4#$CE#$C9#$CA'');
  Off := Physical - Base;
  if Off >= $1000 then
  begin
    Stride := LongWord(4) shl Mo^.Dstrd;
    Rel := Off - $1000;
    if (Rel mod Stride) <> 0 then
      Violate(Mo^, #$C4#$D7#$C5#$D2#$CE#$C9#$CA' '#$C4#$DA#$D7#$A6#$CE#$CF#$CB' '#$CE#$C5' '#$CE#$C1' '#$CB#$D2#$CF#$C3#$A6' DSTRD')
    else
      case Rel div Stride of
        0: RunQueue(Mo^, 0, Value);
        1:
          begin
            if Value >= QD then Violate(Mo^, 'head CQ0 '#$D0#$CF#$DA#$C1' '#$C7#$CC#$C9#$C2#$C9#$CE#$CF#$C0'');
            Mo^.ACqHeadSeen := Value;
          end;
        2: RunQueue(Mo^, 1, Value);
        3:
          begin
            if not Mo^.IoCqOn then Violate(Mo^, #$C4#$DA#$D7#$A6#$CE#$CF#$CB' '#$D5' '#$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$D5' I/O CQ');
            if Value >= QD then Violate(Mo^, 'head CQ1 '#$D0#$CF#$DA#$C1' '#$C7#$CC#$C9#$C2#$C9#$CE#$CF#$C0'');
            Mo^.ICqHeadSeen := Value;
          end;
      else
        Violate(Mo^, #$C4#$DA#$D7#$A6#$CE#$CF#$CB' '#$D5' '#$CE#$C5#$D3#$D0#$CF#$C4#$A6#$D7#$C1#$CE#$D5' '#$DE#$C5#$D2#$C7#$D5'');
      end;
    Exit(True);
  end;
  case Off of
    $0C: Mo^.Intms := Value;
    $14: HandleCc(Mo^, Value);
    $24, $28, $2C, $30, $34:
      begin
        if (Mo^.Cc and 1) <> 0 then
          Violate(Mo^, #$C1#$C4#$CD#$A6#$CE'-'#$D2#$C5#$C7#$A6#$D3#$D4#$D2' '#$DA#$CD#$A6#$CE#$C5#$CE#$CF' '#$D0#$D2#$C9' '#$D7#$D7#$A6#$CD#$CB#$CE#$C5#$CE#$CF#$CD#$D5' '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2#$A6'');
        case Off of
          $24: Mo^.Aqa := Value;
          $28: Mo^.Asq := (Mo^.Asq and QWord($FFFFFFFF00000000)) or Value;
          $2C: Mo^.Asq := (Mo^.Asq and $FFFFFFFF) or (QWord(Value) shl 32);
          $30: Mo^.Acq := (Mo^.Acq and QWord($FFFFFFFF00000000)) or Value;
          $34: Mo^.Acq := (Mo^.Acq and $FFFFFFFF) or (QWord(Value) shl 32);
        end;
      end;
  else
    Violate(Mo^, #$DA#$C1#$D0#$C9#$D3' '#$D5' '#$CE#$C5#$D3#$D0#$CF#$C4#$A6#$D7#$C1#$CE#$C9#$CA' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2'');
  end;
  Result := True;
end;

procedure MFence(Context: Pointer);
begin
  Inc(PModel(Context)^.Fences);
end;

procedure SetStr(P: PByte; const S: string; Len: Integer);
var
  I: Integer;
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
  Result.Context := @M;
  Result.MmioRead := @MRead;
  Result.MmioWrite := @MWrite;
  Result.Fence := @MFence;
end;

function DiskSum(const Mo: TModel): LongWord;
var
  I: QWord;
begin
  Result := 0;
  for I := 0 to Mo.Sectors * 512 - 1 do
    Result := Result * 31 + Mo.Disk[I];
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
  Result := True;
end;

function RamFlush(Context: Pointer): Boolean;
begin
  Result := True;
end;

function SameBytes(A: PByte; const B: TBlockBuffer): Boolean;
begin
  Result := CompareByte(A^, B[0], 512) = 0;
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
    WriteLn('  '#$D0#$CF#$D2#$D5#$DB#$C5#$CE#$CE#$D1' '#$CD#$CF#$C4#$C5#$CC#$A6': ', M.LastViolation);
  FreeModel(M);
end;

function TryOpen(Phys: QWord; Budget: LongWord): Boolean;
begin
  if not WsmNvmeInventory(C, Env, Base, Er) then
    Exit(False);
  Result := WsmNvmeOpen(C, Arena, Phys, Budget, D, Er);
end;

begin
  Checks := 0; Failures := 0;
  TotalForbidden := 0; TotalViolations := 0;
  GetMem(ArenaRaw, ArenaBytes + 4096);
  Arena := PByte((PtrUInt(ArenaRaw) + 4095) and not PtrUInt(4095));

  { ================= огляд ================= }
  NewModel($200000, 64);
  Ok := WsmNvmeInventory(C, Env, Base, Er);
  Check(#$CF#$C7#$CC#$D1#$C4': '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2' '#$D2#$CF#$DA#$D0#$A6#$DA#$CE#$C1#$CE#$CF'', Ok and (Er = neNone) and C.Inventoried);
  Check(#$CF#$C7#$CC#$D1#$C4': '#$CF#$C7#$CC#$D1#$C4' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D0#$C9#$DB#$C5' '#$D7' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$C9'', M.Writes = 0);
  Check(#$CF#$C7#$CC#$D1#$C4': '#$D7#$C5#$D2#$D3#$A6#$D1' 1.4', C.Vs = $00010400);
  Check(#$CF#$C7#$CC#$D1#$C4': CAP '#$D2#$CF#$DA#$A6#$C2#$D2#$C1#$CE#$CF' (MQES 255, TO 20, DSTRD 0)', (C.Mqes = 255) and (C.TimeoutUnits = 20) and
    (C.Dstrd = 0));
  Check(#$CF#$C7#$CC#$D1#$C4': '#$CE#$C1#$C2#$A6#$D2' '#$CB#$CF#$CD#$C1#$CE#$C4' NVM '#$A6' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' 4'#$EB' '#$D7#$C9#$C4#$CE#$CF'', C.NvmCss and C.Page4K);
  Check(#$CF#$C7#$CC#$D1#$C4': '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C9#$CA', '#$CE#$C5' '#$C7#$CF#$D4#$CF#$D7#$C9#$CA', '#$C2#$C5#$DA' '#$C1#$D7#$C1#$D2#$A6#$A7'', (not C.Enabled) and (not C.Ready) and (not C.Fatal));
  Check(#$CF#$C7#$CC#$D1#$C4': '#$C4#$D7#$C5#$D2#$CE#$A6' '#$C4#$DA#$D7#$A6#$CE#$CB#$C9' '#$D7#$CD#$A6#$DD#$C1#$C0#$D4#$D8#$D3#$D1' '#$D7' 2 '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C9'', WsmNvmeMapBytes(C) = $2000);
  Check(#$CF#$C7#$CC#$D1#$C4': '#$D6#$CF#$C4#$CE#$C9#$C8' '#$D0#$CF#$D2#$D5#$DB#$C5#$CE#$D8' '#$CD#$CF#$C4#$C5#$CC#$A6'', M.Violations = 0);
  Acc;

  NewModel($200000, 64); M.Dstrd := 4; M.Cc := 1; M.Csts := 1;
  WsmNvmeInventory(C, Env, Base, Er);
  Check(#$CF#$C7#$CC#$D1#$C4': DSTRD 4 '#$A6' '#$D0#$D2#$C1#$C3#$C0#$C0#$DE#$C9#$CA' '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2' '#$D7#$C9#$C4#$CE#$CF'', (C.Dstrd = 4) and C.Enabled and C.Ready);
  Check(#$CF#$C7#$CC#$D1#$C4': '#$CB#$C1#$D2#$D4#$C1' '#$C4#$DA#$D7#$A6#$CE#$CB#$A6#$D7' '#$D2#$CF#$D3#$D4#$C5' '#$DA' DSTRD', WsmNvmeMapBytes(C) = $2000);
  Acc;
  NewModel($200000, 64); M.Dstrd := 15;
  WsmNvmeInventory(C, Env, Base, Er);
  Check(#$CF#$C7#$CC#$D1#$C4': DSTRD 15 '#$C4#$C1#$A4' '#$D7#$C5#$CC#$C9#$CB#$C5' '#$D7#$A6#$C4#$CF#$C2#$D2#$C1#$D6#$C5#$CE#$CE#$D1'', WsmNvmeMapBytes(C) = $1000 + 4 * 131072);
  Acc;
  NewModel($200000, 64); M.Csts := 2;
  WsmNvmeInventory(C, Env, Base, Er);
  Check(#$CF#$C7#$CC#$D1#$C4': '#$C1#$D7#$C1#$D2#$A6#$C0' (CFS) '#$D7#$C9#$C4#$CE#$CF'', C.Fatal);
  Acc;

  NewModel($200000, 64);
  EnvNoRead := Env; EnvNoRead.MmioRead := nil;
  Check(#$CF#$C7#$CC#$D1#$C4': '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' MmioRead '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', (not WsmNvmeInventory(C, EnvNoRead, Base, Er)) and
    (Er = neBadArgument));
  Check(#$CF#$C7#$CC#$D1#$C4': '#$CE#$D5#$CC#$D8#$CF#$D7#$C1' '#$C2#$C1#$DA#$C1'', (not WsmNvmeInventory(C, Env, 0, Er)) and (Er = neBadArgument));
  Check(#$CF#$C7#$CC#$D1#$C4': '#$CE#$C5#$D7#$C9#$D2#$A6#$D7#$CE#$D1#$CE#$C1' '#$C2#$C1#$DA#$C1'', (not WsmNvmeInventory(C, Env, Base + 4, Er)) and (Er = neBadArgument));
  Check(#$CF#$C7#$CC#$D1#$C4': '#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1' '#$C2#$C1#$DA#$C9'', (not WsmNvmeInventory(C, Env, High(QWord) - 16, Er)) and
    (Er = neBadArgument));
  Acc;

  NewModel($200000, 64); M.Cap := 0;
  Check(#$CF#$C7#$CC#$D1#$C4': CAP=0 '#$C3#$C5' '#$CE#$C5' NVMe', (not WsmNvmeInventory(C, Env, Base, Er)) and (Er = neNotNvme) and
    (not C.Inventoried));
  Acc;
  NewModel($200000, 64); M.Cap := QWord($FFFFFFFFFFFFFFFF);
  Check(#$CF#$C7#$CC#$D1#$C4': CAP='#$D5#$D3#$A6' '#$CF#$C4#$C9#$CE#$C9#$C3#$A6' ('#$DA#$CE#$D1#$D4#$C9#$CA' '#$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA')', (not WsmNvmeInventory(C, Env, Base, Er)) and
    (Er = neNotNvme));
  Acc;
  NewModel($200000, 64); M.Vs := 0;
  Check(#$CF#$C7#$CC#$D1#$C4': VS=0', (not WsmNvmeInventory(C, Env, Base, Er)) and (Er = neNotNvme));
  Acc;
  NewModel($200000, 64); M.Vs := $0000FFFF;
  Check(#$CF#$C7#$CC#$D1#$C4': '#$CD#$C1#$D6#$CF#$D2' '#$D7#$C5#$D2#$D3#$A6#$A7' 0', (not WsmNvmeInventory(C, Env, Base, Er)) and (Er = neNotNvme));
  Acc;
  NewModel($200000, 64); M.Vs := $FFFFFFFF;
  Check(#$CF#$C7#$CC#$D1#$C4': VS='#$D5#$D3#$A6' '#$CF#$C4#$C9#$CE#$C9#$C3#$A6'', (not WsmNvmeInventory(C, Env, Base, Er)) and (Er = neNotNvme));
  Acc;
  NewModel($200000, 64); M.Csts := $FFFFFFFF;
  Check(#$CF#$C7#$CC#$D1#$C4': CSTS='#$D5#$D3#$A6' '#$CF#$C4#$C9#$CE#$C9#$C3#$A6'', (not WsmNvmeInventory(C, Env, Base, Er)) and (Er = neNotNvme));
  Acc;

  { в╕дмова MMIO на кожному читанн╕ огляду }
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
      Check(#$CF#$C7#$CC#$D1#$C4': '#$DA#$C2#$A6#$CA' MMIO '#$CE#$C1' '#$C4#$CF#$D3#$D4#$D5#$D0#$A6' ' + IntToStr(K) + ' '#$CE#$C5' '#$C4#$C1#$A4' '#$C7#$CF#$D4#$CF#$D7#$CF#$C7#$CF' '#$CF#$C7#$CC#$D1#$C4#$D5'', False);
    Acc;
  end;
  Check(#$CF#$C7#$CC#$D1#$C4': '#$DA#$C2#$A6#$CA' '#$CE#$C1' '#$CB#$CF#$D6#$CE#$CF#$CD#$D5' '#$DA' ' + IntToStr(TotalAccesses) + ' '#$C4#$CF#$D3#$D4#$D5#$D0#$A6#$D7' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', True);

  { ================= в╕дкриття, читання ================= }
  NewModel($200000, 64);
  Sum0 := DiskSum(M);
  Ok := TryOpen($200000, 1000);
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF'', Ok and (Er = neNone) and D.Opened and D.IoReady);
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': '#$A4#$CD#$CE#$A6#$D3#$D4#$D8' '#$A6' '#$D0#$D2#$CF#$D3#$D4#$A6#$D2' '#$A6#$CD#$C5#$CE' '#$DA' Identify', (D.Sectors = 64) and (D.NsId = 1));
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': '#$CD#$CF#$C4#$C5#$CC#$D8' '#$A6#$DA' Identify, '#$D0#$D2#$CF#$C2#$A6#$CC#$C9' '#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CF'', D.Model = 'WSM TEST NVME');
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2' '#$D7#$D7#$A6#$CD#$CB#$CE#$C5#$CE#$CF' '#$CF#$C4#$C9#$CE' '#$D2#$C1#$DA'', (M.EnableCount = 1) and ((M.Cc and 1) = 1));
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': '#$C1#$C4#$CD#$A6#$CE'-'#$DE#$C5#$D2#$C7#$C9' '#$DA#$C1#$C4#$C1#$CE#$CF'', (M.Asq = $200000) and (M.Acq = $201000));
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': I/O-'#$DE#$C5#$D2#$C7#$C9' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF' '#$CE#$C1' '#$D3#$D7#$CF#$A7#$C8' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1#$C8'', M.IoCqOn and M.IoSqOn and
    (M.IoSq = $202000) and (M.IoCq = $203000));
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': '#$C1#$C4#$CD#$A6#$CE'-'#$CB#$CF#$CD#$C1#$CE#$C4#$C9' '#$CC#$C9#$DB#$C5' Identify x3 (CNS 1, 2, 0), Create CQ, Create SQ',
    (M.AdminSeen[$06] = 3) and (M.AdminSeen[$05] = 1) and (M.AdminSeen[$01] = 1) and
    (M.AdminSeen[$00] = 0) and (M.AdminSeen[$04] = 0));
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': Identify CNS 2 '#$D7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CF'', M.Cns2Seen = 1);
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': '#$D3#$C5#$D2#$A6#$CA#$CE#$C9#$CA' '#$CE#$CF#$CD#$C5#$D2' '#$CE#$C5' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF' '#$D7' '#$CD#$CF#$C4#$C5#$CC#$A6' '#$C4#$C9#$D3#$CB#$C1'', Pos('SERIAL', D.Model) = 0);
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': '#$D6#$CF#$C4#$CE#$CF#$A7' '#$CB#$CF#$CD#$C1#$CE#$C4#$C9' '#$D7#$D7#$CF#$C4#$D5'-'#$D7#$C9#$D7#$CF#$C4#$D5'', M.IoDone = 0);
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': '#$CD#$CF#$C4#$C5#$CC#$D8' '#$CE#$C5' '#$C2#$C1#$DE#$C9#$D4#$D8' '#$D0#$CF#$D2#$D5#$DB#$C5#$CE#$D8'', M.Violations = 0);
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1': '#$C2#$C1#$D2''''#$A4#$D2#$C9' '#$D3#$D4#$C1#$D7#$C9#$CC#$C9#$D3#$D1'', M.Fences >= 5);
  Ok := WsmNvmeReadSector(D, 0, Buf, Er);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': '#$D3#$C5#$CB#$D4#$CF#$D2' 0', Ok and SameBytes(M.Disk, Buf));
  Ok := WsmNvmeReadSector(D, 63, Buf, Er);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': '#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2'', Ok and SameBytes(M.Disk + 63 * 512, Buf));
  Ok := WsmNvmeReadSector(D, 17, Buf, Er);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': '#$C4#$CF#$D7#$A6#$CC#$D8#$CE#$C9#$CA' '#$D3#$C5#$CB#$D4#$CF#$D2'', Ok and SameBytes(M.Disk + 17 * 512, Buf));
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': '#$D4#$D2#$C9' '#$CB#$CF#$CD#$C1#$CE#$C4#$C9' Read', M.IoSeen[2] = 3);
  Ok := WsmNvmeReadSector(D, 64, Buf, Er);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': LBA '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF' '#$C2#$C5#$DA' '#$CB#$CF#$CD#$C1#$CE#$C4#$C9'', (not Ok) and (Er = neOutOfRange) and
    (M.IoSeen[2] = 3) and (not D.Failed));
  Ok := WsmNvmeReadSector(D, QWord($FFFFFFFFFFFF), Buf, Er);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': '#$D7#$C5#$CC#$C9#$DE#$C5#$DA#$CE#$C9#$CA' LBA '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', (not Ok) and (Er = neOutOfRange));
  AllSame := True;
  for I := 0 to 40 do
  begin
    Lba := (I * 5) mod 64;
    if not (WsmNvmeReadSector(D, Lba, Buf, Er) and SameBytes(M.Disk + Lba * 512, Buf)) then
      AllSame := False;
  end;
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': 41 '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$D0#$CF#$D3#$D0#$A6#$CC#$D8' ('#$DE#$C5#$D2#$C7#$C1' '#$CA' '#$C6#$C1#$DA#$C1' '#$CF#$C2#$C8#$CF#$C4#$D1#$D4#$D8' '#$CB#$CF#$CC#$CF' '#$C2#$C1#$C7#$C1#$D4#$CF' '#$D2#$C1#$DA#$A6#$D7')', AllSame);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': '#$D0#$A6#$D3#$CC#$D1' '#$CF#$C2#$C8#$CF#$C4#$A6#$D7' '#$D0#$CF#$D2#$D5#$DB#$C5#$CE#$D8' '#$CE#$C5#$CD#$C1#$A4'', M.Violations = 0);
  WsmNvmeAsBlockDevice(D, Dev);
  Check(#$C2#$CC#$CF#$CB': '#$D2#$CF#$DA#$CD#$A6#$D2' '#$A6' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8'', (Dev.BlockSize = 512) and (Dev.BlockCount = 64));
  Check(#$C2#$CC#$CF#$CB': '#$DA#$C1#$D0#$C9#$D3#$D5' '#$CA' flush '#$CE#$C5#$CD#$C1#$A4'', (not Assigned(Dev.WriteBlock)) and (not Assigned(Dev.Flush)));
  Check(#$C2#$CC#$CF#$CB': '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$DE#$C5#$D2#$C5#$DA' '#$C1#$C4#$C1#$D0#$D4#$C5#$D2'', Dev.ReadBlock(Dev.Context, 5, Buf) and SameBytes(M.Disk + 5 * 512, Buf));
  Check(#$C4#$C9#$D3#$CB' '#$D0#$CF#$C2#$C1#$CA#$D4#$CF#$D7#$CF' '#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA'', DiskSum(M) = Sum0);
  WsmNvmeClose(D);
  Check(#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1': I/O-'#$DE#$C5#$D2#$C7#$C9' '#$D7#$C9#$C4#$C1#$CC#$C5#$CE#$CF' '#$D7' '#$D0#$CF#$D2#$D1#$C4#$CB#$D5' SQ, '#$D0#$CF#$D4#$A6#$CD' CQ', (M.AdminSeen[$00] = 1) and
    (M.AdminSeen[$04] = 1) and (not M.IoSqOn) and (not M.IoCqOn));
  Check(#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1': '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF'', ((M.Cc and 1) = 0) and ((M.Csts and 1) = 0));
  Check(#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1': '#$D0#$CF#$D2#$D5#$DB#$C5#$CE#$D8' '#$CE#$C5#$CD#$C1#$A4'', M.Violations = 0);
  Ok := WsmNvmeReadSector(D, 0, Buf, Er);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$D0#$A6#$D3#$CC#$D1' '#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1': neNotOpen', (not Ok) and (Er = neNotOpen));
  WsmNvmeClose(D);
  Check(#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1' '#$D7#$C4#$D2#$D5#$C7#$C5' '#$C2#$C5#$DA#$D0#$C5#$DE#$CE#$C5' '#$CA' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$DB#$CC#$C5'', (M.AdminSeen[$00] = 1) and (M.Violations = 0));
  Acc;

  { кадр WSMB, прочитаний через блоковий шар }
  NewModel($200000, 64);
  FillChar(Payload, SizeOf(Payload), 0);
  Move('WSM-K6 SCRATCH INITIAL'[1], Payload[0], 22);
  FillChar(Dev, SizeOf(Dev), 0);
  Dev.BlockCount := 64; Dev.BlockSize := 512; Dev.Context := M.Disk;
  Dev.WriteBlock := @RamWrite;
  Dev.Flush := @RamFlush;
  Check(#$CB#$C1#$C4#$D2': '#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$CF' '#$D5' '#$C6#$C1#$CA#$CC' '#$CD#$CF#$C4#$C5#$CC#$A6' '#$DE#$C5#$D2#$C5#$DA' '#$C2#$CC#$CF#$CB#$CF#$D7#$C9#$CA' '#$DB#$C1#$D2'', WsmBlockWrite(Dev, 0, Payload, 22, BErr));
  Sum0 := DiskSum(M);
  Ok := TryOpen($200000, 1000);
  WsmNvmeAsBlockDevice(D, Dev);
  FillChar(Payload, SizeOf(Payload), 0);
  Check(#$CB#$C1#$C4#$D2': '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$CF' '#$DE#$C5#$D2#$C5#$DA' NVMe '#$A6' '#$C2#$CC#$CF#$CB#$CF#$D7#$C9#$CA' '#$DB#$C1#$D2'', Ok and WsmBlockRead(Dev, 0, Payload, PLen, BErr) and
    (PLen = 22) and (CompareByte(Payload[0], 'WSM-K6 SCRATCH INITIAL'[1], 22) = 0));
  Check(#$CB#$C1#$C4#$D2': '#$D3#$C5#$CB#$D4#$CF#$D2' '#$C2#$C5#$DA' '#$CB#$C1#$C4#$D2#$D5' '#$C4#$C1#$A4' '#$D0#$CF#$CD#$C9#$CC#$CB#$D5' '#$C2#$CC#$CF#$CB#$CF#$D7#$CF#$C7#$CF' '#$DB#$C1#$D2#$D5', '#$C1' '#$CE#$C5' '#$D3#$CD#$A6#$D4#$D4#$D1'',
    (not WsmBlockRead(Dev, 3, Payload, PLen, BErr)));
  Check(#$CB#$C1#$C4#$D2': '#$C4#$C9#$D3#$CB' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$D7#$D3#$D1' '#$D0#$A6#$D3#$CC#$D1' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'', DiskSum(M) = Sum0);
  Acc;

  { ================= велик╕ й нестандартн╕ параметри ================= }
  NewModel($200000, 64); M.Dstrd := 3;
  Ok := TryOpen($200000, 1000);
  Check('DSTRD 3: '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1' '#$CA' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$D0#$D2#$CF#$C8#$CF#$C4#$D1#$D4#$D8' '#$CE#$C1' '#$D0#$D2#$C1#$D7#$C9#$CC#$D8#$CE#$C9#$C8' '#$C4#$DA#$D7#$A6#$CE#$CB#$C1#$C8'', Ok and
    WsmNvmeReadSector(D, 9, Buf, Er) and SameBytes(M.Disk + 9 * 512, Buf) and (M.Violations = 0));
  Acc;

  NewModel($100000000000, 64);
  Ok := TryOpen($100000000000, 1000);
  Check('64 '#$C2#$A6#$D4#$C9': '#$C1#$D2#$C5#$CE#$C1' '#$D7#$C9#$DD#$C5' 4 '#$E7#$A6#$E2' '#$D0#$D2#$C1#$C3#$C0#$A4'', Ok and WsmNvmeReadSector(D, 1, Buf, Er) and
    (M.Asq = $100000000000) and (M.Violations = 0));
  Acc;

  NewModel($200000, 64); M.Vs := $00010000; M.NsId := 1;
  Ok := TryOpen($200000, 1000);
  Check('NVMe 1.0: '#$D0#$D2#$CF#$D3#$D4#$A6#$D2' '#$A6#$CD#$C5#$CE' 1 '#$C2#$C5#$DA' CNS 2', Ok and (M.Cns2Seen = 0) and (D.NsId = 1));
  Acc;

  NewModel($200000, 64); M.NsId := 7; M.ListFirst := 7;
  Ok := TryOpen($200000, 1000);
  Check(#$D0#$C5#$D2#$DB#$C9#$CA' '#$C1#$CB#$D4#$C9#$D7#$CE#$C9#$CA' '#$D0#$D2#$CF#$D3#$D4#$A6#$D2' '#$A6#$CD#$C5#$CE' '#$A6#$DA' CNS 2 (NSID 7)', Ok and (D.NsId = 7) and
    WsmNvmeReadSector(D, 3, Buf, Er) and SameBytes(M.Disk + 3 * 512, Buf) and (M.Violations = 0));
  Acc;

  NewModel($200000, 64); M.ListFirst := 0;
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D3#$D0#$C9#$D3#$CF#$CB' '#$D0#$D2#$CF#$D3#$D4#$CF#$D2#$A6#$D7' '#$A6#$CD#$C5#$CE': neNoNamespace '#$A6' '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF'',
    (not TryOpen($200000, 1000)) and (Er = neNoNamespace) and ((M.Cc and 1) = 0) and D.Failed);
  Acc;

  { прошивка залишила контролер працюючим }
  NewModel($200000, 64); M.Cc := 1; M.Csts := 1;
  Ok := TryOpen($200000, 1000);
  Check(#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2' '#$D5#$D6#$C5' '#$D0#$D2#$C1#$C3#$C0#$D7#$C1#$D7': '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF', '#$D0#$CF#$D4#$A6#$CD' '#$CE#$C1#$CC#$C1#$DB#$D4#$CF#$D7#$C1#$CE#$CF' '#$CA' '#$D5#$D7#$A6#$CD#$CB#$CE#$C5#$CE#$CF'', Ok and (M.EnableCount = 1) and
    (M.Violations = 0));
  Acc;
  NewModel($200000, 64); M.Cc := 1; M.Csts := 1; M.DisableStuck := True;
  Ok := TryOpen($200000, 200);
  Check('RDY '#$CE#$C5' '#$DA#$CE#$C9#$CB#$C1#$A4': neDisableTimeout, '#$C1#$C4#$CD#$A6#$CE'-'#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$C9' '#$CE#$C5' '#$DE#$A6#$D0#$C1#$CC#$C9#$D3#$D8'', (not Ok) and (Er = neDisableTimeout) and
    (M.Aqa = 0) and (M.Asq = 0) and (M.Acq = 0) and (M.Intms = 0) and (M.EnableCount = 0) and
    (M.Violations = 0));
  Acc;
  NewModel($200000, 64); M.EnableStuck := True;
  Ok := TryOpen($200000, 200);
  Check('RDY '#$CE#$C5' '#$DA''''#$D1#$D7#$CC#$D1#$A4#$D4#$D8#$D3#$D1': neEnableTimeout, '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF'', (not Ok) and (Er = neEnableTimeout) and
    ((M.Cc and 1) = 0) and D.Failed and (not D.Opened));
  Acc;
  NewModel($200000, 64); M.FatalOnEnable := True;
  Ok := TryOpen($200000, 1000);
  Check('CFS '#$D0#$D2#$C9' '#$D7#$CD#$C9#$CB#$C1#$CE#$CE#$A6': neFatal, '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF'', (not Ok) and (Er = neFatal) and ((M.Cc and 1) = 0));
  Acc;

  { ================= негативн╕ в╕дкриття ================= }
  NewModel($200000, 64);
  FillChar(C, SizeOf(C), 0);
  Check(#$C2#$C5#$DA' '#$CF#$C7#$CC#$D1#$C4#$D5': neBadArgument', (not WsmNvmeOpen(C, Arena, $200000, 100, D, Er)) and (Er = neBadArgument));
  WsmNvmeInventory(C, Env, Base, Er);
  EnvNoWrite := Env; EnvNoWrite.MmioWrite := nil;
  C.Env := EnvNoWrite;
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' MmioWrite: neBadArgument', (not WsmNvmeOpen(C, Arena, $200000, 100, D, Er)) and
    (Er = neBadArgument));
  C.Env := Env;
  Check(#$C2#$C0#$C4#$D6#$C5#$D4' 0: neBadArgument', (not WsmNvmeOpen(C, Arena, $200000, 0, D, Er)) and (Er = neBadArgument));
  Check(#$C1#$D2#$C5#$CE#$C1' nil: neBadArena', (not WsmNvmeOpen(C, nil, $200000, 100, D, Er)) and (Er = neBadArena));
  Check(#$C1#$D2#$C5#$CE#$C1' '#$CE#$C5#$D7#$C9#$D2#$A6#$D7#$CE#$D1#$CE#$C1' ('#$D7#$A6#$D2#$D4#$D5#$C1#$CC#$D8#$CE#$C1'): neBadArena', (not WsmNvmeOpen(C, Arena + 8, $200000, 100, D, Er)) and
    (Er = neBadArena));
  Check(#$C1#$D2#$C5#$CE#$C1' '#$CE#$C5#$D7#$C9#$D2#$A6#$D7#$CE#$D1#$CE#$C1' ('#$C6#$A6#$DA#$C9#$DE#$CE#$C1'): neBadArena', (not WsmNvmeOpen(C, Arena, $200800, 100, D, Er)) and
    (Er = neBadArena));
  Check(#$C1#$D2#$C5#$CE#$C1' '#$DA#$C1' '#$C1#$C4#$D2#$C5#$D3#$CF#$C0' 0: neBadArena', (not WsmNvmeOpen(C, Arena, 0, 100, D, Er)) and (Er = neBadArena));
  Check(#$C1#$D2#$C5#$CE#$C1' '#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C0#$A4' '#$C1#$C4#$D2#$C5#$D3#$CE#$C9#$CA' '#$D0#$D2#$CF#$D3#$D4#$A6#$D2': neBadArena',
    (not WsmNvmeOpen(C, Arena, QWord($FFFFFFFFFFFFF000), 100, D, Er)) and (Er = neBadArena));
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C9' '#$C4#$CF' '#$C4#$A6#$A7' '#$CE#$C5' '#$D4#$CF#$D2#$CB#$C1#$C0#$D4#$D8#$D3#$D1' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$A6#$D7'', (M.Writes = 0) and (M.Violations = 0));
  Acc;

  NewModel($200000, 64); M.Cap := M.Cap and not (QWord(1) shl 37);
  Check('CAP.CSS '#$C2#$C5#$DA' NVM: neNoNvmCommandSet', (not TryOpen($200000, 100)) and (Er = neNoNvmCommandSet) and
    (M.Writes = 0));
  Acc;
  NewModel($200000, 64); M.Cap := M.Cap or (QWord(1) shl 48);
  Check('CAP.MPSMIN=1: nePageSize', (not TryOpen($200000, 100)) and (Er = nePageSize) and (M.Writes = 0));
  Acc;
  NewModel($200000, 64); M.Cap := (M.Cap and not QWord($FFFF)) or 2;
  Check('MQES=2 '#$CD#$C1#$CC#$CF' '#$C4#$CC#$D1' '#$C7#$CC#$C9#$C2#$C9#$CE#$C9' 4: neQueueTooSmall', (not TryOpen($200000, 100)) and (Er = neQueueTooSmall) and
    (M.Writes = 0));
  Acc;

  { ---- Identify, що не пройшов перев╕рку ---- }
  NewModel($200000, 64); FillChar(M.CtrlData, SizeOf(M.CtrlData), 0);
  Ok := TryOpen($200000, 1000);
  Check('Identify Controller '#$DA' '#$CE#$D5#$CC#$A6#$D7': neIdentifyBad, '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF'', (not Ok) and (Er = neIdentifyBad) and
    ((M.Cc and 1) = 0) and D.Failed);
  Acc;
  NewModel($200000, 64); FillChar(M.CtrlData, SizeOf(M.CtrlData), $FF);
  Check('Identify Controller '#$DA' '#$CF#$C4#$C9#$CE#$C9#$C3#$D8': neIdentifyBad', (not TryOpen($200000, 1000)) and (Er = neIdentifyBad));
  Acc;
  NewModel($200000, 64); M.CtrlData[512] := $56;
  Check('SQES: '#$CE#$C1#$CA#$C2#$A6#$CC#$D8#$DB#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2' 5 < 6: neIdentifyBad', (not TryOpen($200000, 1000)) and (Er = neIdentifyBad));
  Acc;
  NewModel($200000, 64); M.CtrlData[512] := $67;
  Check('SQES '#$CF#$C2#$CF#$D7''''#$D1#$DA#$CB#$CF#$D7#$C9#$CA' 7 > 6: neIdentifyBad', (not TryOpen($200000, 1000)) and (Er = neIdentifyBad));
  Acc;
  NewModel($200000, 64); M.CtrlData[513] := $34;
  Check('CQES: '#$CE#$C1#$CA#$C2#$A6#$CC#$D8#$DB#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2' 3 < 4: neIdentifyBad', (not TryOpen($200000, 1000)) and (Er = neIdentifyBad));
  Acc;
  NewModel($200000, 64); M.CtrlData[513] := $45;
  Check('CQES: '#$CF#$C2#$CF#$D7''''#$D1#$DA#$CB#$CF#$D7#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2' 5 > 4: neIdentifyBad', (not TryOpen($200000, 1000)) and (Er = neIdentifyBad));
  Acc;
  NewModel($200000, 64); M.CtrlData[512] := $86;
  Check('SQES 6..8 '#$C4#$CF#$D0#$D5#$D3#$D4#$C9#$CD#$CF'', TryOpen($200000, 1000));
  Acc;
  NewModel($200000, 64); Wr32(@M.CtrlData[516], 0);
  Check('NN=0: neNoNamespace', (not TryOpen($200000, 1000)) and (Er = neNoNamespace));
  Acc;
  NewModel($200000, 64);
  M.CtrlData[24] := 1; M.CtrlData[25] := 200; M.CtrlData[26] := Ord('A'); M.CtrlData[27] := Ord(' ');
  M.CtrlData[28] := Ord(' ');
  FillChar(M.CtrlData[29], 35, 32);
  Ok := TryOpen($200000, 1000);
  Check(#$CD#$CF#$C4#$C5#$CC#$D8': '#$CE#$C5#$C4#$D2#$D5#$CB#$CF#$D7#$C1#$CE#$A6' '#$C2#$C1#$CA#$D4#$C9' '#$DA#$C1#$CD#$A6#$CE#$C5#$CE#$CF' '#$CE#$C1' ?', Ok and (D.Model = '??A'));
  Acc;

  NewModel($200000, 64); FillChar(M.NsData, SizeOf(M.NsData), 0);
  Check('Identify NS '#$DA' '#$CE#$D5#$CC#$A6#$D7': neNoNamespace', (not TryOpen($200000, 1000)) and (Er = neNoNamespace));
  Acc;
  NewModel($200000, 64); FillChar(M.NsData[0], 16, 0);
  Check('NSZE=0: neEmptyDevice', (not TryOpen($200000, 1000)) and (Er = neEmptyDevice));
  Acc;
  NewModel($200000, 64); Wr32(@M.NsData[4], $10000);
  Check('NSZE>=2^48: neIdentifyBad', (not TryOpen($200000, 1000)) and (Er = neIdentifyBad));
  Acc;
  NewModel($200000, 64); M.NsData[26] := 1;
  Check(#$C6#$CF#$D2#$CD#$C1#$D4' 4096 (4Kn): neSectorSize', (not TryOpen($200000, 1000)) and (Er = neSectorSize) and
    ((M.Cc and 1) = 0));
  Acc;
  NewModel($200000, 64); Wr32(@M.NsData[128], (9 shl 16) or 8);
  Check(#$CD#$C5#$D4#$C1#$C4#$C1#$CE#$A6' 8 '#$C2#$C1#$CA#$D4#$A6#$D7': neSectorSize', (not TryOpen($200000, 1000)) and (Er = neSectorSize));
  Acc;
  NewModel($200000, 64); M.NsData[26] := 5;
  Check('FLBAS '#$D0#$CF#$DA#$C1' NLBAF: neIdentifyBad', (not TryOpen($200000, 1000)) and (Er = neIdentifyBad));
  Acc;
  NewModel($200000, 64); M.NsData[26] := $10;
  Check('FLBAS '#$C2#$A6#$D4' 4 ('#$CD#$C5#$D4#$C1#$C4#$C1#$CE#$A6' '#$D5' '#$CB#$A6#$CE#$C3#$A6') '#$A6#$C7#$CE#$CF#$D2#$D5#$A4#$D4#$D8#$D3#$D1', '#$A6#$CE#$C4#$C5#$CB#$D3' 0', TryOpen($200000, 1000));
  Acc;

  { ---- збо╖ контролера п╕д час команд ---- }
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
      0: Check('Identify '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF' '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2#$CF#$CD': neCommandStatus', (not Ok) and (Er = neCommandStatus));
      1: Check('Create CQ '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF': neCommandStatus', (not Ok) and (Er = neCommandStatus));
      2: Check('Create SQ '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF': neCommandStatus', (not Ok) and (Er = neCommandStatus));
      3: Check(#$DA#$C1#$D7#$C5#$D2#$DB#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$D0#$D2#$C9#$C8#$CF#$C4#$C9#$D4#$D8': neCommandTimeout', (not Ok) and (Er = neCommandTimeout));
      4: Check(#$DE#$D5#$D6#$C9#$CA' CID '#$D5' '#$DA#$C1#$D7#$C5#$D2#$DB#$C5#$CE#$CE#$A6': neBadCompletion', (not Ok) and (Er = neBadCompletion));
      5: Check(#$DE#$D5#$D6#$C9#$CA' SQID '#$D5' '#$DA#$C1#$D7#$C5#$D2#$DB#$C5#$CE#$CE#$A6': neBadCompletion', (not Ok) and (Er = neBadCompletion));
    end;
    Check(#$D0#$A6#$D3#$CC#$D1' '#$DA#$C2#$CF#$C0' '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF', '#$D3#$D4#$C1#$CE' '#$DA#$C2#$CF#$C0'', ((M.Cc and 1) = 0) and D.Failed and (not D.Opened));
    Check(#$D0#$A6#$D3#$CC#$D1' '#$DA#$C2#$CF#$C0' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$CC#$D1#$A4' neNotOpen', (not WsmNvmeReadSector(D, 0, Buf, Er)) and (Er = neNotOpen));
    Check(#$D0#$A6#$D3#$CC#$D1' '#$DA#$C2#$CF#$C0' '#$D0#$CF#$D2#$D5#$DB#$C5#$CE#$D8' '#$CD#$CF#$C4#$C5#$CC#$A6' '#$CE#$C5#$CD#$C1#$A4'', M.Violations = 0);
    Acc;
  end;
  NewModel($200000, 64);
  Ok := TryOpen($200000, 1000);
  M.FailIo := True;
  Ok := WsmNvmeReadSector(D, 0, Buf, Er);
  Check('Read '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF' '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2#$CF#$CD': neCommandStatus, '#$D3#$D4#$C1#$CE' '#$DA#$C2#$CF#$C0', '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF'',
    (not Ok) and (Er = neCommandStatus) and D.Failed and ((M.Cc and 1) = 0) and (D.LastStatus = $81));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$DA#$C2#$CF#$C0' Read '#$C4#$C1#$CC#$A6' neNotOpen', (not WsmNvmeReadSector(D, 1, Buf, Er)) and (Er = neNotOpen));
  Acc;
  NewModel($200000, 64);
  TryOpen($200000, 1000);
  M.NoComplete := True;
  Ok := WsmNvmeReadSector(D, 0, Buf, Er);
  Check('Read '#$C2#$C5#$DA' '#$DA#$C1#$D7#$C5#$D2#$DB#$C5#$CE#$CE#$D1': neCommandTimeout', (not Ok) and (Er = neCommandTimeout) and D.Failed);
  Acc;
  NewModel($200000, 64);
  TryOpen($200000, 1000);
  M.Csts := M.Csts or 2; M.NoComplete := True; D.Budget := 20000;
  Ok := WsmNvmeReadSector(D, 0, Buf, Er);
  Check('CFS '#$D0#$A6#$C4' '#$DE#$C1#$D3' '#$CF#$DE#$A6#$CB#$D5#$D7#$C1#$CE#$CE#$D1': neFatal', (not Ok) and (Er = neFatal));
  Acc;

  { ================= зб╕й MMIO на кожному доступ╕ в╕дкриття й читання ================= }
  NewModel($200000, 64);
  WsmNvmeInventory(C, Env, Base, Er);
  InvAccesses := M.Accesses;
  Ok := WsmNvmeOpen(C, Arena, $200000, 1000, D, Er);
  Ok := Ok and WsmNvmeReadSector(D, 1, Buf, Er);
  TotalAccesses := M.Accesses - InvAccesses;
  Acc;
  Check('MMIO: '#$DD#$C1#$D3#$CC#$C9#$D7#$C9#$CA' '#$DB#$CC#$D1#$C8' '#$D2#$CF#$C2#$C9#$D4#$D8' '#$C2#$C1#$C7#$C1#$D4#$CF' '#$C4#$CF#$D3#$D4#$D5#$D0#$A6#$D7' (' + IntToStr(TotalAccesses) + ')', Ok and (TotalAccesses > 20));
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
  Check('MMIO: '#$DA#$C2#$A6#$CA' '#$CE#$C1' '#$D6#$CF#$C4#$CE#$CF#$CD#$D5' '#$DA' ' + IntToStr(TotalAccesses) + ' '#$C4#$CF#$D3#$D4#$D5#$D0#$A6#$D7' '#$CE#$C5' '#$D0#$D2#$CF#$CA#$DB#$CF#$D7' '#$CE#$C5#$D0#$CF#$CD#$A6#$DE#$C5#$CE#$CF'', Swallowed = 0);
  Check('MMIO: '#$D0#$A6#$D3#$CC#$D1' '#$D6#$CF#$C4#$CE#$CF#$C7#$CF' '#$DA#$C2#$CF#$C0' '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2' '#$CE#$C5' '#$CC#$C9#$DB#$C9#$D7#$D3#$D1' '#$D7#$D7#$A6#$CD#$CB#$CE#$C5#$CE#$C9#$CD'', Running = 0);
  Check('MMIO: '#$CB#$CF#$D6#$C5#$CE' '#$DA#$C2#$A6#$CA' '#$C4#$C1#$D7' '#$CB#$CF#$C4' '#$D0#$CF#$CD#$C9#$CC#$CB#$C9'', NoCode = 0);

  { ================= читання не зм╕ню╓ диск, н╕чого зайвого ================= }
  Check(#$D6#$CF#$C4#$CE#$C1' '#$CD#$CF#$C4#$C5#$CC#$D8' '#$CE#$C5' '#$C2#$C1#$DE#$C9#$CC#$C1' '#$DA#$C1#$C2#$CF#$D2#$CF#$CE#$C5#$CE#$C9#$C8' '#$CB#$CF#$CD#$C1#$CE#$C4' ('#$C1#$C4#$CD#$A6#$CE' 0,1,4,5,6; I/O '#$CC#$C9#$DB#$C5' 2)', TotalForbidden = 0);
  Check(#$D6#$CF#$C4#$CE#$C1' '#$CD#$CF#$C4#$C5#$CC#$D8' '#$CE#$C5' '#$C2#$C1#$DE#$C9#$CC#$C1' '#$D0#$CF#$D2#$D5#$DB#$C5#$CE#$D8'', TotalViolations = 0);

  FreeMem(ArenaRaw);
  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures = 0 then
    WriteLn('WSM_NVME_SELFTEST_OK')
  else
    Halt(1);
end.
