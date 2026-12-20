{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Сер╕йний порт COM1 (16550) на вбудованому асемблер╕ FPC: налаштування й побайтовий вив╕д.
  Без RTL ╕ рядк╕в ╕з купи. Налаштування (38400 8N1) повторю╓ попередн╕й entry.s.
}
unit wsm.serial;

{$mode objfpc}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
{$asmmode intel}

interface

procedure SerialInit;
procedure PutC(C: AnsiChar);
procedure Say(S: PAnsiChar);
procedure SayDec(V: QWord);
procedure SayHex(V: LongWord; Width: LongInt);
{ Те саме для 64 б╕т: адреси й CR2 у 32 б╕ти не вм╕щаються. }
procedure SayHex64(V: QWord; Width: LongInt);

implementation

procedure OutByte(Port: Word; Value: Byte);
var
  P: Word;
  V: Byte;
begin
  P := Port;
  V := Value;
  asm
    mov dx, P
    mov al, V
    out dx, al
  end ['RAX', 'RDX'];
end;

function InByte(Port: Word): Byte;
var
  P: Word;
  V: Byte;
begin
  P := Port;
  asm
    mov dx, P
    in al, dx
    mov V, al
  end ['RAX', 'RDX'];
  Result := V;
end;

procedure SerialInit;
begin
  OutByte($3F9, $00);   { без переривань }
  OutByte($3FB, $80);   { доступ до д╕льника }
  OutByte($3F8, $01);   { д╕льник 1, молодший байт }
  OutByte($3F9, $00);   { старший байт }
  OutByte($3FB, $03);   { 8N1 }
  OutByte($3FA, $C7);   { черги }
  OutByte($3FC, $0B);   { DTR, RTS, OUT2 }
end;

procedure PutC(C: AnsiChar);
var
  Spins: LongInt;
begin
  { Обмежене оч╕кування: без порту ядро не повинно зависати. }
  for Spins := 1 to 100000 do
    if (InByte($3FD) and $20) <> 0 then
    begin
      OutByte($3F8, Ord(C));
      Exit;
    end;
end;

procedure Say(S: PAnsiChar);
begin
  while S^ <> #0 do
  begin
    PutC(S^);
    Inc(S);
  end;
end;

procedure SayDec(V: QWord);
var
  Digits: array[0..23] of AnsiChar;
  N: LongInt;
begin
  N := 0;
  repeat
    Digits[N] := AnsiChar(Ord('0') + LongInt(V mod 10));
    V := V div 10;
    Inc(N);
  until V = 0;
  while N > 0 do
  begin
    Dec(N);
    PutC(Digits[N]);
  end;
end;

procedure SayHex(V: LongWord; Width: LongInt);
var
  I, D: LongInt;
begin
  for I := Width - 1 downto 0 do
  begin
    D := (V shr (I * 4)) and $F;
    if D < 10 then
      PutC(AnsiChar(Ord('0') + D))
    else
      PutC(AnsiChar(Ord('a') + D - 10));
  end;
end;

procedure SayHex64(V: QWord; Width: LongInt);
var
  I, D: LongInt;
begin
  if Width > 16 then
    Width := 16;
  for I := Width - 1 downto 0 do
  begin
    D := LongInt((V shr (I * 4)) and $F);
    if D < 10 then
      PutC(AnsiChar(Ord('0') + D))
    else
      PutC(AnsiChar(Ord('a') + D - 10));
  end;
end;

end.
