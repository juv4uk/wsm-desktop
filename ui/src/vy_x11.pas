{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Вікно X11 (зокрема WSLg) для живого столу: ще один "фреймбуфер", не більше.

  Протокол X11 говоримо самі через unix-сокет, без libX11 та інших чужих бібліотек.
  Клавіші й мишу віддаємо тим самим шляхом, що й /dev/input: пишемо події Linux у
  канал, а читає їх vy_input. Тому повтор клавіш, Super і Alt+Shift поводяться
  однаково на залізі й у вікні.
}
unit vy_x11;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_frame, vy_fb, vy_input;

type
  TX11 = record
    Fd: LongInt;              { сокет X-сервера }
    PipeW: LongInt;           { куди пишемо події введення }
    Width, Height: LongInt;
    Window, Gc: LongWord;
    MaxRequest: LongInt;      { у байтах }
    WmProtocols, WmDelete: LongWord;
    Info: TFbInfo;            { вікно описане як 32-бітний фреймбуфер }
    Pixels, Shown: array of Byte;
    ShownValid: Boolean;
    CloseRequested: Boolean;
    Pending: array of Byte;   { недочитаний хвіст події }
    PendingLen: LongInt;
  end;

{ Чи означає рядок дисплей X11 (":0"), а не шлях пристрою. }
function X11IsDisplay(const Dev: string): Boolean;
{ Відкриває вікно й підключає введення до Inp. '' або текст помилки. }
function X11Open(const Display: string; AWidth, AHeight: LongInt;
  var X: TX11; var Inp: TInput): string;
{ Показує кадр; надсилає лише змінені рядки. }
function X11Show(var X: TX11; const F: TFrame): string;
{ Розбирає накопичені події сервера. Викликати перед PollInput. }
procedure X11Pump(var X: TX11);
{ Читає смугу вікна назад із сервера (для перевірки). '' або текст помилки. }
function X11ReadRow(var X: TX11; Y: LongInt; var Row: array of Byte): string;
procedure X11Close(var X: TX11);

implementation

{$IFNDEF LINUX}

function X11IsDisplay(const Dev: string): Boolean;
begin
  X11IsDisplay := False;
end;

function X11Open(const Display: string; AWidth, AHeight: LongInt;
  var X: TX11; var Inp: TInput): string;
begin
  FillChar(X, SizeOf(X), 0);
  X11Open := 'вікно X11 є лише на Linux';
end;

function X11Show(var X: TX11; const F: TFrame): string;
begin
  X11Show := 'вікно X11 є лише на Linux';
end;

procedure X11Pump(var X: TX11);
begin
end;

function X11ReadRow(var X: TX11; Y: LongInt; var Row: array of Byte): string;
begin
  X11ReadRow := 'вікно X11 є лише на Linux';
end;

procedure X11Close(var X: TX11);
begin
end;

{$ELSE}

uses
  BaseUnix, Sockets;

const
  EvSyn = 0; EvKeyType = 1; EvAbs = 3;
  BtnLeft = $110; BtnRight = $111;
  WindowEvents = 1 or 2 or 4 or 8 or 64 or $8000 or $20000;

type
  TUnixAddr = record
    Family: Word;
    Path: array[0..107] of AnsiChar;
  end;
  TBytes = array of Byte;

function X11IsDisplay(const Dev: string): Boolean;
begin
  X11IsDisplay := (Length(Dev) >= 2) and (Dev[1] = ':') and (Dev[2] in ['0'..'9']);
end;

function Pad4(N: LongInt): LongInt;
begin
  Pad4 := (N + 3) and not 3;
end;

procedure Put16(var B: TBytes; At, V: LongInt);
begin
  B[At] := V and $FF;
  B[At + 1] := (V shr 8) and $FF;
end;

procedure Put32(var B: TBytes; At: LongInt; V: LongWord);
begin
  Put16(B, At, V and $FFFF);
  Put16(B, At + 2, V shr 16);
end;

function Get16(const B: array of Byte; At: LongInt): LongInt;
begin
  Get16 := B[At] or (B[At + 1] shl 8);
end;

function Get32(const B: array of Byte; At: LongInt): LongWord;
begin
  Get32 := LongWord(Get16(B, At)) or (LongWord(Get16(B, At + 2)) shl 16);
end;

function WriteAll(Fd: LongInt; P: PByte; N: LongInt): Boolean;
var
  W: LongInt;
begin
  while N > 0 do
  begin
    W := fpWrite(Fd, P^, N);
    if W <= 0 then
    begin
      if (W < 0) and (fpgeterrno = ESysEINTR) then Continue;
      WriteAll := False;
      Exit;
    end;
    Inc(P, W);
    Dec(N, W);
  end;
  WriteAll := True;
