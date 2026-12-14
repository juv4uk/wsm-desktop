{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Виведення кадру у фреймбуфер Linux /dev/fb0 (віхи M4b і M1, #948).

  Чиста частина (упаковка кольору, масштаб, малювання в пам'ять) працює й
  перевіряється на будь-якій системі. Лише робота з пристроєм залежить від Linux.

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

  TFbDev = record
    Fd, Tty: LongInt;
    Info: TFbInfo;
    Map: Pointer;
    Mem: array of Byte;
    Prev: array of Byte;   { біти кадру, показаного минулого разу: перемальовуються лише змінені рядки }
    PrevW, PrevH: LongInt;
    IsOpen: Boolean;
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

{ Відкриває пристрій, вмикає графічний режим консолі. '' або текст помилки. }
function FbOpen(const Path: string; var D: TFbDev): string;
{ Малює кадр у пам'ять пристрою. }
function FbShow(var D: TFbDev; const F: TFrame): string;
procedure FbClose(var D: TFbDev);

{ Показує кадр і тримає його. HoldSeconds = 0 означає «поки не зупинять». }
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

procedure RenderRow(const I: TFbInfo; const F: TFrame; FrameRow: LongInt;
  Scale, OffX: LongInt; Row: PByte; Ink, Paper, Margin: QWord);
var
  X, FX: LongInt;
  Value: QWord;
begin
  for X := 0 to I.Width - 1 do
  begin
    FX := X - OffX;
    if (FrameRow < 0) or (FX < 0) or (FX >= F.Width * Scale) then
      Value := Margin
    else if FrameGetPhys(F, FX div Scale, FrameRow) then
      Value := Ink
    else
      Value := Paper;
    PutPixel(I, Row, X, Value);
  end;
end;

function RenderToBuffer(const I: TFbInfo; const F: TFrame; Buf: PByte): Boolean;
var
  Scale, OffX, OffY, Y, FY, K: LongInt;
  Ink, Paper, Margin: QWord;
begin
  Result := False;
  if not (I.Bpp in [16, 24, 32]) then Exit;
  if (I.RedLen < 1) or (I.GreenLen < 1) or (I.BlueLen < 1) then Exit;
  if not FbScale(I, F, Scale, OffX, OffY) then Exit;
  Ink := PackRgb(I, InkR, InkG, InkB);
  Paper := PackRgb(I, PaperR, PaperG, PaperB);
  Margin := PackRgb(I, MarginR, MarginG, MarginB);
  { поле над кадром }
  if OffY > 0 then
  begin
    RenderRow(I, F, -1, Scale, OffX, Buf, Ink, Paper, Margin);
    for Y := 1 to OffY - 1 do
      Move(Buf^, (Buf + Y * I.Stride)^, I.Stride);
  end;
  { кадр: кожен рядок малюється один раз і копіюється Scale-1 разів }
  for FY := 0 to F.Height - 1 do
  begin
    Y := OffY + FY * Scale;
    RenderRow(I, F, FY, Scale, OffX, Buf + Y * I.Stride, Ink, Paper, Margin);
    for K := 1 to Scale - 1 do
      Move((Buf + Y * I.Stride)^, (Buf + (Y + K) * I.Stride)^, I.Stride);
  end;
  { поле під кадром }
  if OffY + F.Height * Scale < I.Height then
  begin
    Y := OffY + F.Height * Scale;
    RenderRow(I, F, -1, Scale, OffX, Buf + Y * I.Stride, Ink, Paper, Margin);
    for K := Y + 1 to I.Height - 1 do
      Move((Buf + Y * I.Stride)^, (Buf + K * I.Stride)^, I.Stride);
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
  HideCursor = #27'[?25l';
  ShowCursor = #27'[?25h';

function FbOpen(const Path: string; var D: TFbDev): string;
var
  V: TFbVar;
  X: TFbFix;
begin
  D.IsOpen := False;
  D.Tty := -1;
  D.Fd := fpOpen(Path, O_RDWR);
  if D.Fd < 0 then
    Exit('не вдалося відкрити ' + Path + ' (код ' + IntToStr(fpGetErrno) + ')');
  if (fpIoctl(D.Fd, FBIOGET_VSCREENINFO, @V) <> 0) or
     (fpIoctl(D.Fd, FBIOGET_FSCREENINFO, @X) <> 0) then
  begin
    fpClose(D.Fd);
    Exit('ioctl фреймбуфера не вдався');
  end;
  D.Info.Width := V.xres;
  D.Info.Height := V.yres;
  D.Info.Bpp := V.bits_per_pixel;
  D.Info.Stride := X.line_length;
  D.Info.RedOff := V.red.offset; D.Info.RedLen := V.red.length;
  D.Info.GreenOff := V.green.offset; D.Info.GreenLen := V.green.length;
  D.Info.BlueOff := V.blue.offset; D.Info.BlueLen := V.blue.length;
  WriteLn('фреймбуфер: ', D.Info.Width, 'x', D.Info.Height, ' ', D.Info.Bpp, ' біт, рядок ',
          D.Info.Stride, ' байт, R', D.Info.RedOff, '/', D.Info.RedLen, ' G', D.Info.GreenOff,
          '/', D.Info.GreenLen, ' B', D.Info.BlueOff, '/', D.Info.BlueLen);
  SetLength(D.Mem, D.Info.Stride * D.Info.Height);
  D.PrevW := 0;
  D.PrevH := 0;
  D.Map := fpMMap(nil, Length(D.Mem), PROT_READ or PROT_WRITE, MAP_SHARED, D.Fd, 0);
  if D.Map = MAP_FAILED then
  begin
    fpClose(D.Fd);
    Exit('mmap не вдався');
  end;
  { Забороняємо консолі писати текст поверх кадру. Помилка не критична. }
  D.Tty := fpOpen('/dev/tty0', O_RDWR);
  if D.Tty >= 0 then
  begin
    fpIoctl(D.Tty, KDSETMODE, Pointer(PtrUInt(KD_GRAPHICS)));
    { fbcon і в графічному режимі малює блимаючий курсор: ховаємо (ESC [ ? 25 l) }
    fpWrite(D.Tty, HideCursor[1], Length(HideCursor));
  end;
  D.IsOpen := True;
  Result := '';
end;

function FbShow(var D: TFbDev; const F: TFrame): string;
var
  Scale, OffX, OffY, FY, Y, K: LongInt;
  Ink, Paper, Margin: QWord;
begin
  if not D.IsOpen then
    Exit('пристрій не відкрито');
  if (D.PrevW <> F.Width) or (D.PrevH <> F.Height) or (Length(D.Prev) <> Length(F.Bits)) then
  begin
    if not RenderToBuffer(D.Info, F, @D.Mem[0]) then
      Exit('режим не підтримується (потрібні 16/24/32 біти й екран не менший за кадр)');
    Move(D.Mem[0], D.Map^, Length(D.Mem));
    D.PrevW := F.Width;
    D.PrevH := F.Height;
    D.Prev := Copy(F.Bits, 0, Length(F.Bits));
    Exit('');
  end;
  { кадр той самий за розмірами: малюємо й пересилаємо лише рядки, що змінилися }
  if not FbScale(D.Info, F, Scale, OffX, OffY) then
    Exit('режим не підтримується (потрібні 16/24/32 біти й екран не менший за кадр)');
  Ink := PackRgb(D.Info, InkR, InkG, InkB);
  Paper := PackRgb(D.Info, PaperR, PaperG, PaperB);
  Margin := PackRgb(D.Info, MarginR, MarginG, MarginB);
  for FY := 0 to F.Height - 1 do
  begin
    if CompareByte(D.Prev[FY * F.Stride], F.Bits[FY * F.Stride], F.Stride) = 0 then
      Continue;
    Y := OffY + FY * Scale;
    RenderRow(D.Info, F, FY, Scale, OffX, @D.Mem[Y * D.Info.Stride], Ink, Paper, Margin);
    for K := 1 to Scale - 1 do
      Move(D.Mem[Y * D.Info.Stride], D.Mem[(Y + K) * D.Info.Stride], D.Info.Stride);
    Move(D.Mem[Y * D.Info.Stride], (PByte(D.Map) + Y * D.Info.Stride)^, D.Info.Stride * Scale);
  end;
  D.Prev := Copy(F.Bits, 0, Length(F.Bits));
  Result := '';
end;

procedure FbClose(var D: TFbDev);
begin
  if not D.IsOpen then
    Exit;
  if D.Tty >= 0 then
  begin
    fpIoctl(D.Tty, KDSETMODE, Pointer(PtrUInt(KD_TEXT)));
    fpWrite(D.Tty, ShowCursor[1], Length(ShowCursor));
    fpClose(D.Tty);
  end;
  fpMUnmap(D.Map, Length(D.Mem));
  fpClose(D.Fd);
  D.IsOpen := False;
end;
{$ELSE}
function FbOpen(const Path: string; var D: TFbDev): string;
begin
  D.IsOpen := False;
  Result := 'вивід у фреймбуфер доступний лише на Linux';
end;

function FbShow(var D: TFbDev; const F: TFrame): string;
begin
  Result := 'вивід у фреймбуфер доступний лише на Linux';
end;

procedure FbClose(var D: TFbDev);
begin
end;
{$ENDIF}

function ShowOnFramebuffer(const F: TFrame; const Dev: string; HoldSeconds: LongInt): string;
var
  D: TFbDev;
  Waited: LongInt;
begin
  Result := FbOpen(Dev, D);
  if Result <> '' then
    Exit;
  Waited := 0;
  repeat
    Result := FbShow(D, F);
    if Result <> '' then
      Break;
    Sleep(1000);
    Inc(Waited);
  until (HoldSeconds > 0) and (Waited >= HoldSeconds);
  FbClose(D);
end;

end.
