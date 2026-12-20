{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Абсолютна миша в╕ртуально╖ машини (backdoor-порт VMware, його ма╓ QEMU ╕ VMware):
  курсор гостя йде точно за мишею хоста, без захоплення. На справжньому зал╕з╕ порту
  нема, WsmVmMouseInit поверта╓ False ╕ лиша╓ться PS/2. Переривання те саме, IRQ12.
}
unit wsm.vmmouse;

{$mode objfpc}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
{$asmmode intel}

interface

type
  TWsmVmMousePacket = record
    X, Y: LongInt;        { 0..65535 по ширин╕ й висот╕ екрана }
    Buttons: LongInt;     { б╕ти PS/2: 1 л╕ва, 2 права, 4 середня }
  end;

function WsmVmMouseInit: Boolean;
function WsmVmMouseRead(out Packet: TWsmVmMousePacket): Boolean;

implementation

const
  Magic = LongWord($564D5868);
  Port = $5658;
  CmdGetVersion = 10;
  CmdData = 39;
  CmdStatus = 40;
  CmdCommand = 41;
  ReadId = LongWord($45414552);
  RequestAbsolute = LongWord($53424152);
  Version = LongWord($3442554A);

type
  TRegs = record
    A, B, C, D: LongWord;
  end;

var
  Active: Boolean = False;

procedure Backdoor(Command, Param: LongWord; out R: TRegs);
var
  RA, RB, RC, RD: LongWord;
begin
  asm
    mov eax, Magic
    mov ebx, Param
    mov ecx, Command
    mov edx, Port
    in eax, dx
    mov RA, eax
    mov RB, ebx
    mov RC, ecx
    mov RD, edx
  end ['RAX', 'RBX', 'RCX', 'RDX', 'RSI', 'RDI'];
  R.A := RA;
  R.B := RB;
  R.C := RC;
  R.D := RD;
end;

function WsmVmMouseInit: Boolean;
var
  R: TRegs;
begin
  Active := False;
  { Без порту читання да╓ одиниц╕, а EBX лиша╓ться нашим нулем. }
  Backdoor(CmdGetVersion, 0, R);
  if (R.B <> Magic) or (R.A = $FFFFFFFF) then
    Exit(False);
  Backdoor(CmdCommand, ReadId, R);
  Backdoor(CmdStatus, 0, R);
  if (R.A and $FFFF) = 0 then
    Exit(False);
  Backdoor(CmdData, 1, R);
  if R.A <> Version then
    Exit(False);
  Backdoor(CmdCommand, RequestAbsolute, R);
  Active := True;
  Result := True;
end;

function WsmVmMouseRead(out Packet: TWsmVmMousePacket): Boolean;
var
  R: TRegs;
  Words: LongWord;
begin
  Packet.X := 0;
  Packet.Y := 0;
  Packet.Buttons := 0;
  if not Active then
    Exit(False);
  Backdoor(CmdStatus, 0, R);
  Words := R.A and $FFFF;
  if ((R.A shr 16) = $FFFF) or (Words < 4) then
    Exit(False);
  Backdoor(CmdData, 4, R);
  Packet.X := LongInt(R.B and $FFFF);
  Packet.Y := LongInt(R.C and $FFFF);
  if (R.A and $20) <> 0 then Packet.Buttons := Packet.Buttons or 1;
  if (R.A and $10) <> 0 then Packet.Buttons := Packet.Buttons or 2;
  if (R.A and $08) <> 0 then Packet.Buttons := Packet.Buttons or 4;
  Result := True;
end;

end.