end;

function ReadAll(Fd: LongInt; P: PByte; N: LongInt): Boolean;
var
  R: LongInt;
begin
  while N > 0 do
  begin
    R := fpRead(Fd, P^, N);
    if R <= 0 then
    begin
      if (R < 0) and (fpgeterrno = ESysEINTR) then Continue;
      ReadAll := False;
      Exit;
    end;
    Inc(P, R);
    Dec(N, R);
  end;
  ReadAll := True;
end;

{ Запит: перший байт код, другий дані, потім довжина в четвірках байтів. }
function Request(Code, Data, Size: LongInt): TBytes;
begin
  SetLength(Request, Size);
  FillChar(Request[0], Size, 0);
  Request[0] := Code;
  Request[1] := Data;
  Put16(Request, 2, Size div 4);
end;

function Send(var X: TX11; const B: TBytes): Boolean;
begin
  Send := WriteAll(X.Fd, @B[0], Length(B));
end;

{ Cookie з XAUTHORITY або ~/.Xauthority; порожньо, якщо немає (WSLg не вимагає). }
function ReadCookie(const DisplayNumber: string): TBytes;
var
  Fd, Len, At, N: LongInt;
  Path, Number, Name: AnsiString;
  Buf: array[0..16383] of Byte;

  function Field(var S: AnsiString): Boolean;
  var
    L: LongInt;
  begin
    S := '';
    if At + 2 > Len then begin Field := False; Exit; end;
    L := (Buf[At] shl 8) or Buf[At + 1];
    Inc(At, 2);
    if At + L > Len then begin Field := False; Exit; end;
    SetString(S, PAnsiChar(@Buf[At]), L);
    Inc(At, L);
    Field := True;
  end;

var
  Address, Data: AnsiString;
begin
  ReadCookie := nil;
  Path := fpGetEnv('XAUTHORITY');
  if Path = '' then Path := fpGetEnv('HOME') + '/.Xauthority';
  Fd := fpOpen(Path, O_RDONLY);
  if Fd < 0 then Exit;
  Len := fpRead(Fd, Buf, SizeOf(Buf));
  fpClose(Fd);
  At := 0;
  while At + 2 <= Len do
  begin
    Inc(At, 2);    { family }
    if not (Field(Address) and Field(Number) and Field(Name) and Field(Data)) then Exit;
    if (Name = 'MIT-MAGIC-COOKIE-1') and ((Number = '') or (Number = DisplayNumber)) then
    begin
      N := Length(Data);
      SetLength(ReadCookie, N);
      if N > 0 then Move(Data[1], ReadCookie[0], N);
      Exit;
    end;
  end;
end;

function Connect(const Number: string): LongInt;
var
  A: TUnixAddr;
  Path: AnsiString;
begin
  Connect := fpSocket(AF_UNIX, SOCK_STREAM, 0);
  if Connect < 0 then Exit;
  FillChar(A, SizeOf(A), 0);
  A.Family := AF_UNIX;
  Path := '/tmp/.X11-unix/X' + Number;
  Move(Path[1], A.Path[0], Length(Path));
  if fpConnect(Connect, PSockAddr(@A), 2 + Length(Path) + 1) <> 0 then
  begin
    fpClose(Connect);
    Connect := -1;
  end;
end;

function InternAtom(var X: TX11; const Name: AnsiString): LongWord;
var
  B: TBytes;
  Reply: array[0..31] of Byte;
begin
  InternAtom := 0;
  B := Request(16, 0, 8 + Pad4(Length(Name)));
  Put16(B, 4, Length(Name));
  Move(Name[1], B[8], Length(Name));
  if not Send(X, B) then Exit;
  { До показу вікна сервер не шле подій, тож наступні 32 байти є відповіддю. }
  if ReadAll(X.Fd, @Reply[0], 32) and (Reply[0] = 1) then
    InternAtom := Get32(Reply, 8);
end;

procedure ChangeProperty(var X: TX11; Prop, Kind: LongWord; Format: LongInt;
  const Data; Count: LongInt);
var
  B: TBytes;
  Bytes: LongInt;
begin
  Bytes := Count * (Format div 8);
  B := Request(18, 0, 24 + Pad4(Bytes));
  Put32(B, 4, X.Window);
  Put32(B, 8, Prop);
  Put32(B, 12, Kind);
  B[16] := Format;
  Put32(B, 20, Count);
  Move(Data, B[24], Bytes);
  Send(X, B);
