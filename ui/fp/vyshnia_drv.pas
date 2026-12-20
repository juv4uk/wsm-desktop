{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Драйвери Video, Keyboard ╕ Mouse з RTL Free Pascal для IDE fp у "Вишн╕" (#948,
  ADR 0012). Зам╕сть терм╕налу fp розмовля╓ з оболонкою текстовим протоколом
  (ui/src/vy_proto.pas) через stdin ╕ stdout: екран ╕де як кл╕тинки, под╕╖ йдуть
  назад. Модуль лише п╕дм╕ня╓ драйвери RTL у `initialization`; код само╖ IDE не
  зм╕ню╓ться. Канали: зм╕нн╕ VYSHNIA_IN ╕ VYSHNIA_OUT (номери дескриптор╕в), без них stdin ╕
  stdout. Розм╕р с╕тки: VYSHNIA_COLS, VYSHNIA_ROWS (66 на 24). Цей файл наш ╕ лежить п╕д LicenseRef-VOLNOSTI; fp ╕ RTL
  лишаються на сво╖х л╕ценз╕ях (GPL/LGPL з винятком для RTL), ми ╖х не присвою╓мо.

  Пол╕тика кольор╕в на 1-б╕тному екран╕ (16 кольор╕в FV зводяться до атрибут╕в):
  фон син╕й або св╕тло-с╕рий це звичайний пап╕р; темний (чорний) ╕ вид╕лення
  (зелений, блакитний, червоний, пурпуровий, коричневий) це ╕нверс╕я; текст
  темно-с╕рого кольору це притемнення (вимкнен╕ пункти).
}
unit vyshnia_drv;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

{ Чита╓ все, що над╕йшло в╕д оболонки (не чека╓ довше TimeoutMs). }
procedure VyshniaPump(TimeoutMs: LongInt);
{ Бере наступну команду меню в╕д оболонки; False, якщо черга порожня. }
function VyshniaTakeCommand(out Cmd: LongInt): Boolean;
{ Оболонка попросила закрити програму. }
function VyshniaCloseRequested: Boolean;
{ Рядок ╕з байтами кл╕тинок fp (CP437 ╕ укра╖нськ╕ слоти) у UTF-8 для протоколу. }
function VyshniaToUtf8(const S: string): string;
{ Один рядок протоколу в оболонку. }
procedure VyshniaSend(const Line: string);

implementation

uses
  BaseUnix, SysUtils, Video, Keyboard, Mouse;

const
  QMax = 256;
  DefaultCols = 66;
  DefaultRows = 24;

var
  KeyQ: array[0..QMax - 1] of TKeyEvent;
  KeyN: LongInt = 0;
  MouseQ: array[0..QMax - 1] of TMouseEvent;
  MouseN: LongInt = 0;
  CmdQ: array[0..QMax - 1] of LongInt;
  CmdN: LongInt = 0;
  CloseReq: Boolean = False;
  InBuf: string = '';
  MouseX: Word = 0;
  MouseY: Word = 0;
  MouseButtons: Word = 0;
  SentBuf: array of Word;
  SentCols: LongInt = 0;
  SentRows: LongInt = 0;
  CurX: Word = 0;
  CurY: Word = 0;
  CurType: Word = 0;
  SentCur: string = '';
  Cols: LongInt = DefaultCols;
  Rows: LongInt = DefaultRows;
  FdIn: LongInt = 0;     { канали протоколу: VYSHNIA_IN / VYSHNIA_OUT, ╕накше stdin/stdout }
  FdOut: LongInt = 1;

const
  {$IFDEF WSM_GUIX}
  {$I vy_cp437.inc}          { пакет Guix кладе файл в окремий каталог ╕ переда╓ його як -Fi }
  {$ELSE}
  {$I ../src/vy_cp437.inc}   { файл лежить в ui/src, не поряд }
  {$ENDIF}

procedure VyshniaSend(const Line: string);
var
  S: string;
  Off, N: LongInt;
