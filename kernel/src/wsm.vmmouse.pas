{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Абсолютна миша віртуальної машини (backdoor-порт VMware, його має QEMU і VMware):
  курсор гостя йде точно за мишею хоста, без захоплення. На справжньому залізі порту
  нема, WsmVmMouseInit повертає False і лишається PS/2. Переривання те саме, IRQ12.
}
unit wsm.vmmouse;

{$mode fpc}{$J-}{$CODEPAGE UTF8}
{$asmmode intel}

interface

type
  TWsmVmMousePacket = record
    X, Y: LongInt;        { 0..65535 по ширині й висоті екрана }
    Buttons: LongInt;     { біти PS/2: 1 ліва, 2 права, 4 середня }
  end;

function WsmVmMouseInit: Boolean;
{ Чи є абсолютна миша взагалі (навіть коли її вимкнено). }
function WsmVmMousePresent: Boolean;
{ False: віддати мишу PS/2 (відносні рухи, хост її захоплює); True: повернути абсолютну. }
procedure WsmVmMouseSetAbsolute(Absolute: Boolean);
function WsmVmMouseRead(var Packet: TWsmVmMousePacket): Boolean;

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
  RequestDisable = LongWord($000000F5);

type
  TRegs = record
    A, B, C, D: LongWord;
  end;

var
  Active: Boolean = False;
  Present: Boolean = False;

procedure Backdoor(Command, Param: LongWord; var R: TRegs);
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
  { Без порту читання дає одиниці, а EBX лишається нашим нулем. }
  Backdoor(CmdGetVersion, 0, R);
  if (R.B <> Magic) or (R.A = $FFFFFFFF) then
    begin WsmVmMouseInit := False; Exit; end;
  Backdoor(CmdCommand, ReadId, R);
  Backdoor(CmdStatus, 0, R);
  if (R.A and $FFFF) = 0 then
    begin WsmVmMouseInit := False; Exit; end;
  Backdoor(CmdData, 1, R);
  if R.A <> Version then
    begin WsmVmMouseInit := False; Exit; end;
  Backdoor(CmdCommand, RequestAbsolute, R);
  Active := True;
  Present := True;
  WsmVmMouseInit := True;
end;

function WsmVmMousePresent: Boolean;
begin
  WsmVmMousePresent := Present;
end;

procedure WsmVmMouseSetAbsolute(Absolute: Boolean);
var
  R: TRegs;
begin
  if (not Present) or (Absolute = Active) then
    Exit;
  if Absolute then
    WsmVmMouseInit
  else
  begin
    Backdoor(CmdCommand, RequestDisable, R);
    Active := False;
  end;
end;

function WsmVmMouseRead(var Packet: TWsmVmMousePacket): Boolean;
var
  R: TRegs;
  Words: LongWord;
begin
  Packet.X := 0;
  Packet.Y := 0;
  Packet.Buttons := 0;
  if not Active then
    begin WsmVmMouseRead := False; Exit; end;
  Backdoor(CmdStatus, 0, R);
  Words := R.A and $FFFF;
  if ((R.A shr 16) = $FFFF) or (Words < 4) then
    begin WsmVmMouseRead := False; Exit; end;
  Backdoor(CmdData, 4, R);
  Packet.X := LongInt(R.B and $FFFF);
  Packet.Y := LongInt(R.C and $FFFF);
  if (R.A and $20) <> 0 then Packet.Buttons := Packet.Buttons or 1;
  if (R.A and $10) <> 0 then Packet.Buttons := Packet.Buttons or 2;
  if (R.A and $08) <> 0 then Packet.Buttons := Packet.Buttons or 4;
  WsmVmMouseRead := True;
end;

end.
