{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Виведення кадру у фреймбуфер Linux /dev/fb0 (віха M4b, #948).

  Чиста частина (упаковка кольору, масштаб, малювання в пам'ять) працює й
  перевіряється на будь-якій системі. Лише ShowOnFramebuffer залежить від Linux.

  Кадр 1 біт збільшується в ціле число разів (без згладжування) і
  центрується; решта екрана заливається фоном. Чорний піксель кадру стає
  кольором ІНК, білий кольором ПАПІР: це не змінює самого буфера, лише
  подання (так само вирішено для кольорової пари вікна).
}
unit vy_fb;

{$mode objfpc}{$H+}

interface

uses
  vy_frame;

type
  TFbInfo = record
    Width, Height, Bpp, Stride: LongInt;  { Stride в байтах }
    RedOff, RedLen, GreenOff, GreenLen, BlueOff, BlueLen: LongInt;
  end;

{ Кольори подання. }
const
  InkR = $10; InkG = $10; InkB = $18;
  PaperR = $F2; PaperG = $F0; PaperB = $E6;
  MarginR = $28; MarginG = $30; MarginB = $40;

function PackRgb(const I: TFbInfo; R, G, B: Byte): QWord;
{ Ціле збільшення, що вміщує кадр. False, якщо екран менший за кадр. }
function FbScale(const I: TFbInfo; const F: TFrame; out Scale, OffX, OffY: LongInt): Boolean;
{ Малює кадр у пам'ять розміром Stride*Height. Підтримує 16, 24, 32 біти. }
function RenderToBuffer(const I: TFbInfo; const F: TFrame; Buf: PByte): Boolean;
{ Повертає '' при успіху, інакше текст помилки. HoldSeconds = 0 означає «поки не
  зупинять». }
function ShowOnFramebuffer(const F: TFrame; const Dev: string; HoldSeconds: LongInt): string;

implementation

{$IFDEF LINUX}
uses
  BaseUnix, SysUtils;
{$ELSE}
uses
  SysUtils;
{$ENDIF}

function PackRgb(const I: TFbInfo; R, G, B: Byte): QWord;
begin
  Result :=
    (QWord(R shr (8 - I.RedLen)) shl I.RedOff) or
    (QWord(G shr (8 - I.GreenLen)) shl I.GreenOff) or
    (QWord(B shr (8 - I.BlueLen)) shl I.BlueOff);
end;

function FbScale(const I: TFbInfo; const F: TFrame; out Scale, OffX, OffY: LongInt): Boolean;
var
  SX, SY: LongInt;
begin
  Scale := 0; OffX := 0; OffY := 0;
  if (F.Width <= 0) or (F.Height <= 0) then
    Exit(False);
  SX := I.Width div F.Width;
  SY := I.Height div F.Height;
  if SX < SY then Scale := SX else Scale := SY;
  if Scale < 1 then
    Exit(False);
  OffX := (I.Width - F.Width * Scale) div 2;
  OffY := (I.Height - F.Height * Scale) div 2;
  Result := True;
end;

procedure PutPixel(const I: TFbInfo; Row: PByte; X: LongInt; Value: QWord);
var
  P: PByte;
begin
  case I.Bpp of
    16:
      begin
        P := Row + X * 2;
        P[0] := Byte(Value);
        P[1] := Byte(Value shr 8);
      end;
    24:
      begin
        P := Row + X * 3;
        P[0] := Byte(Value);
        P[1] := Byte(Value shr 8);
        P[2] := Byte(Value shr 16);
      end;
    32:
      begin
        P := Row + X * 4;
        P[0] := Byte(Value);
        P[1] := Byte(Value shr 8);
        P[2] := Byte(Value shr 16);
        P[3] := Byte(Value shr 24);
      end;
  end;
end;

function RenderToBuffer(const I: TFbInfo; const F: TFrame; Buf: PByte): Boolean;
var
  Scale, OffX, OffY, X, Y, FX, FY: LongInt;
  Ink, Paper, Margin: QWord;
begin
  Result := False;
  if not (I.Bpp in [16, 24, 32]) then Exit;
  if (I.RedLen < 1) or (I.GreenLen < 1) or (I.BlueLen < 1) then Exit;
  if not FbScale(I, F, Scale, OffX, OffY) then Exit;
  Ink := PackRgb(I, InkR, InkG, InkB);
  Paper := PackRgb(I, PaperR, PaperG, PaperB);
  Margin := PackRgb(I, MarginR, MarginG, MarginB);
  for Y := 0 to I.Height - 1 do
    for X := 0 to I.Width - 1 do
    begin
      FX := X - OffX;
      FY := Y - OffY;
      if (FX < 0) or (FY < 0) or (FX >= F.Width * Scale) or (FY >= F.Height * Scale) then
        PutPixel(I, Buf + Y * I.Stride, X, Margin)
      else if FrameGet(F, FX div Scale, FY div Scale) then
        PutPixel(I, Buf + Y * I.Stride, X, Ink)
      else
        PutPixel(I, Buf + Y * I.Stride, X, Paper);
    end;
  Result := True;
end;

{$IFDEF LINUX}
{$PACKRECORDS C}
type
  TFbBitfield = record
    offset, length, msb_right: LongWord;
  end;
  TFbVar = record
    xres, yres, xres_virtual, yres_virtual, xoffset, yoffset,
    bits_per_pixel, grayscale: LongWord;
    red, green, blue, transp: TFbBitfield;
    nonstd, activate, height, width, accel_flags, pixclock,
    left_margin, right_margin, upper_margin, lower_margin,
    hsync_len, vsync_len, sync, vmode, rotate, colorspace: LongWord;
    reserved: array[0..3] of LongWord;
  end;
  TFbFix = record
    id: array[0..15] of Char;
    smem_start: PtrUInt;
    smem_len, type_, type_aux, visual: LongWord;
    xpanstep, ypanstep, ywrapstep: Word;
    line_length: LongWord;
    mmio_start: PtrUInt;
    mmio_len, accel: LongWord;
    capabilities: Word;
    reserved: array[0..1] of Word;
  end;
{$PACKRECORDS DEFAULT}

const
  FBIOGET_VSCREENINFO = $4600;
  FBIOGET_FSCREENINFO = $4602;
  KDSETMODE = $4B3A;
  KD_TEXT = 0;
  KD_GRAPHICS = 1;

function ShowOnFramebuffer(const F: TFrame; const Dev: string; HoldSeconds: LongInt): string;
var
  Fd, Tty: cint;
  V: TFbVar;
  X: TFbFix;
  Info: TFbInfo;
  Map: Pointer;
  Mem: array of Byte;
  Waited: LongInt;
begin
  Fd := fpOpen(Dev, O_RDWR);
  if Fd < 0 then
    Exit('не вдалося відкрити ' + Dev + ' (код ' + IntToStr(fpGetErrno) + ')');
  if (fpIoctl(Fd, FBIOGET_VSCREENINFO, @V) <> 0) or
     (fpIoctl(Fd, FBIOGET_FSCREENINFO, @X) <> 0) then
  begin
    fpClose(Fd);
    Exit('ioctl фреймбуфера не вдався');
  end;
  Info.Width := V.xres;
  Info.Height := V.yres;
  Info.Bpp := V.bits_per_pixel;
  Info.Stride := X.line_length;
  Info.RedOff := V.red.offset; Info.RedLen := V.red.length;
  Info.GreenOff := V.green.offset; Info.GreenLen := V.green.length;
  Info.BlueOff := V.blue.offset; Info.BlueLen := V.blue.length;
  WriteLn('фреймбуфер: ', Info.Width, 'x', Info.Height, ' ', Info.Bpp, ' біт, рядок ',
          Info.Stride, ' байт, R', Info.RedOff, '/', Info.RedLen, ' G', Info.GreenOff,
          '/', Info.GreenLen, ' B', Info.BlueOff, '/', Info.BlueLen);
  SetLength(Mem, Info.Stride * Info.Height);
  if not RenderToBuffer(Info, F, @Mem[0]) then
  begin
    fpClose(Fd);
    Exit('режим не підтримується (потрібні 16/24/32 біти й екран не менший за кадр)');
  end;
  Map := fpMMap(nil, Length(Mem), PROT_READ or PROT_WRITE, MAP_SHARED, Fd, 0);
  if Map = MAP_FAILED then
  begin
    fpClose(Fd);
    Exit('mmap не вдався');
  end;
  { Забороняємо консолі писати текст поверх кадру. Помилка не критична. }
  Tty := fpOpen('/dev/tty0', O_RDWR);
  if Tty >= 0 then
    fpIoctl(Tty, KDSETMODE, Pointer(PtrUInt(KD_GRAPHICS)));
  Waited := 0;
  repeat
    Move(Mem[0], Map^, Length(Mem));
    Sleep(1000);
    Inc(Waited);
  until (HoldSeconds > 0) and (Waited >= HoldSeconds);
  if Tty >= 0 then
  begin
    fpIoctl(Tty, KDSETMODE, Pointer(PtrUInt(KD_TEXT)));
    fpClose(Tty);
  end;
  fpMUnmap(Map, Length(Mem));
  fpClose(Fd);
  Result := '';
end;
{$ELSE}
function ShowOnFramebuffer(const F: TFrame; const Dev: string; HoldSeconds: LongInt): string;
begin
  Result := 'вивід у фреймбуфер доступний лише на Linux';
end;
{$ENDIF}

end.