begin
  S := Line + #10;
  Off := 1;
  while Off <= Length(S) do
  begin
    N := fpWrite(FdOut, S[Off], Length(S) - Off + 1);
    if N <= 0 then
    begin
      if (N < 0) and (fpGetErrno = ESysEINTR) then
        Continue;
      Halt(0);   { оболонка закрила канал: програма завершу╓ться }
    end;
    Inc(Off, N);
  end;
end;

function Tok(const S: string; var P: LongInt): string;
var
  St: LongInt;
begin
  St := P;
  while (P <= Length(S)) and (S[P] <> ' ') do
    Inc(P);
  Result := Copy(S, St, P - St);
  if P <= Length(S) then
    Inc(P);
end;

function ToInt(const S: string; Def: LongInt): LongInt;
begin
  Result := StrToIntDef(S, Def);
end;

procedure PushKey(K: TKeyEvent);
begin
  if KeyN < QMax then
  begin
    KeyQ[KeyN] := K;
    Inc(KeyN);
  end;
end;

procedure PushMouse(const E: TMouseEvent);
begin
  if MouseN < QMax then
  begin
    MouseQ[MouseN] := E;
    Inc(MouseN);
  end;
end;

procedure HandleLine(const L: string);
var
  P: LongInt;
  C, A, B, Bt: LongInt;
  E: TMouseEvent;
begin
  P := 1;
  C := 0;
  if L = '' then
    Exit;
  case L[1] of
    'K':
      begin
        Tok(L, P);
        PushKey(TKeyEvent(ToInt(Tok(L, P), 0)));
      end;
    'X':
      begin
        Tok(L, P);
        A := ToInt(Tok(L, P), 0);
        B := ToInt(Tok(L, P), 0);
        Bt := ToInt(Tok(L, P), 0);
        FillChar(E, SizeOf(E), 0);
        E.x := A;
        E.y := B;
        E.Buttons := Bt;
        if Bt <> MouseButtons then
        begin
          if Bt > MouseButtons then E.Action := MouseActionDown else E.Action := MouseActionUp;
        end
        else
          E.Action := MouseActionMove;
        MouseX := A;
        MouseY := B;
        MouseButtons := Bt;
        PushMouse(E);
      end;
    'C':
      begin
        Tok(L, P);
        if CmdN < QMax then
        begin
          CmdQ[CmdN] := ToInt(Tok(L, P), 0);
          Inc(CmdN);
        end;
      end;
    'Q': CloseReq := True;
  end;
end;

procedure VyshniaPump(TimeoutMs: LongInt);
var
  Fds: TPollFd;
  Chunk: array[0..1023] of Char;
  N, P: LongInt;
  Line: string;
