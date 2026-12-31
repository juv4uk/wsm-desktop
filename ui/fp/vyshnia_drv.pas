{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Драйвери Video, Keyboard і Mouse з RTL Free Pascal для IDE fp у "Вишні" (#948,
  ADR 0012). Замість терміналу fp розмовляє з оболонкою текстовим протоколом
  (ui/src/vy_proto.pas) через stdin і stdout: екран іде як клітинки, події йдуть
  назад. Модуль лише підміняє драйвери RTL у `initialization`; код самої IDE не
  змінюється. Канали: змінні VYSHNIA_IN і VYSHNIA_OUT (номери дескрипторів), без них stdin і
  stdout. Розмір сітки: VYSHNIA_COLS, VYSHNIA_ROWS (66 на 24). Цей файл наш і лежить під LicenseRef-VOLNOSTI; fp і RTL
  лишаються на своїх ліцензіях (GPL/LGPL з винятком для RTL), ми їх не присвоюємо.

  Політика кольорів на 1-бітному екрані (16 кольорів FV зводяться до атрибутів):
  фон синій або світло-сірий це звичайний папір; темний (чорний) і виділення
  (зелений, блакитний, червоний, пурпуровий, коричневий) це інверсія; текст
  темно-сірого кольору це притемнення (вимкнені пункти).
}
unit vyshnia_drv;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

{ Читає все, що надійшло від оболонки (не чекає довше TimeoutMs). }
procedure VyshniaPump(TimeoutMs: LongInt);
{ Бере наступну команду меню від оболонки; False, якщо черга порожня. }
function VyshniaTakeCommand(var Cmd: LongInt): Boolean;
{ Оболонка попросила закрити програму. }
function VyshniaCloseRequested: Boolean;
{ Рядок із байтами клітинок fp (CP437 і українські слоти) у UTF-8 для протоколу. }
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
  FdIn: LongInt = 0;     { канали протоколу: VYSHNIA_IN / VYSHNIA_OUT, інакше stdin/stdout }
  FdOut: LongInt = 1;

const
  {$IFDEF WSM_GUIX}
  {$I vy_cp437.inc}          { пакет Guix кладе файл в окремий каталог і передає його як -Fi }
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
      Halt(0);   { оболонка закрила канал: програма завершується }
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
  Tok := Copy(S, St, P - St);
  if P <= Length(S) then
    Inc(P);
end;

function ToInt(const S: string; Def: LongInt): LongInt;
begin
  ToInt := StrToIntDef(S, Def);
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

function VyshniaTakeCommand(var Cmd: LongInt): Boolean;
var
  I: LongInt;
begin
  VyshniaTakeCommand := CmdN > 0;
  Cmd := 0;
  if not VyshniaTakeCommand then
    Exit;
  Cmd := CmdQ[0];
  for I := 1 to CmdN - 1 do
    CmdQ[I - 1] := CmdQ[I];
  Dec(CmdN);
end;

function VyshniaCloseRequested: Boolean;
begin
  VyshniaCloseRequested := CloseReq;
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
  MapAttr := 0;
  case Bg of
    1, 7: ;                       { синій, світло-сірий: папір }
  else
    MapAttr := 1;                  { чорний і виділення: інверсія }
  end;
  if (Fg = 8) and (MapAttr = 0) then
    MapAttr := 8;                  { темно-сірий текст: вимкнено }
end;

const
  { Українські літери в клітинках fp: байти кодової сторінки 437, яких IDE не вживає.
    Порядок як у gen_uk.py: А Б В Г Ґ Д Е Є Ж З И І Ї Й К Л М Н О П Р С Т У Ф Х Ц Ч Ш Щ Ь Ю Я,
    потім ті самі малі (33+33). Слоти: 0x80..0xAF, 0xE0..0xEF, 0xF4..0xF7. }
  UkUni: array[0..65] of Word = (
    $0410, $0411, $0412, $0413, $0490, $0414, $0415, $0404, $0416, $0417, $0418, $0406, $0407, $0419,
    $041A, $041B, $041C, $041D, $041E, $041F, $0420, $0421, $0422, $0423, $0424, $0425, $0426, $0427,
    $0428, $0429, $042C, $042E, $042F,
    $0430, $0431, $0432, $0433, $0491, $0434, $0435, $0454, $0436, $0437, $0438, $0456, $0457, $0439,
    $043A, $043B, $043C, $043D, $043E, $043F, $0440, $0441, $0442, $0443, $0444, $0445, $0446, $0447,
    $0448, $0449, $044C, $044E, $044F);

