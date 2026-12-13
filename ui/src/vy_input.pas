{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Введення вказівника з /dev/input/event* (Linux, віха M1, #948).

  Підтримано відносні пристрої (миша) й абсолютні (планшет QEMU usb-tablet).
  Події віддаються в пікселях екрана; кнопка = BTN_LEFT або BTN_TOUCH.
  На інших системах OpenInput повертає 0 пристроїв.
}
unit vy_input;

{$mode objfpc}{$H+}

interface

type
  TInEvent = record
    Kind: LongInt;   { 0 рух, 1 кнопка натиснута, 2 відпущена }
    X, Y: LongInt;
  end;

  TInput = record
    N: LongInt;
    Fds: array[0..31] of LongInt;
    IsAbs: array[0..31] of Boolean;
    AbsMaxX, AbsMaxY: array[0..31] of LongInt;
    PX, PY: LongInt;
    MinX, MaxX, MinY, MaxY: LongInt;
    W, H: LongInt;
  end;

{ Повертає кількість відкритих пристроїв. }
function OpenInput(var I: TInput; AWidth, AHeight: LongInt): LongInt;
{ Читає все, що накопичилось. Повертає кількість подій у Ev. }
function PollInput(var I: TInput; var Ev: array of TInEvent): LongInt;
procedure CloseInput(var I: TInput);

implementation

{$IFDEF LINUX}
uses
  BaseUnix, SysUtils;

{$PACKRECORDS C}
type
  TRawEvent = record
    Sec, USec: Int64;
    Typ, Code: Word;
    Value: LongInt;
  end;
  TAbsInfo = record
    Value, Minimum, Maximum, Fuzz, Flat, Resolution: LongInt;
  end;
{$PACKRECORDS DEFAULT}

const
  EV_SYN = 0; EV_KEY = 1; EV_REL = 2; EV_ABS = 3;
  BTN_LEFT = $110; BTN_TOUCH = $14A;
  EVIOCGABS0 = $80184540;

function OpenInput(var I: TInput; AWidth, AHeight: LongInt): LongInt;
var
  K, Fd: LongInt;
  Info: TAbsInfo;
begin
  I.N := 0;
  I.W := AWidth; I.H := AHeight;
  I.MinX := 0; I.MaxX := AWidth - 1;
  I.MinY := 0; I.MaxY := AHeight - 1;
  I.PX := AWidth div 2; I.PY := AHeight div 2;
  for K := 0 to 31 do
  begin
    Fd := fpOpen('/dev/input/event' + IntToStr(K), O_RDONLY or O_NONBLOCK);
    if Fd < 0 then
      Continue;
    I.Fds[I.N] := Fd;
    I.IsAbs[I.N] := False;
    I.AbsMaxX[I.N] := 1; I.AbsMaxY[I.N] := 1;
    if fpIoctl(Fd, EVIOCGABS0, @Info) = 0 then
    begin
      I.IsAbs[I.N] := True;
      I.AbsMaxX[I.N] := Info.Maximum;
      if fpIoctl(Fd, EVIOCGABS0 + 1, @Info) = 0 then
        I.AbsMaxY[I.N] := Info.Maximum;
      if I.AbsMaxX[I.N] < 1 then I.AbsMaxX[I.N] := 1;
      if I.AbsMaxY[I.N] < 1 then I.AbsMaxY[I.N] := 1;
    end;
    Inc(I.N);
  end;
  Result := I.N;
end;

function Clamp(V, Lo, Hi: LongInt): LongInt;
begin
  if V < Lo then V := Lo;
  if V > Hi then V := Hi;
  Result := V;
end;

function PollInput(var I: TInput; var Ev: array of TInEvent): LongInt;
var
  D, K, Cnt, Num: LongInt;
  Buf: array[0..31] of TRawEvent;
  Moved: Boolean;

  procedure Emit(Kind: LongInt);
  begin
    if Result <= High(Ev) then
    begin
      Ev[Result].Kind := Kind;
      Ev[Result].X := I.PX;
      Ev[Result].Y := I.PY;
      Inc(Result);
    end;
  end;

begin
  Result := 0;
  for D := 0 to I.N - 1 do
    repeat
      Cnt := fpRead(I.Fds[D], @Buf[0], SizeOf(Buf));
      if Cnt <= 0 then
        Break;
      Num := Cnt div SizeOf(TRawEvent);
      Moved := False;
      for K := 0 to Num - 1 do
        case Buf[K].Typ of
          EV_REL:
            begin
              if Buf[K].Code = 0 then I.PX := I.PX + Buf[K].Value
              else if Buf[K].Code = 1 then I.PY := I.PY + Buf[K].Value
              else Continue;
              I.PX := Clamp(I.PX, I.MinX, I.MaxX);
              I.PY := Clamp(I.PY, I.MinY, I.MaxY);
              Moved := True;
            end;
          EV_ABS:
            begin
              if Buf[K].Code = 0 then
                I.PX := Buf[K].Value * (I.W - 1) div I.AbsMaxX[D]
              else if Buf[K].Code = 1 then
                I.PY := Buf[K].Value * (I.H - 1) div I.AbsMaxY[D]
              else Continue;
              I.PX := Clamp(I.PX, I.MinX, I.MaxX);
              I.PY := Clamp(I.PY, I.MinY, I.MaxY);
              Moved := True;
            end;
          EV_KEY:
            if (Buf[K].Code = BTN_LEFT) or (Buf[K].Code = BTN_TOUCH) then
            begin
              if Moved then begin Emit(0); Moved := False; end;
              if Buf[K].Value = 1 then Emit(1)
              else if Buf[K].Value = 0 then Emit(2);
            end;
          EV_SYN:
            if Moved then begin Emit(0); Moved := False; end;
        end;
      if Moved then
        Emit(0);
    until Cnt < SizeOf(Buf);
end;

procedure CloseInput(var I: TInput);
var
  K: LongInt;
begin
  for K := 0 to I.N - 1 do
    fpClose(I.Fds[K]);
  I.N := 0;
end;
{$ELSE}
function OpenInput(var I: TInput; AWidth, AHeight: LongInt): LongInt;
begin
  I.N := 0;
  Result := 0;
end;

function PollInput(var I: TInput; var Ev: array of TInEvent): LongInt;
begin
  Result := 0;
end;

procedure CloseInput(var I: TInput);
begin
end;
{$ENDIF}

end.