end;

function X11Open(const Display: string; AWidth, AHeight: LongInt;
  var X: TX11; var Inp: TInput): string;
var
  Number: string;
  K, VendorLen, Formats, At: LongInt;
  B, Cookie, Setup: TBytes;
  Head: array[0..7] of Byte;
  IdBase, IdMask, Root, Pixmap, BlankGc, Cursor: LongWord;
  Hints: array[0..17] of LongWord;
  Delete: LongWord;
  Pipe: TFilDes;
const
  AuthName: AnsiString = 'MIT-MAGIC-COOKIE-1';
  Title: AnsiString = 'Vyshnia';
begin
  FillChar(X, SizeOf(X), 0);
  X.Fd := -1;
  X.PipeW := -1;
  Number := Copy(Display, 2, Length(Display));
  K := Pos('.', Number);
  if K > 0 then Number := Copy(Number, 1, K - 1);
  X.Fd := Connect(Number);
  if X.Fd < 0 then begin X11Open := 'не вдалося під''єднатися до дисплея ' + Display; Exit; end;

  Cookie := ReadCookie(Number);
  K := 0;
  if Length(Cookie) > 0 then K := Length(AuthName);
  SetLength(B, 12 + Pad4(K) + Pad4(Length(Cookie)));
  FillChar(B[0], Length(B), 0);
  B[0] := Ord('l');
  Put16(B, 2, 11);
  Put16(B, 6, K);
  Put16(B, 8, Length(Cookie));
  if K > 0 then
  begin
    Move(AuthName[1], B[12], K);
    Move(Cookie[0], B[12 + Pad4(K)], Length(Cookie));
  end;
  if not Send(X, B) or not ReadAll(X.Fd, @Head[0], 8) then
  begin
    X11Close(X);
    X11Open := 'X-сервер не відповів';
    Exit;
  end;
  SetLength(Setup, Get16(Head, 6) * 4);
  if (Length(Setup) < 32) or not ReadAll(X.Fd, @Setup[0], Length(Setup)) or (Head[0] <> 1) then
  begin
    X11Close(X);
    X11Open := 'X-сервер відмовив у з''єднанні';
    Exit;
  end;
  IdBase := Get32(Setup, 4);
  IdMask := Get32(Setup, 8);
  VendorLen := Get16(Setup, 16);
  X.MaxRequest := Get16(Setup, 18) * 4;
  Formats := Setup[21];
  At := 32 + Pad4(VendorLen) + 8 * Formats;     { перший екран }
  if (At + 40 > Length(Setup)) or (Setup[At + 38] <> 24) then
  begin
    X11Close(X);
    X11Open := 'потрібен екран із глибиною 24 біти';
    Exit;
  end;
  Root := Get32(Setup, At);

  X.Width := AWidth;
  X.Height := AHeight;
  X.Window := IdBase or (IdMask and (IdMask xor (IdMask - 1)));
  X.Gc := X.Window * 2 - IdBase;
  Pixmap := X.Gc + (X.Window - IdBase);
  BlankGc := Pixmap + (X.Window - IdBase);
  Cursor := BlankGc + (X.Window - IdBase);

  { Порожній системний вказівник: свій малює "Вишня". }
  B := Request(53, 1, 16);
  Put32(B, 4, Pixmap);
  Put32(B, 8, Root);
  Put16(B, 12, 1);
  Put16(B, 14, 1);
  Send(X, B);
  B := Request(55, 0, 20);
  Put32(B, 4, BlankGc);
  Put32(B, 8, Pixmap);
  Put32(B, 12, 4);          { GCForeground = 0 }
  Send(X, B);
  B := Request(70, 0, 20);  { PolyFillRectangle 1x1 }
  Put32(B, 4, Pixmap);
  Put32(B, 8, BlankGc);
  Put16(B, 16, 1);
  Put16(B, 18, 1);
  Send(X, B);
  B := Request(93, 0, 32);  { CreateCursor: маска з нулів, тобто невидимий }
  Put32(B, 4, Cursor);
  Put32(B, 8, Pixmap);
  Put32(B, 12, Pixmap);
  Send(X, B);

  B := Request(1, 0, 44);   { CreateWindow }
  Put32(B, 4, X.Window);
  Put32(B, 8, Root);
  Put16(B, 16, AWidth);
  Put16(B, 18, AHeight);
  Put16(B, 22, 1);          { InputOutput }
  Put32(B, 28, 2 or $800 or $4000);   { тло, події, вказівник }
  Put32(B, 32, 0);
  Put32(B, 36, WindowEvents);
  Put32(B, 40, Cursor);
  Send(X, B);
  B := Request(55, 0, 16);
  Put32(B, 4, X.Gc);
  Put32(B, 8, X.Window);
  Send(X, B);

  X.WmProtocols := InternAtom(X, 'WM_PROTOCOLS');
  X.WmDelete := InternAtom(X, 'WM_DELETE_WINDOW');
  Delete := X.WmDelete;
  ChangeProperty(X, X.WmProtocols, 4 { ATOM }, 32, Delete, 1);
  ChangeProperty(X, 39 { WM_NAME }, 31 { STRING }, 8, Title[1], Length(Title));
  FillChar(Hints, SizeOf(Hints), 0);
  Hints[0] := 16 or 32;     { найменший і найбільший розмір однакові }
  Hints[5] := AWidth; Hints[6] := AHeight;
  Hints[7] := AWidth; Hints[8] := AHeight;
  ChangeProperty(X, 40 { WM_NORMAL_HINTS }, 41 { WM_SIZE_HINTS }, 32, Hints, 18);
  B := Request(8, 0, 8);    { MapWindow }
  Put32(B, 4, X.Window);
  if not Send(X, B) then
  begin
    X11Close(X);
    X11Open := 'вікно не відкрилося';
    Exit;
  end;

  X.Info.Width := AWidth;
  X.Info.Height := AHeight;
  X.Info.Bpp := 32;
  X.Info.Stride := AWidth * 4;
  X.Info.RedOff := 16; X.Info.RedLen := 8;
  X.Info.GreenOff := 8; X.Info.GreenLen := 8;
  X.Info.BlueOff := 0; X.Info.BlueLen := 8;
  SetLength(X.Pixels, AWidth * AHeight * 4);
  SetLength(X.Shown, Length(X.Pixels));
  SetLength(X.Pending, 4096);

  if fpPipe(Pipe) <> 0 then
  begin
    X11Close(X);
    X11Open := 'не вдалося створити канал введення';
    Exit;
  end;
  fpFcntl(Pipe[0], F_SETFL, O_NONBLOCK);
  fpFcntl(Pipe[1], F_SETFL, O_NONBLOCK);
  X.PipeW := Pipe[1];
  OpenInputFrom(Inp, Pipe[0], AWidth, AHeight);
  X11Open := '';
