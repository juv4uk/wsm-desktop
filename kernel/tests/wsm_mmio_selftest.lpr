{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Розбір команд доступу до пристрою: байти так, як їх кладуть компілятори. }
program wsm_mmio_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

uses
  wsm.mmio_decode;

var
  Checks, Failed: LongInt;

{ Width 0: команду треба відхилити. }
procedure One(const Code: array of Byte; IsWrite: Boolean; Width: Byte; Reg: LongInt;
  const What: string);
var
  M: TWsmMmio;
  Ok: Boolean;
begin
  M := WsmMmioDecode(@Code[0], Length(Code));
  if Width = 0 then
    Ok := not M.Ok
  else
    Ok := M.Ok and (M.IsWrite = IsWrite) and (M.Width = Width) and (M.Reg = Reg) and
      (M.Length = Length(Code));
  Inc(Checks);
  if not Ok then
  begin
    Inc(Failed);
    WriteLn('ПРОВАЛ: ', What);
  end;
end;

procedure Value(const Code: array of Byte; RegValue, Want: QWord; const What: string);
var
  M: TWsmMmio;
begin
  M := WsmMmioDecode(@Code[0], Length(Code));
  Inc(Checks);
  if not M.Ok or (WsmMmioValue(M, RegValue) <> Want) then
  begin
    Inc(Failed);
    WriteLn('ПРОВАЛ: ', What);
  end;
end;

procedure Merge(const Code: array of Byte; Old, Mem, Want: QWord; const What: string);
var
  M: TWsmMmio;
begin
  M := WsmMmioDecode(@Code[0], Length(Code));
  Inc(Checks);
  if not M.Ok or (WsmMmioMerge(M, Old, Mem) <> Want) then
  begin
    Inc(Failed);
    WriteLn('ПРОВАЛ: ', What);
  end;
end;

const
  Full = QWord($1122334455667788);

begin
  Merge([$8B, $00], Full, $AABBCCDD, $AABBCCDD, '32 біти обнуляють старшу половину');
  Merge([$48, $8B, $00], Full, QWord($F0F1F2F3F4F5F6F7), QWord($F0F1F2F3F4F5F6F7), '64 біти');
  Merge([$66, $8B, $00], Full, $ABCD, QWord($112233445566ABCD), '16 бітів лишають решту');
  Merge([$8A, $00], Full, $EE, QWord($11223344556677EE), 'байт у молодший');
  Merge([$8A, $26], Full, $EE, QWord($112233445566EE88), 'байт у AH');
  Merge([$0F, $B6, $08], Full, $80, $80, 'movzx');
  Merge([$0F, $BE, $08], Full, $80, $FFFFFF80, 'movsx у 32 біти');
  Merge([$48, $0F, $BF, $08], Full, $8000, QWord($FFFFFFFFFFFF8000), 'movsx у 64 біти');
  Merge([$48, $63, $00], Full, $80000000, QWord($FFFFFFFF80000000), 'movsxd');
  Merge([$66, $0F, $B6, $08], Full, $7F, QWord($112233445566007F), 'movzx у 16 бітів');
  One([$8B, $00], False, 4, 0, 'mov eax, [rax]');
  One([$89, $08], True, 4, 1, 'mov [rax], ecx');
  One([$48, $8B, $18], False, 8, 3, 'mov rbx, [rax]');
  One([$44, $8B, $40, $04], False, 4, 8, 'mov r8d, [rax+4]');
  One([$66, $89, $02], True, 2, 0, 'mov [rdx], ax');
  One([$8A, $06], False, 1, 0, 'mov al, [rsi]');
  One([$88, $26], True, 1, 0, 'mov [rsi], ah');
  One([$40, $88, $26], True, 1, 4, 'mov [rsi], spl (з REX)');
  One([$8B, $05, 1, 2, 3, 4], False, 4, 0, 'mov eax, [rip+d32]');
  One([$8B, $04, $25, 0, 0, 0, 0], False, 4, 0, 'mov eax, [d32] через SIB');
  One([$8B, $84, $88, 1, 0, 0, 0], False, 4, 0, 'mov eax, [rax+rcx*4+d32]');
  One([$65, $8B, $00], False, 4, 0, 'з префіксом сегмента');
  One([$0F, $B6, $08], False, 1, 1, 'movzx ecx, byte [rax]');
  One([$0F, $BF, $10], False, 2, 2, 'movsx edx, word [rax]');
  One([$48, $63, $00], False, 4, 0, 'movsxd rax, dword [rax]');
  One([$C7, $40, $04, $78, $56, $34, $12], True, 4, -1, 'mov dword [rax+4], imm');
  One([$C6, $00, $7F], True, 1, -1, 'mov byte [rax], imm');
  One([$89, $C8], False, 0, 0, 'mov eax, ecx: не пам''ять');
  One([$01, $08], False, 0, 0, 'add [rax], ecx: не пересилання');
  One([$F3, $A4], False, 0, 0, 'rep movsb');
  One([$8B], False, 0, 0, 'обірвана команда');
  One([$C7, $00, $01], False, 0, 0, 'обірване число');
  Value([$89, $08], QWord($1122334455667788), $55667788, '32 біти з регістра');
  Value([$88, $26], $ABCD, $AB, 'другий байт регістра');
  Value([$48, $C7, $00, $FF, $FF, $FF, $FF], 0, QWord($FFFFFFFFFFFFFFFF), 'число з розширенням знака');
  Value([$C7, $00, $78, $56, $34, $12], 0, $12345678, 'число з команди');

  if Failed <> 0 then
  begin
    WriteLn('MMIO: провалів ', Failed, ' з ', Checks);
    Halt(1);
  end;
  WriteLn('MMIO=PASS checks=', Checks);
end.
