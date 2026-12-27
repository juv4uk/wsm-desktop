{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Розбір команди x86-64, якою гість торкнувся пристрою: скільки байтів, у який
  бік і звідки взяти значення. Лише пересилання mov, movzx, movsx: ними ходять
  до регістрів пристроїв. Решта дає Ok = False, і журнал чесно пише "невідомо".
  Чистий модуль: байти дає той, хто викликає. }
unit wsm.mmio_decode;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$J-}{$CODEPAGE UTF8}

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

  function Take(out B: Byte): Boolean;
  begin
    Result := At < Count;
    if Result then
    begin
      B := Code[At];
      Inc(At);
    end
    else
      B := 0;
  end;

begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Reg := -1;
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
    $88: begin Result.IsWrite := True; Result.Width := 1; end;
    $89: begin Result.IsWrite := True; Result.Width := 4; end;
    $8A: Result.Width := 1;
    $8B: Result.Width := 4;
    $C6: begin Result.IsWrite := True; Result.Width := 1; HasImm := True; end;
    $C7: begin Result.IsWrite := True; Result.Width := 4; HasImm := True; end;
    $63: Result.Width := 4;
    $0F:
      begin
        if not Take(Op) then
          Exit;
        case Op of
          $B6, $BE: Result.Width := 1;
          $B7, $BF: Result.Width := 2;
        else
          Exit;
        end;
      end;
  else
    Exit;
  end;
  if (Result.Width = 4) and (Op <> $63) then
  begin
    if (Rex and 8) <> 0 then
      Result.Width := 8
    else if Wide16 then
      Result.Width := 2;
  end;

  { куди лягає прочитане }
  if (Rex and 8) <> 0 then
    Result.DestWidth := 8
  else if Wide16 then
    Result.DestWidth := 2
  else
    Result.DestWidth := 4;
  Result.Signed := (Op = $BE) or (Op = $BF) or (Op = $63);
  if (Op = $8A) or (Op = $8B) then
    Result.DestWidth := Result.Width;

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
    Result.Reg := ((ModRm shr 3) and 7) or ((Rex and 4) shl 1);
    { без REX коди 4..7 байтової команди означають AH, CH, DH, BH }
    if ((Op = $88) or (Op = $8A)) and not HasRex and (Result.Reg >= 4) then
    begin
      Result.HighByte := True;
      Dec(Result.Reg, 4);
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
    ImmBytes := Result.Width;
    if ImmBytes = 8 then
      ImmBytes := 4;                                { 32 біти з розширенням знака }
    if At + ImmBytes > Count then
      Exit;
    for I := 0 to ImmBytes - 1 do
      Result.Imm := Result.Imm or (QWord(Code[At + I]) shl (8 * I));
    Inc(At, ImmBytes);
    if (Result.Width = 8) and ((Result.Imm and $80000000) <> 0) then
      Result.Imm := Result.Imm or QWord($FFFFFFFF00000000);
  end;
  if At > Count then
    Exit;
  Result.Length := At;
  Result.Ok := True;
end;

function WsmMmioValue(const M: TWsmMmio; RegValue: QWord): QWord;
begin
  if M.Reg < 0 then
    Result := M.Imm
  else if M.HighByte then
    Result := RegValue shr 8
  else
    Result := RegValue;
  if M.Width < 8 then
    Result := Result and ((QWord(1) shl (8 * M.Width)) - 1);
end;

function Low(Value: QWord; Bytes: Byte): QWord;
begin
  if Bytes >= 8 then
    Result := Value
  else
    Result := Value and ((QWord(1) shl (8 * Bytes)) - 1);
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
        Result := (OldReg and not QWord($FF00)) or (Low(V, 1) shl 8)
      else
        Result := (OldReg and not QWord($FF)) or Low(V, 1);
    2: Result := (OldReg and not QWord($FFFF)) or Low(V, 2);
    4: Result := Low(V, 4);               { 32-бітний запис обнуляє старшу половину }
  else
    Result := V;
  end;
end;

end.