end;

function PutRows(var X: TX11; First, Count: LongInt): Boolean;
var
  B: TBytes;
  Bytes: LongInt;
begin
  Bytes := Count * X.Info.Stride;
  SetLength(B, 24);
  FillChar(B[0], 24, 0);
  B[0] := 72;               { PutImage }
  B[1] := 2;                { ZPixmap }
  Put16(B, 2, (24 + Bytes) div 4);
  Put32(B, 4, X.Window);
  Put32(B, 8, X.Gc);
  Put16(B, 12, X.Width);
  Put16(B, 14, Count);
  Put16(B, 18, First);
  B[21] := 24;
  PutRows := Send(X, B) and WriteAll(X.Fd, @X.Pixels[First * X.Info.Stride], Bytes);
end;

function X11Show(var X: TX11; const F: TFrame): string;
var
  Y, First, Count, PerRequest: LongInt;

  function Changed(Row: LongInt): Boolean;
  begin
    Changed := not X.ShownValid or (CompareByte(X.Pixels[Row * X.Info.Stride],
      X.Shown[Row * X.Info.Stride], X.Info.Stride) <> 0);
  end;

begin
  if not RenderToBuffer(X.Info, F, @X.Pixels[0]) then
  begin
    X11Show := 'кадр не вміщується у вікно';
    Exit;
  end;
  PerRequest := (X.MaxRequest - 24) div X.Info.Stride;
  if PerRequest < 1 then begin X11Show := 'X-сервер приймає замалі запити'; Exit; end;
  Y := 0;
  while Y < X.Height do
  begin
    if not Changed(Y) then
    begin
      Inc(Y);
      Continue;
    end;
    First := Y;
    Count := 0;
    while (Y < X.Height) and (Count < PerRequest) and Changed(Y) do
    begin
      Inc(Y);
      Inc(Count);
    end;
    if not PutRows(X, First, Count) then begin X11Show := 'зв''язок із X-сервером обірвано'; Exit; end;
  end;
  Move(X.Pixels[0], X.Shown[0], Length(X.Pixels));
  X.ShownValid := True;
  X11Show := '';
end;

procedure Feed(var X: TX11; Kind, Code, Value: LongInt);
begin
  InputWrite(X.PipeW, Kind, Code, Value);
end;

