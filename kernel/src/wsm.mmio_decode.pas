{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Розбір команди x86-64, якою гість торкнувся пристрою: скільки байтів, у який
  бік і звідки взяти значення. Лише пересилання mov, movzx, movsx: ними ходять
  до регістрів пристроїв. Решта дає Ok = False, і журнал чесно пише "невідомо".
  Чистий модуль: байти дає той, хто викликає. }
unit wsm.mmio_decode;

{$mode fpc}{$J-}{$CODEPAGE UTF8}

interface

const
  WsmInsnMax = 15;

type
  TWsmMmio = record
    Ok: Boolean;
    IsWrite: Boolean;
    Width: Byte;             { 1, 2, 4 або 8 байтів у пам'яті }
    Reg: ShortInt;           { номер регістра процесора; -1, коли значення в команді }
    HighByte: Boolean;       { AH, CH, DH, BH: другий байт регістра Reg }
    Imm: QWord;
    Length: Byte;            { довжина команди }
    DestWidth: Byte;         { читання: скільки байтів регістра міняється }
    Signed: Boolean;         { movsx, movsxd }
  end;

function WsmMmioDecode(Code: PByte; Count: LongInt): TWsmMmio;
{ Значення з регістра чи з команди, обрізане до ширини. }
function WsmMmioValue(const M: TWsmMmio; RegValue: QWord): QWord;
{ Новий вміст регістра після читання Mem, так, як це робить процесор. }
function WsmMmioMerge(const M: TWsmMmio; OldReg, Mem: QWord): QWord;

implementation

function WsmMmioDecode(Code: PByte; Count: LongInt): TWsmMmio;
var
  At: LongInt;
  Rex, Op, ModRm, Mode, Rm, Sib: Byte;
  Wide16, HasRex, HasImm: Boolean;
  ImmBytes, I: LongInt;

  function Take(var B: Byte): Boolean;
  begin
    Take := At < Count;
    if Take then
    begin
      B := Code[At];
      Inc(At);
    end
    else
      B := 0;
  end;

begin
  FillChar(WsmMmioDecode, SizeOf(WsmMmioDecode), 0);
  WsmMmioDecode.Reg := -1;
  if Count > WsmInsnMax then
    Count := WsmInsnMax;
  At := 0;
  Rex := 0;
  HasRex := False;
  Wide16 := False;
  repeat
    if not Take(Op) then
      Exit;
    case Op of
      $66: Wide16 := True;
      $26, $2E, $36, $3E, $64, $65: ;               { сегмент: адресу дає процесор }
      $40..$4F:
        begin
          Rex := Op;
          HasRex := True;
          if not Take(Op) then
            Exit;
          Break;                                    { REX стоїть одразу перед кодом }
        end;
    else
      Break;
    end;
  until False;

  HasImm := False;
  case Op of
    $88: begin WsmMmioDecode.IsWrite := True; WsmMmioDecode.Width := 1; end;
    $89: begin WsmMmioDecode.IsWrite := True; WsmMmioDecode.Width := 4; end;
    $8A: WsmMmioDecode.Width := 1;
    $8B: WsmMmioDecode.Width := 4;
    $C6: begin WsmMmioDecode.IsWrite := True; WsmMmioDecode.Width := 1; HasImm := True; end;
    $C7: begin WsmMmioDecode.IsWrite := True; WsmMmioDecode.Width := 4; HasImm := True; end;
    $63: WsmMmioDecode.Width := 4;
    $0F:
      begin
        if not Take(Op) then
          Exit;
        case Op of
          $B6, $BE: WsmMmioDecode.Width := 1;
          $B7, $BF: WsmMmioDecode.Width := 2;
        else
          Exit;
        end;
      end;
  else
    Exit;
  end;
  if (WsmMmioDecode.Width = 4) and (Op <> $63) then
  begin
    if (Rex and 8) <> 0 then
      WsmMmioDecode.Width := 8
    else if Wide16 then
      WsmMmioDecode.Width := 2;
  end;

  { куди лягає прочитане }
  if (Rex and 8) <> 0 then
    WsmMmioDecode.DestWidth := 8
  else if Wide16 then
    WsmMmioDecode.DestWidth := 2
  else
    WsmMmioDecode.DestWidth := 4;
  WsmMmioDecode.Signed := (Op = $BE) or (Op = $BF) or (Op = $63);
  if (Op = $8A) or (Op = $8B) then
    WsmMmioDecode.DestWidth := WsmMmioDecode.Width;

  if not Take(ModRm) then
    Exit;
  Mode := ModRm shr 6;
  Rm := ModRm and 7;
  if Mode = 3 then
    Exit;                                           { регістр, не пам'ять }
  if HasImm then
  begin
    if ((ModRm shr 3) and 7) <> 0 then
      Exit;
  end
  else
  begin
    WsmMmioDecode.Reg := ((ModRm shr 3) and 7) or ((Rex and 4) shl 1);
    { без REX коди 4..7 байтової команди означають AH, CH, DH, BH }
    if ((Op = $88) or (Op = $8A)) and not HasRex and (WsmMmioDecode.Reg >= 4) then
    begin
      WsmMmioDecode.HighByte := True;
      Dec(WsmMmioDecode.Reg, 4);
    end;
  end;
  if Rm = 4 then
  begin
    if not Take(Sib) then
      Exit;
    if (Mode = 0) and ((Sib and 7) = 5) then
      Inc(At, 4);
  end
  else if (Mode = 0) and (Rm = 5) then
    Inc(At, 4);
  if Mode = 1 then
    Inc(At, 1)
  else if Mode = 2 then
    Inc(At, 4);
  if HasImm then
  begin
    ImmBytes := WsmMmioDecode.Width;
    if ImmBytes = 8 then
      ImmBytes := 4;                                { 32 біти з розширенням знака }
    if At + ImmBytes > Count then
      Exit;
    for I := 0 to ImmBytes - 1 do
      WsmMmioDecode.Imm := WsmMmioDecode.Imm or (QWord(Code[At + I]) shl (8 * I));
    Inc(At, ImmBytes);
    if (WsmMmioDecode.Width = 8) and ((WsmMmioDecode.Imm and $80000000) <> 0) then
      WsmMmioDecode.Imm := WsmMmioDecode.Imm or QWord($FFFFFFFF00000000);
  end;
  if At > Count then
    Exit;
  WsmMmioDecode.Length := At;
  WsmMmioDecode.Ok := True;
end;

function WsmMmioValue(const M: TWsmMmio; RegValue: QWord): QWord;
begin
  if M.Reg < 0 then
    WsmMmioValue := M.Imm
  else if M.HighByte then
    WsmMmioValue := RegValue shr 8
  else
    WsmMmioValue := RegValue;
  if M.Width < 8 then
    WsmMmioValue := WsmMmioValue and ((QWord(1) shl (8 * M.Width)) - 1);
end;

function Low(Value: QWord; Bytes: Byte): QWord;
begin
  if Bytes >= 8 then
    Low := Value
  else
    Low := Value and ((QWord(1) shl (8 * Bytes)) - 1);
end;

function WsmMmioMerge(const M: TWsmMmio; OldReg, Mem: QWord): QWord;
var
  V: QWord;
begin
  V := Low(Mem, M.Width);
  if M.Signed and ((V shr (8 * M.Width - 1)) <> 0) and (M.Width < 8) then
    V := V or not ((QWord(1) shl (8 * M.Width)) - 1);
  case M.DestWidth of
    1:
      if M.HighByte then
        WsmMmioMerge := (OldReg and not QWord($FF00)) or (Low(V, 1) shl 8)
      else
        WsmMmioMerge := (OldReg and not QWord($FF)) or Low(V, 1);
    2: WsmMmioMerge := (OldReg and not QWord($FFFF)) or Low(V, 2);
    4: WsmMmioMerge := Low(V, 4);               { 32-бітний запис обнуляє старшу половину }
  else
    WsmMmioMerge := V;
  end;
end;

end.
