{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Протокол поверхні: як програма в окремому процесі (наприклад IDE fp) розмовляє з
  оболонкою (#948, ADR 0012). Рядки тексту KOI8-U, кінець рядка LF.

  Програма -> оболонка:
    S ширина висота            розмір сітки в клітинках
    R рядок колонка n К:А ...  n клітинок: код Unicode (hex) і атрибути (hex)
    T текст                    назва вікна
    P колонка рядок видимий    курсор (видимий 0 або 1)
    MB                         почати нове меню (старе забуто)
    MT номер назва             заголовок: номер 0..2
    MI номер дія підказка<TAB>текст
                               пункт; дія: ціле >= 0 (команда програми), x вимкнений,
                               - розділювач
    ME                         меню готове: оболонка його підставляє
    F                          кадр завершено: можна малювати
    Q                          програма завершується

  Оболонка -> програма (будуються функціями Ev...):
    K код                      клавіша (TKeyEvent FPC, десяткове)
    X колонка рядок кнопки     миша в клітинках; кнопки: біт 0 ліва, 1 права
    C команда                  вибрано пункт меню програми
    Z ширина висота            розмір змінився
    Q                          закрити програму

  Зіпсований рядок не валить оболонку: він лічиться в Errors і ігнорується.
}
unit vy_proto;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

// {$codepage utf8} потрібен, бо Title і MenuTitle - ShortString. Без нього
// присвоєння UTF-8 рядка в ShortString перекодовує байти в системну кодову
// сторінку, і під локаллю без UTF-8 кириличні назви вікон стають '?'.

interface

uses
  vy_wm_types,
  vy_cells, vy_wm, vy_layout;

type
  TSurface = record
    Grid: TCellGrid;
    Title: string[127];
    CurX, CurY: LongInt;
    CurVisible: Boolean;
    Dirty: Boolean;            { після F: кадр цілий }
    Menu: TAppMenu;            { меню, яке будується між MB і ME }
    MenuReady: Boolean;        { ME отримано, ще не підставлене }
    CloseRequested: Boolean;
    Errors: LongInt;
  end;

procedure SurfInit(var S: TSurface; Cols, Rows: LongInt);
{ Застосовує один рядок протоколу; False, якщо рядок зіпсований. }
function SurfApply(var S: TSurface; const Line: string): Boolean;

{ Рядки оболонка -> програма. }
{ Клавіша оболонки (vy_events) у фізичну подію TKeyEvent FPC: прапор 3 у старшому байті,
  стан Shift/Ctrl/Alt (1/4/8) у третьому, скан-код у другому, символ у молодшому. }
function PhysKey(Key, Mods: LongInt): LongInt;
function EvKey(Key: LongInt): string;
function EvMouse(Col, Row, Buttons: LongInt): string;
function EvCommand(Cmd: LongInt): string;
function EvSize(Cols, Rows: LongInt): string;
function EvClose: string;

{ Рядки програма -> оболонка (для драйверів і тестів). }
function MsgSize(Cols, Rows: LongInt): string;
function MsgCells(Row, Col: LongInt; const Cells: array of TCell): string;
function MsgFlush: string;

implementation

uses
  SysUtils, vy_text;

procedure SurfInit(var S: TSurface; Cols, Rows: LongInt);
begin
  GridInit(S.Grid, Cols, Rows);
  S.Title := '';
  S.CurX := 0;
  S.CurY := 0;
  S.CurVisible := False;
  S.Dirty := False;
  FillChar(S.Menu, SizeOf(S.Menu), 0);
  S.MenuReady := False;
  S.CloseRequested := False;
  S.Errors := 0;
end;

{ Береже слово до пробілу; P іде за ним і за одним пробілом. }
function NextToken(const S: string; var P: LongInt): string;
var
  Start: LongInt;
begin
  Start := P;
  while (P <= Length(S)) and (S[P] <> ' ') do
    Inc(P);
  NextToken := Copy(S, Start, P - Start);
  if P <= Length(S) then
    Inc(P);
end;

function ParseInt(const T: string; var V: LongInt): Boolean;
var
  Code: LongInt;
begin
  Val(T, V, Code);
  ParseInt := (Code = 0) and (T <> '');
end;

function ParseHex(const T: string; var V: LongInt): Boolean;
var
  Code: LongInt;
begin
  ParseHex := False;
  if (T = '') or (Length(T) > 8) then
    Exit;
  Val('$' + T, V, Code);
  ParseHex := Code = 0;
end;

function SurfApply(var S: TSurface; const Line: string): Boolean;
var
  P, A, B, C, N, I, J, Colon: LongInt;
  Cmd, Tok, Rest, Hint, Text: string;
  Ch, Attr: LongInt;
begin
  SurfApply := False;
  P := 1;
  Cmd := NextToken(Line, P);
  if Cmd = 'S' then
  begin
    if ParseInt(NextToken(Line, P), A) and ParseInt(NextToken(Line, P), B) and
       (A >= 1) and (A <= GridColsMax) and (B >= 1) and (B <= GridRowsMax) then
    begin
      GridInit(S.Grid, A, B);
      SurfApply := True;
    end;
  end
  else if Cmd = 'R' then
  begin
    if ParseInt(NextToken(Line, P), A) and ParseInt(NextToken(Line, P), B) and
       ParseInt(NextToken(Line, P), N) and (A >= 0) and (A < S.Grid.Rows) and (B >= 0) and (N >= 0) and
       (B + N <= S.Grid.Cols) then
    begin
      SurfApply := True;
      for I := 0 to N - 1 do
      begin
        Tok := NextToken(Line, P);
        Colon := Pos(':', Tok);
        if (Colon = 0) or (not ParseHex(Copy(Tok, 1, Colon - 1), Ch)) or
           (not ParseHex(Copy(Tok, Colon + 1, 8), Attr)) then
        begin
          SurfApply := False;
          Break;
        end;
        GridPut(S.Grid, B + I, A, Ch, Attr);
      end;
    end;
  end
  else if Cmd = 'T' then
  begin
    S.Title := Utf8SafeTruncate(Copy(Line, P, Length(Line)), 127);
    SurfApply := True;
  end
  else if Cmd = 'P' then
  begin
    if ParseInt(NextToken(Line, P), A) and ParseInt(NextToken(Line, P), B) and
       ParseInt(NextToken(Line, P), C) then
    begin
      S.CurX := A;
      S.CurY := B;
      S.CurVisible := C <> 0;
      SurfApply := True;
    end;
  end
  else if Cmd = 'MB' then
  begin
    FillChar(S.Menu, SizeOf(S.Menu), 0);
    S.MenuReady := False;
    SurfApply := True;
  end
  else if Cmd = 'MT' then
  begin
    if ParseInt(NextToken(Line, P), A) and (A >= 0) and (A < MenuTitles) then
    begin
      S.Menu.MenuName[A] := Copy(Line, P, Length(Line));
      SurfApply := True;
    end;
  end
  else if Cmd = 'MI' then
  begin
    if ParseInt(NextToken(Line, P), A) and (A >= 0) and (A < MenuTitles) then
    begin
      Tok := NextToken(Line, P);
      Rest := Copy(Line, P, Length(Line));
      J := Pos(#9, Rest);
      if J > 0 then
      begin
        Hint := Copy(Rest, 1, J - 1);
        Text := Copy(Rest, J + 1, Length(Rest));
        if (Tok = 'x') or (Tok = '-') or (ParseInt(Tok, C) and (C >= 0)) then
          if S.Menu.MenuCount[A] < MenuItemMax then
          begin
            I := S.Menu.MenuCount[A];
            S.Menu.MenuItems[A, I].Text := Text;
            S.Menu.MenuItems[A, I].Hint := Hint;
            if Tok = 'x' then
              S.Menu.MenuItems[A, I].Cmd := MiDisabled
            else if Tok = '-' then
              S.Menu.MenuItems[A, I].Cmd := MiSeparator
            else
              S.Menu.MenuItems[A, I].Cmd := CmdAppBase + C;
            Inc(S.Menu.MenuCount[A]);
            SurfApply := True;
          end;
      end;
    end;
  end
  else if Cmd = 'ME' then
  begin
    S.MenuReady := True;
    SurfApply := True;
  end
  else if Cmd = 'F' then
  begin
    S.Dirty := True;
    SurfApply := True;
  end
  else if Cmd = 'Q' then
  begin
    S.CloseRequested := True;
    SurfApply := True;
  end;
  if not SurfApply then
    Inc(S.Errors);
end;

function PhysKey(Key, Mods: LongInt): LongInt;
const
  Rows: array[0..2] of string = ('qwertyuiop', 'asdfghjkl', 'zxcvbnm');
  RowScan: array[0..2] of LongInt = (16, 30, 44);
  PunctScan: array[0..10] of LongInt = (12, 13, 26, 27, 39, 40, 41, 43, 51, 52, 53);
  PunctPlain = '-=[];''`\,./';
  PunctShift = '_+{}:"~|<>?';
var
  Ch, Scan, Shift, I, P: LongInt;
begin
  Ch := 0;
  Scan := 0;
  Shift := 0;
  { Ctrl+Alt+F1..F12 зарезервовані (консолей не перемикаємо): програмі не віддаємо, щоб це не стало F2 "зберегти" }
  if (Mods and 2 <> 0) and (Mods and 4 <> 0) and (Key >= 270) and (Key <= 281) then
    Exit(0);
  { Super це шар системи: те, що вона не забрала, програмі не віддається }
  if Mods and 8 <> 0 then
    Exit(0);
  if Mods and 1 <> 0 then Shift := Shift or 1;
  if Mods and 2 <> 0 then Shift := Shift or 4;
  if Mods and 4 <> 0 then Shift := Shift or 8;
  if (Key >= Ord('a')) and (Key <= Ord('z')) then
  begin
    Ch := Key;
    for I := 0 to 2 do
    begin
      P := Pos(Chr(Key), Rows[I]);
      if P > 0 then
        Scan := RowScan[I] + P - 1;
    end;
    if Mods and 2 <> 0 then
      Ch := Key - 96             { Ctrl+літера: керівний символ }
    else if Mods and 4 <> 0 then
      Ch := 0                    { Alt+літера: лише скан-код }
    else if Mods and 1 <> 0 then
      Ch := Key - 32;
  end
  else if (Key >= Ord('1')) and (Key <= Ord('9')) then
  begin
    Ch := Key;
    Scan := 2 + Key - Ord('1');
    if Mods and 1 <> 0 then Ch := Ord(')!@#$%^&*('[Key - Ord('0') + 1]);
  end
  else if Key = Ord('0') then
  begin
    Ch := Key;
    Scan := 11;
    if Mods and 1 <> 0 then Ch := Ord(')');
  end
  else if (Key >= 300) and (Key <= 310) then
  begin
    Scan := PunctScan[Key - 300];
    if Mods and 1 <> 0 then Ch := Ord(PunctShift[Key - 299])
    else Ch := Ord(PunctPlain[Key - 299]);
    if Mods and 4 <> 0 then Ch := 0;
  end
  else if (Key >= 270) and (Key <= 279) then
    Scan := $3B + Key - 270       { F1..F10 }
  else if Key = 280 then Scan := $57
  else if Key = 281 then Scan := $58
  else
    case Key of
      8: begin Ch := 8; Scan := $0E; end;
      9: begin Ch := 9; Scan := $0F; end;
      13: begin Ch := 13; Scan := $1C; end;
      27: begin Ch := 27; Scan := $01; end;
      32: begin Ch := 32; Scan := $39; end;
      256: Scan := $4B;
      257: Scan := $4D;
      258: Scan := $48;
      259: Scan := $50;
      260: Scan := $47;     { Home }
      261: Scan := $4F;     { End }
      262: Scan := $49;     { PgUp }
      263: Scan := $51;     { PgDn }
      264: Scan := $53;     { Del }
      265: Scan := $52;     { Ins }
    else
      Exit(0);
    end;
  { друкований символ береться з поточної розкладки (кирилиця це слоти шрифту fp) }
  if (LayoutCur <> LayoutUs) and (Scan <> 0) and (Mods and 6 = 0) then
  begin
    P := FpByteOfText(KeyText(LayoutCur, Key, Mods));
    if P <> 0 then
      Ch := P;
  end;
  PhysKey := (3 shl 24) or (Shift shl 16) or (Scan shl 8) or Ch;
end;

function EvKey(Key: LongInt): string;
begin
  EvKey := 'K ' + IntToStr(Key);
end;

function EvMouse(Col, Row, Buttons: LongInt): string;
begin
  EvMouse := 'X ' + IntToStr(Col) + ' ' + IntToStr(Row) + ' ' + IntToStr(Buttons);
end;

function EvCommand(Cmd: LongInt): string;
begin
  EvCommand := 'C ' + IntToStr(Cmd);
end;

function EvSize(Cols, Rows: LongInt): string;
begin
  EvSize := 'Z ' + IntToStr(Cols) + ' ' + IntToStr(Rows);
end;

function EvClose: string;
begin
  EvClose := 'Q';
end;

function MsgSize(Cols, Rows: LongInt): string;
begin
  MsgSize := 'S ' + IntToStr(Cols) + ' ' + IntToStr(Rows);
end;

function MsgCells(Row, Col: LongInt; const Cells: array of TCell): string;
var
  I: LongInt;
begin
  MsgCells := 'R ' + IntToStr(Row) + ' ' + IntToStr(Col) + ' ' + IntToStr(Length(Cells));
  for I := 0 to High(Cells) do
    MsgCells := MsgCells + ' ' + IntToHex(Cells[I].Ch, 1) + ':' + IntToHex(Cells[I].Attr, 1);
end;

function MsgFlush: string;
begin
  MsgFlush := 'F';
end;

end.