begin
  Fds.fd := FdIn;
  Fds.events := POLLIN;
  Fds.revents := 0;
  N := fpPoll(@Fds, 1, TimeoutMs);
  if N <= 0 then
    Exit;
  if (Fds.revents and (POLLIN or POLLHUP)) = 0 then
    Exit;
  N := fpRead(FdIn, Chunk, SizeOf(Chunk));
  if N = 0 then
  begin
    CloseReq := True;   { канал закрито }
    Exit;
  end;
  if N < 0 then
    Exit;
  SetLength(Line, N);
  Move(Chunk[0], Line[1], N);
  InBuf := InBuf + Line;
  repeat
    P := Pos(#10, InBuf);
    if P = 0 then
      Break;
    HandleLine(Copy(InBuf, 1, P - 1));
    Delete(InBuf, 1, P);
  until False;
end;

function VyshniaTakeCommand(out Cmd: LongInt): Boolean;
var
  I: LongInt;
begin
  Result := CmdN > 0;
  Cmd := 0;
  if not Result then
    Exit;
  Cmd := CmdQ[0];
  for I := 1 to CmdN - 1 do
    CmdQ[I - 1] := CmdQ[I];
  Dec(CmdN);
end;

function VyshniaCloseRequested: Boolean;
begin
  Result := CloseReq;
end;

{ ---- Video ---- }

procedure VInit;
begin
  ScreenWidth := Cols;
  ScreenHeight := Rows;
  ScreenColor := True;
  SetLength(SentBuf, 0);
  SentCols := 0;
  SentRows := 0;
  SentCur := '';
  VyshniaSend('S ' + IntToStr(Cols) + ' ' + IntToStr(Rows));
end;

procedure VDone;
begin
  VyshniaSend('Q');
end;

function MapAttr(A: Word): LongInt;
var
  Fg, Bg: LongInt;
begin
  Fg := A and 15;
  Bg := (A shr 4) and 7;
  Result := 0;
  case Bg of
    1, 7: ;                       { син╕й, св╕тло-с╕рий: пап╕р }
  else
    Result := 1;                  { чорний ╕ вид╕лення: ╕нверс╕я }
  end;
  if (Fg = 8) and (Result = 0) then
    Result := 8;                  { темно-с╕рий текст: вимкнено }
end;

const
  { Укра╖нськ╕ л╕тери в кл╕тинках fp: байти кодово╖ стор╕нки 437, яких IDE не вжива╓.
    Порядок як у gen_uk.py: А Б В Г ╫ Д Е ╢ Ж З И ╤ ╥ Й К Л М Н О П Р С Т У Ф Х Ц Ч Ш Щ Ь Ю Я,
    пот╕м т╕ сам╕ мал╕ (33+33). Слоти: 0x80..0xAF, 0xE0..0xEF, 0xF4..0xF7. }
  UkUni: array[0..65] of Word = (
    $0410, $0411, $0412, $0413, $0490, $0414, $0415, $0404, $0416, $0417, $0418, $0406, $0407, $0419,
    $041A, $041B, $041C, $041D, $041E, $041F, $0420, $0421, $0422, $0423, $0424, $0425, $0426, $0427,
    $0428, $0429, $042C, $042E, $042F,
    $0430, $0431, $0432, $0433, $0491, $0434, $0435, $0454, $0436, $0437, $0438, $0456, $0457, $0439,
    $043A, $043B, $043C, $043D, $043E, $043F, $0440, $0441, $0442, $0443, $0444, $0445, $0446, $0447,
    $0448, $0449, $044C, $044E, $044F);

{ Номер л╕тери 0..67 за байтом fp або -1. }
function UkIndex(Ch: Byte): LongInt;
begin
  Result := -1;
  if (Ch >= $80) and (Ch <= $AF) then
    Result := Ch - $80
  else if (Ch >= $E0) and (Ch <= $EF) then
    Result := 48 + Ch - $E0
  else if (Ch >= $F4) and (Ch <= $F7) then
    Result := 64 + Ch - $F4;
end;

function UniOf(Ch: Byte): LongInt;
var
  K: LongInt;
begin
  K := UkIndex(Ch);
  if (K >= 0) and (K <= High(UkUni)) then
    Exit(UkUni[K]);
  if (Ch >= 32) and (Ch < 127) then
    Result := Ch
  else if Ch >= 128 then
    Result := Cp437High[Ch - 128]
  else
    Result := 32;
end;

function VyshniaToUtf8(const S: string): string;
var
  I: LongInt;
  U: LongInt;
begin
  Result := '';
  for I := 1 to Length(S) do
  begin
    if Ord(S[I]) < 128 then
    begin
      Result := Result + S[I];
      Continue;
    end;
    U := UniOf(Ord(S[I]));
    if U < $800 then
      Result := Result + Chr($C0 or (U shr 6)) + Chr($80 or (U and $3F))
    else
      Result := Result + Chr($E0 or (U shr 12)) + Chr($80 or ((U shr 6) and $3F)) + Chr($80 or (U and $3F));
  end;
end;

procedure VUpdate(Force: Boolean);
var
  Row, Col, First, Last, N, I, Idx: LongInt;
  Line, Cur: string;
  Cell: Word;
  Changed: Boolean;
begin
  if (VideoBuf = nil) or (ScreenWidth = 0) then
    Exit;
  if (SentCols <> ScreenWidth) or (SentRows <> ScreenHeight) or Force then
  begin
    SetLength(SentBuf, ScreenWidth * ScreenHeight);
    for I := 0 to High(SentBuf) do
      SentBuf[I] := $FFFF;   { заведомо ╕нше }
    SentCols := ScreenWidth;
    SentRows := ScreenHeight;
  end;
  Changed := False;
  for Row := 0 to ScreenHeight - 1 do
  begin
    First := -1;
    Last := -1;
    for Col := 0 to ScreenWidth - 1 do
      if VideoBuf^[Row * ScreenWidth + Col] <> SentBuf[Row * ScreenWidth + Col] then
      begin
        if First < 0 then First := Col;
        Last := Col;
      end;
    if First < 0 then
      Continue;
    N := Last - First + 1;
    Line := 'R ' + IntToStr(Row) + ' ' + IntToStr(First) + ' ' + IntToStr(N);
    for I := 0 to N - 1 do
    begin
      Idx := Row * ScreenWidth + First + I;
      Cell := VideoBuf^[Idx];
      SentBuf[Idx] := Cell;
      Line := Line + ' ' + IntToHex(UniOf(Cell and $FF), 1) + ':' + IntToHex(MapAttr(Cell shr 8), 1);
    end;
    VyshniaSend(Line);
    Changed := True;
  end;
  if CurType = crHidden then
    Cur := 'P ' + IntToStr(CurX) + ' ' + IntToStr(CurY) + ' 0'
  else
    Cur := 'P ' + IntToStr(CurX) + ' ' + IntToStr(CurY) + ' 1';
  if Cur <> SentCur then
  begin
    VyshniaSend(Cur);
    SentCur := Cur;
    Changed := True;
  end;
  if Changed then
    VyshniaSend('F');
end;

procedure VClear;
var
  I: LongInt;
begin
  if VideoBuf <> nil then
    for I := 0 to ScreenWidth * ScreenHeight - 1 do
      VideoBuf^[I] := $0720;
  VUpdate(True);
end;

function VSetMode(const Mode: TVideoMode): Boolean;
begin
  Result := False;   { розм╕р зада╓ оболонка }
end;

function VModeCount: Word;
begin
  Result := 1;
end;

function VModeData(Index: Word; var Data: TVideoMode): Boolean;
begin
  Result := Index = 0;
  if Result then
  begin
    Data.Col := Cols;
    Data.Row := Rows;
    Data.Color := True;
  end;
end;

procedure VSetCursorPos(X, Y: Word);
begin
  CurX := X;
  CurY := Y;
end;

function VGetCursorType: Word;
begin
  Result := CurType;
end;

procedure VSetCursorType(T: Word);
begin
  CurType := T;
end;

function VCaps: Word;
begin
  Result := 0;
end;

{ ---- Keyboard ---- }

procedure KInit;
begin
end;

procedure KDone;
begin
end;

function KGet: TKeyEvent;
var
  I: LongInt;
begin
  while KeyN = 0 do
  begin
    VyshniaPump(50);
    if CloseReq then
      Halt(0);
  end;
  Result := KeyQ[0];
  for I := 1 to KeyN - 1 do
    KeyQ[I - 1] := KeyQ[I];
  Dec(KeyN);
end;

function KPoll: TKeyEvent;
begin
  if KeyN = 0 then
    VyshniaPump(0);
  if KeyN > 0 then
    Result := KeyQ[0]
  else
    Result := 0;
end;

function KShift: Byte;
begin
  Result := 0;
end;

function KPressed: Boolean;
begin
  Result := KPoll <> 0;
end;

{ ---- Mouse ---- }

procedure MInit;
begin
end;

procedure MDone;
begin
end;

function MDetect: Byte;
begin
  Result := 2;
end;

procedure MShow;
begin
end;

procedure MHide;
begin
end;

function MGetX: Word;
begin
  Result := MouseX;
end;

function MGetY: Word;
begin
  Result := MouseY;
end;

function MGetButtons: Word;
begin
  Result := MouseButtons;
end;

procedure MSetXY(X, Y: Word);
begin
  MouseX := X;
  MouseY := Y;
end;

procedure MGetEvent(var E: TMouseEvent);
var
  I: LongInt;
begin
  while MouseN = 0 do
  begin
    VyshniaPump(50);
    if CloseReq then
      Halt(0);
  end;
  E := MouseQ[0];
  for I := 1 to MouseN - 1 do
    MouseQ[I - 1] := MouseQ[I];
  Dec(MouseN);
end;

function MPoll(var E: TMouseEvent): Boolean;
begin
  if MouseN = 0 then
    VyshniaPump(0);
  Result := MouseN > 0;
  if Result then
    E := MouseQ[0];
end;

procedure MPut(const E: TMouseEvent);
begin
  PushMouse(E);
end;

procedure InstallDrivers;
var
  V: TVideoDriver;
  K: TKeyboardDriver;
  M: TMouseDriver;
  S: string;
begin
  S := GetEnvironmentVariable('VYSHNIA_IN');
  if S <> '' then FdIn := StrToIntDef(S, 0);
  S := GetEnvironmentVariable('VYSHNIA_OUT');
  if S <> '' then FdOut := StrToIntDef(S, 1);
  S := GetEnvironmentVariable('VYSHNIA_COLS');
  if S <> '' then Cols := StrToIntDef(S, DefaultCols);
  S := GetEnvironmentVariable('VYSHNIA_ROWS');
  if S <> '' then Rows := StrToIntDef(S, DefaultRows);
  FillChar(V, SizeOf(V), 0);
  V.InitDriver := @VInit;
  V.DoneDriver := @VDone;
  V.UpdateScreen := @VUpdate;
  V.ClearScreen := @VClear;
  V.SetVideoMode := @VSetMode;
  V.GetVideoModeCount := @VModeCount;
  V.GetVideoModeData := @VModeData;
  V.SetCursorPos := @VSetCursorPos;
  V.GetCursorType := @VGetCursorType;
  V.SetCursorType := @VSetCursorType;
  V.GetCapabilities := @VCaps;
  SetVideoDriver(V);
  FillChar(K, SizeOf(K), 0);
  K.InitDriver := @KInit;
  K.DoneDriver := @KDone;
  K.GetKeyEvent := @KGet;
  K.PollKeyEvent := @KPoll;
  K.GetShiftState := @KShift;
  { TKeyboardDriver.KeyPressed з'явився П╤СЛЯ FPC 3.2.2: у стаб╕льн╕й
    г╕лц╕ 3.2.2 поля нема╓ (дов╕дка: docs-html/current/rtl/keyboard/
    tkeyboarddriver.html - InitDriver, DoneDriver, GetKeyEvent,
    PollKeyEvent, GetShiftState, TranslateKeyEvent, TranslateKeyEventUniCode).
    У 3.3.1 поле ╓ (freepascal.org/daily/...). Без охорони юн╕т не
    збира╓ться на 3.2.2, а в╕н потр╕бен саме 3.3.1 для Unicode-FV. }
{$if FPC_FULLVERSION >= 30300}
  K.KeyPressed := @KPressed;
{$endif}
  SetKeyboardDriver(K);
  FillChar(M, SizeOf(M), 0);
  M.UseDefaultQueue := False;
  M.InitDriver := @MInit;
  M.DoneDriver := @MDone;
  M.DetectMouse := @MDetect;
  M.ShowMouse := @MShow;
  M.HideMouse := @MHide;
  M.GetMouseX := @MGetX;
  M.GetMouseY := @MGetY;
  M.GetMouseButtons := @MGetButtons;
  M.SetMouseXY := @MSetXY;
  M.GetMouseEvent := @MGetEvent;
  M.PollMouseEvent := @MPoll;
  M.PutMouseEvent := @MPut;
  SetMouseDriver(M);
end;

initialization
  InstallDrivers;
end.
