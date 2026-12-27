{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  H1 (ADR 0033): перелік пристроїв PCI. Розбір конфігураційного простору відокремлений від
  доступу до заліза: перелік бере читача подвійних слів, тож перевіряється на вигаданій шині.
  Доступ до заліза через порти CF8/CFC вбудованим асемблером FPC. Без RTL, купи й рядків.
}
unit wsm.pci;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$J-}{$CODEPAGE UTF8}
{$asmmode intel}

interface

type
  TWsmPciDevice = record
    Bus, Dev, Func: Byte;
    VendorId, DeviceId: Word;
    ClassCode, SubClass, ProgIf, Revision: Byte;
    HeaderType: Byte;       { без біта багатофункціональності }
  end;

  { Читає подвійне слово конфігураційного простору; Offset кратний чотирьом. }
  TWsmPciRead32 = function(Bus, Dev, Func, Offset: LongWord): LongWord;

{ Перебирає всі шини, пристрої й функції. Total це скільки знайдено, Stored скільки вмістилося
  в List (решта лише рахується). }
procedure WsmPciEnumerate(Read32: TWsmPciRead32; var List: array of TWsmPciDevice;
  out Stored, Total: LongInt);

{ Адреса для порту CF8 (механізм доступу N1). }
function WsmPciAddress(Bus, Dev, Func, Offset: LongWord): LongWord;

{$IFDEF CPUX86_64}
function WsmPciPortRead32(Bus, Dev, Func, Offset: LongWord): LongWord;
procedure WsmPciPortWrite32(Bus, Dev, Func, Offset, Value: LongWord);
{$ENDIF}

implementation

function WsmPciAddress(Bus, Dev, Func, Offset: LongWord): LongWord;
begin
  Result := LongWord($80000000) or ((Bus and $FF) shl 16) or ((Dev and $1F) shl 11) or
    ((Func and 7) shl 8) or (Offset and $FC);
end;

{$IFDEF CPUX86_64}
procedure Out32(Port: Word; Value: LongWord);
var
  P: Word;
  V: LongWord;
begin
  P := Port;
  V := Value;
  asm
    mov dx, P
    mov eax, V
    out dx, eax
  end ['RAX', 'RDX'];
end;

function In32(Port: Word): LongWord;
var
  P: Word;
  V: LongWord;
begin
  P := Port;
  asm
    mov dx, P
    in eax, dx
    mov V, eax
  end ['RAX', 'RDX'];
  Result := V;
end;

function WsmPciPortRead32(Bus, Dev, Func, Offset: LongWord): LongWord;
begin
  Out32($CF8, WsmPciAddress(Bus, Dev, Func, Offset));
  Result := In32($CFC);
end;

procedure WsmPciPortWrite32(Bus, Dev, Func, Offset, Value: LongWord);
begin
  Out32($CF8, WsmPciAddress(Bus, Dev, Func, Offset));
  Out32($CFC, Value);
end;
{$ENDIF}

procedure WsmPciEnumerate(Read32: TWsmPciRead32; var List: array of TWsmPciDevice;
  out Stored, Total: LongInt);
var
  Bus, Dev, Func, LastFunc: LongInt;
  Id, ClassReg, HeaderReg: LongWord;
begin
  Stored := 0;
  Total := 0;
  for Bus := 0 to 255 do
    for Dev := 0 to 31 do
    begin
      { Нема функції 0, отже нема пристрою. }
      if (Read32(Bus, Dev, 0, 0) and $FFFF) = $FFFF then
        Continue;
      HeaderReg := Read32(Bus, Dev, 0, $0C);
      if (HeaderReg and $00800000) <> 0 then
        LastFunc := 7
      else
        LastFunc := 0;
      for Func := 0 to LastFunc do
      begin
        Id := Read32(Bus, Dev, Func, 0);
        if (Id and $FFFF) = $FFFF then
          Continue;
        Inc(Total);
        if Stored > High(List) then
          Continue;
        ClassReg := Read32(Bus, Dev, Func, $08);
        HeaderReg := Read32(Bus, Dev, Func, $0C);
        List[Stored].Bus := Bus;
        List[Stored].Dev := Dev;
        List[Stored].Func := Func;
        List[Stored].VendorId := Id and $FFFF;
        List[Stored].DeviceId := Id shr 16;
        List[Stored].Revision := ClassReg and $FF;
        List[Stored].ProgIf := (ClassReg shr 8) and $FF;
        List[Stored].SubClass := (ClassReg shr 16) and $FF;
        List[Stored].ClassCode := ClassReg shr 24;
        List[Stored].HeaderType := (HeaderReg shr 16) and $7F;
        Inc(Stored);
      end;
    end;
end;

end.