{ Номер літери 0..67 за байтом fp або -1. }
function UkIndex(Ch: Byte): LongInt;
begin
  UkIndex := -1;
  if (Ch >= $80) and (Ch <= $AF) then
    UkIndex := Ch - $80
  else if (Ch >= $E0) and (Ch <= $EF) then
    UkIndex := 48 + Ch - $E0
  else if (Ch >= $F4) and (Ch <= $F7) then
    UkIndex := 64 + Ch - $F4;
end;

function UniOf(Ch: Byte): LongInt;
var
  K: LongInt;
begin
  K := UkIndex(Ch);
  if (K >= 0) and (K <= High(UkUni)) then
    Exit(UkUni[K]);
  if (Ch >= 32) and (Ch < 127) then
    UniOf := Ch
  else if Ch >= 128 then
    UniOf := Cp437High[Ch - 128]
  else
    UniOf := 32;
end;

function VyshniaToUtf8(const S: string): string;
var
  I: LongInt;
  U: LongInt;
begin
  VyshniaToUtf8 := '';
  for I := 1 to Length(S) do
  begin
    if Ord(S[I]) < 128 then
    begin
      VyshniaToUtf8 := VyshniaToUtf8 + S[I];
      Continue;
    end;
    U := UniOf(Ord(S[I]));
    if U < $800 then
      VyshniaToUtf8 := VyshniaToUtf8 + Chr($C0 or (U shr 6)) + Chr($80 or (U and $3F))
    else
      VyshniaToUtf8 := VyshniaToUtf8 + Chr($E0 or (U shr 12)) + Chr($80 or ((U shr 6) and $3F)) + Chr($80 or (U and $3F));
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
      SentBuf[I] := $FFFF;   { заведомо інше }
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
  VSetMode := False;   { розмір задає оболонка }
end;

function VModeCount: Word;
begin
  VModeCount := 1;
end;

function VModeData(Index: Word; var Data: TVideoMode): Boolean;
begin
  VModeData := Index = 0;
  if VModeData then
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
  VGetCursorType := CurType;
end;

procedure VSetCursorType(T: Word);
begin
  CurType := T;
end;

function VCaps: Word;
begin
  VCaps := 0;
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
  KGet := KeyQ[0];
  for I := 1 to KeyN - 1 do
    KeyQ[I - 1] := KeyQ[I];
  Dec(KeyN);
end;

function KPoll: TKeyEvent;
begin
  if KeyN = 0 then
    VyshniaPump(0);
  if KeyN > 0 then
    KPoll := KeyQ[0]
  else
    KPoll := 0;
end;

function KShift: Byte;
begin
  KShift := 0;
end;

function KPressed: Boolean;
begin
  KPressed := KPoll <> 0;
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
  MDetect := 2;
end;

procedure MShow;
begin
end;

procedure MHide;
begin
end;

function MGetX: Word;
begin
  MGetX := MouseX;
end;

function MGetY: Word;
begin
  MGetY := MouseY;
end;

function MGetButtons: Word;
begin
  MGetButtons := MouseButtons;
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
  MPoll := MouseN > 0;
  if MPoll then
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
  { TKeyboardDriver.KeyPressed з'явився ПІСЛЯ FPC 3.2.2: у стабільній
    гілці 3.2.2 поля немає (довідка: docs-html/current/rtl/keyboard/
    tkeyboarddriver.html - InitDriver, DoneDriver, GetKeyEvent,
    PollKeyEvent, GetShiftState, TranslateKeyEvent, TranslateKeyEventUniCode).
    У 3.3.1 поле є (freepascal.org/daily/...). Без охорони юніт не
    збирається на 3.2.2, а він потрібен саме 3.3.1 для Unicode-FV. }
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
