{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Власний режим екрана на відеокартах із регістрами Bochs VBE (QEMU, Bochs,
  VirtualBox). Прошивка UEFI не дає режимів, менших за 640x480, а самі регістри
  приймають будь-який. На залізі без них ідентифікатор не читається, і нічого
  не змінюється.
}
unit wsm.bochs_vbe;

{$mode objfpc}{$J-}{$CODEPAGE UTF8}
{$asmmode intel}

interface

{ True, якщо відеокарта прийняла режим Width x Height, 32 біти, рядок без
  добивки. Width кратна 8. Адреса буфера кадру не змінюється. }
function WsmBochsVbeSetMode(Width, Height: Word): Boolean;

implementation

const
  IndexPort = $1CE;
  DataPort = $1CF;
  RegId = 0;
  RegXRes = 1;
  RegYRes = 2;
  RegBpp = 3;
  RegEnable = 4;
  RegVirtWidth = 6;
  RegXOffset = 8;
  RegYOffset = 9;
  Enabled = $01;
  LinearBuffer = $40;

procedure PortOutWord(PortValue, DataValue: Word);
var
  PortLocal, DataLocal: Word;
begin
  PortLocal := PortValue;
  DataLocal := DataValue;
  asm
    mov dx, PortLocal
    mov ax, DataLocal
    out dx, ax
  end ['RAX', 'RDX'];
end;

function PortInWord(PortValue: Word): Word;
var
  PortLocal, DataLocal: Word;
begin
  PortLocal := PortValue;
  asm
    mov dx, PortLocal
    in ax, dx
    mov DataLocal, ax
  end ['RAX', 'RDX'];
  Result := DataLocal;
end;

procedure WriteReg(Index, Value: Word);
begin
  PortOutWord(IndexPort, Index);
  PortOutWord(DataPort, Value);
end;

function ReadReg(Index: Word): Word;
begin
  PortOutWord(IndexPort, Index);
  Result := PortInWord(DataPort);
end;

function WsmBochsVbeSetMode(Width, Height: Word): Boolean;
var
  Id: Word;
begin
  Id := ReadReg(RegId);
  if (Id < $B0C0) or (Id > $B0CF) then
    Exit(False);
  WriteReg(RegEnable, 0);
  WriteReg(RegXRes, Width);
  WriteReg(RegYRes, Height);
  WriteReg(RegBpp, 32);
  WriteReg(RegEnable, Enabled or LinearBuffer);
  WriteReg(RegVirtWidth, Width);
  WriteReg(RegXOffset, 0);
  WriteReg(RegYOffset, 0);
  Result := (ReadReg(RegXRes) = Width) and (ReadReg(RegYRes) = Height) and
    (ReadReg(RegVirtWidth) = Width);
end;

end.