procedure Pointing(var X: TX11; const E: array of Byte);
begin
  Feed(X, EvAbs, 0, SmallInt(Get16(E, 24)));
  Feed(X, EvAbs, 1, SmallInt(Get16(E, 26)));
  Feed(X, EvSyn, 0, 0);
end;

procedure Handle(var X: TX11; const E: array of Byte);
var
  Code: LongInt;
begin
  case E[0] and $7F of
    2, 3:                   { клавіша: код X = код Linux + 8 }
      if E[1] >= 8 then
      begin
        Feed(X, EvKeyType, E[1] - 8, Ord((E[0] and $7F) = 2));
        Feed(X, EvSyn, 0, 0);
      end;
    4, 5:
      begin
        Pointing(X, E);
        Code := 0;
        if E[1] = 1 then Code := BtnLeft
        else if E[1] = 3 then Code := BtnRight;
        if Code <> 0 then
        begin
          Feed(X, EvKeyType, Code, Ord((E[0] and $7F) = 4));
          Feed(X, EvSyn, 0, 0);
        end;
      end;
    6: Pointing(X, E);
    12: X.ShownValid := False;
    33:
      if (Get32(E, 8) = X.WmProtocols) and (Get32(E, 12) = X.WmDelete) then
        X.CloseRequested := True;
  end;
end;

procedure X11Pump(var X: TX11);
var
  P: TPollFd;
  R, At, K: LongInt;
  Repeated: Boolean;
  E, Next: array[0..31] of Byte;
begin
  if X.Fd < 0 then Exit;
  while True do
  begin
    P.fd := X.Fd;
    P.events := POLLIN;
    P.revents := 0;
    if fpPoll(@P, 1, 0) <= 0 then Break;
    R := fpRead(X.Fd, X.Pending[X.PendingLen], Length(X.Pending) - X.PendingLen);
    if R <= 0 then
    begin
      X.CloseRequested := True;
      Break;
    end;
    Inc(X.PendingLen, R);
    At := 0;
    while At + 32 <= X.PendingLen do
    begin
      for K := 0 to 31 do E[K] := X.Pending[At + K];
      { Автоповтор сервера (відпускання й натискання з тим самим часом) пропускаємо:
        "Вишня" повторює клавіші сама. }
      Repeated := False;
      if ((E[0] and $7F) = 3) and (At + 64 <= X.PendingLen) then
      begin
        for K := 0 to 31 do Next[K] := X.Pending[At + 32 + K];
        Repeated := ((Next[0] and $7F) = 2) and (Next[1] = E[1]) and
          (Get32(Next, 4) = Get32(E, 4));
      end;
      if Repeated then
        Inc(At, 32)
      else
        Handle(X, E);
      Inc(At, 32);
    end;
    if At < X.PendingLen then
      Move(X.Pending[At], X.Pending[0], X.PendingLen - At);
    Dec(X.PendingLen, At);
  end;
end;

function X11ReadRow(var X: TX11; Y: LongInt; var Row: array of Byte): string;
var
  B: TBytes;
  Reply: array[0..31] of Byte;
  Bytes, K: LongInt;
  Data: TBytes;
begin
  B := Request(73, 2, 20);  { GetImage, ZPixmap }
  Put32(B, 4, X.Window);
  Put16(B, 10, Y);
  Put16(B, 12, X.Width);
  Put16(B, 14, 1);
  Put32(B, 16, $FFFFFFFF);
  if not Send(X, B) then begin X11ReadRow := 'зв''язок обірвано'; Exit; end;
  repeat
    if not ReadAll(X.Fd, @Reply[0], 32) then begin X11ReadRow := 'зв''язок обірвано'; Exit; end;
    if Reply[0] = 0 then begin X11ReadRow := 'X-сервер повернув помилку'; Exit; end;
    if Reply[0] <> 1 then Handle(X, Reply);
  until Reply[0] = 1;
  Bytes := Get32(Reply, 4) * 4;
  SetLength(Data, Bytes);
  if (Bytes = 0) or not ReadAll(X.Fd, @Data[0], Bytes) then begin X11ReadRow := 'порожня відповідь'; Exit; end;
  if Bytes > Length(Row) then Bytes := Length(Row);
  for K := 0 to Bytes - 1 do Row[K] := Data[K];
  X11ReadRow := '';
end;

procedure X11Close(var X: TX11);
begin
  if X.PipeW >= 0 then fpClose(X.PipeW);
  if X.Fd >= 0 then fpClose(X.Fd);
  X.PipeW := -1;
  X.Fd := -1;
end;

{$ENDIF}

end.
