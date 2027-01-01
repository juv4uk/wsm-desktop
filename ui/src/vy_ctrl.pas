{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Елементи керування (M3, #948): підпис, кнопка, прапорець, поле тексту, список і діалог із
  них. Усе малюється примітивами кадру, тож у великому кадрі лінії тонкі, а літери плавні.
  Керування повністю з клавіатури: Tab і Shift+Tab переходять між елементами, Enter
  натискає кнопку за замовчуванням, Esc скасовує, пропуск перемикає прапорець або
  натискає кнопку, стрілки рухають список і курсор у полі. Миша робить те саме кліком.
  Координати елементів відлічуються від лівого верхнього кута вмісту діалогу.
}
unit vy_ctrl;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_frame, vy_text, vy_events, vy_layout;

const
  CtlMax = 16;
  ListMax = 16;
  ckLabel = 1;
  ckButton = 2;
  ckCheck = 3;
  ckText = 4;
  ckList = 5;
  ListRowH = 10;
  FieldH = 12;
  ButtonH = 12;

type
  TControl = record
    Kind: LongInt;
    X, Y, W, H: LongInt;
    { 127 байтів, а не 63: у UTF-8 кирилична літера займає два байти, і
      колишній бюджет обрізав підпис удвічі раніше ("... - свіж" замість
      "... - свіжий"). }
    Text: string[127];       { підпис; для поля це його значення }
    Checked: Boolean;
    IsDefault: Boolean;      { кнопка за замовчуванням: Enter натискає її }
    Cmd: LongInt;            { кнопка: що повертає натискання }
    Caret: LongInt;          { поле: позиція курсора в байтах }
    Sel, Top: LongInt;       { список: вибраний рядок і перший видимий }
    ItemCount: LongInt;
    { 95 байтів, а не 47: у UTF-8 кирилична літера займає два байти, і
      колишній байтовий бюджет уполовинив би видимий рядок (47 байтів = 23
      літери замість 47). }
    Items: array[0..ListMax - 1] of string[95];
  end;

  TDialog = record
    Count: LongInt;
    Focus: LongInt;          { елемент у фокусі або -1 }
    Result: LongInt;         { команда натиснутої кнопки, -1 якщо ще нічого }
    CancelCmd: LongInt;      { що повертає Esc, -1 якщо Esc нічого не робить }
    Ctl: array[0..CtlMax - 1] of TControl;
  end;
  PDialog = ^TDialog;

procedure DlgInit(var D: TDialog);
function DlgLabel(var D: TDialog; X, Y: LongInt; const Text: string): LongInt;
function DlgButton(var D: TDialog; X, Y, W: LongInt; const Text: string; Cmd: LongInt;
  IsDefault: Boolean): LongInt;
function DlgCheck(var D: TDialog; X, Y: LongInt; const Text: string; Checked: Boolean): LongInt;
function DlgField(var D: TDialog; X, Y, W: LongInt; const Text: string): LongInt;
function DlgList(var D: TDialog; X, Y, W, H: LongInt): LongInt;
procedure DlgListAdd(var D: TDialog; Index: LongInt; const Item: string);

{ OX, OY: де на кадрі лежить початок вмісту діалогу. Active: показувати фокус. }
procedure DlgPaint(var F: TFrame; OX, OY: LongInt; const D: TDialog; Active: Boolean);
{ True, якщо діалог обробив клавішу. }
function DlgKey(var D: TDialog; Key, Mods: LongInt): Boolean;
{ Клік у координатах вмісту діалогу; True, якщо він потрапив в елемент. }
function DlgClick(var D: TDialog; X, Y: LongInt): Boolean;
{ Подвійне клацання (після звичайного клацання, яке вже вибрало рядок): на списку це те саме, що Enter,
  тобто кнопка за замовчуванням. True, якщо щось зроблено. }
function DlgDouble(var D: TDialog; X, Y: LongInt): Boolean;
{ Забирає результат (команду кнопки) і скидає його; -1, якщо нічого не натиснуто. }
function DlgTakeResult(var D: TDialog): LongInt;
{ Значення поля, номер вибраного рядка списку, стан прапорця. }
function DlgFieldText(const D: TDialog; Index: LongInt): string;
function DlgListSel(const D: TDialog; Index: LongInt): LongInt;
function DlgChecked(const D: TDialog; Index: LongInt): Boolean;
function VisibleRows(const C: TControl): LongInt;
{ Повертає видимий UTF-8-фрагмент навколо каретки (зсув каретки - у байтах). }
procedure DlgFieldViewport(const C: TControl; var FirstByte, ByteCount, CaretX: LongInt);

implementation

procedure DlgInit(var D: TDialog);
begin
  FillChar(D, SizeOf(D), 0);
  D.Focus := -1;
  D.Result := -1;
  D.CancelCmd := -1;
end;

{ Не більше Max байтів і не обірваний посеред символу UTF-8 (інакше на екрані "o"). }
function AddCtl(var D: TDialog; Kind, X, Y, W, H: LongInt; const Text: string): LongInt;
begin
  if D.Count >= CtlMax then
    Exit(-1);
  AddCtl := D.Count;
  FillChar(D.Ctl[AddCtl], SizeOf(TControl), 0);
  D.Ctl[AddCtl].Kind := Kind;
  D.Ctl[AddCtl].X := X;
  D.Ctl[AddCtl].Y := Y;
  D.Ctl[AddCtl].W := W;
  D.Ctl[AddCtl].H := H;
  { 127 байтів - стільки ж, скільки в полі Text. Раніше тут стояло 63
    (KOI8-U: 63 літери); у UTF-8 це ті самі ~63 літери, бо кирилиця
    займає два байти. }
  D.Ctl[AddCtl].Text := Utf8SafeTruncate(Text, 127);
  D.Ctl[AddCtl].Cmd := -1;
  Inc(D.Count);
  if (Kind <> ckLabel) and (D.Focus < 0) then
    D.Focus := AddCtl;
end;

function DlgLabel(var D: TDialog; X, Y: LongInt; const Text: string): LongInt;
begin
  DlgLabel := AddCtl(D, ckLabel, X, Y, TextWidthUtf8(Text), 9, Text);
end;

function DlgButton(var D: TDialog; X, Y, W: LongInt; const Text: string; Cmd: LongInt;
  IsDefault: Boolean): LongInt;
begin
  DlgButton := AddCtl(D, ckButton, X, Y, W, ButtonH, Text);
  if DlgButton >= 0 then
  begin
    D.Ctl[DlgButton].Cmd := Cmd;
    D.Ctl[DlgButton].IsDefault := IsDefault;
  end;
end;

function DlgCheck(var D: TDialog; X, Y: LongInt; const Text: string; Checked: Boolean): LongInt;
begin
  DlgCheck := AddCtl(D, ckCheck, X, Y, 10 + TextWidthUtf8(Text), 9, Text);
  if DlgCheck >= 0 then
    D.Ctl[DlgCheck].Checked := Checked;
end;

function DlgField(var D: TDialog; X, Y, W: LongInt; const Text: string): LongInt;
begin
  DlgField := AddCtl(D, ckText, X, Y, W, FieldH, Text);
  if DlgField >= 0 then
    D.Ctl[DlgField].Caret := Length(Text);
end;

function DlgList(var D: TDialog; X, Y, W, H: LongInt): LongInt;
begin
  DlgList := AddCtl(D, ckList, X, Y, W, H, '');
end;

procedure DlgListAdd(var D: TDialog; Index: LongInt; const Item: string);
begin
  if (Index < 0) or (Index >= D.Count) or (D.Ctl[Index].Kind <> ckList) then
    Exit;
  if D.Ctl[Index].ItemCount >= ListMax then
    Exit;
  D.Ctl[Index].Items[D.Ctl[Index].ItemCount] := Item;
  Inc(D.Ctl[Index].ItemCount);
end;

function VisibleRows(const C: TControl): LongInt;
begin
  VisibleRows := (C.H - 2) div ListRowH;
  if VisibleRows < 1 then
    VisibleRows := 1;
end;

{ Обирає видимий UTF-8-фрагмент навколо каретки. Межі отримуємо тим самим
  декодером, що й малювання тексту; жоден багатобайтовий символ не ріжеться. }
procedure DlgFieldViewport(const C: TControl; var FirstByte, ByteCount, CaretX: LongInt);
var
  BytePos: array[0..64] of LongInt;
  P, CharCount, CaretAt, CaretChar, I, StartChar, EndChar, MaxW: LongInt;
begin
  FirstByte := 1;
  ByteCount := 0;
  CaretX := 0;
  MaxW := C.W - 6;
  if MaxW <= 0 then
    Exit;

  BytePos[0] := 1;
  P := 1;
  CharCount := 0;
  while P <= Length(C.Text) do
  begin
    NextCodePoint(C.Text, P);
    Inc(CharCount);
    BytePos[CharCount] := P;
  end;

  CaretAt := C.Caret;
  if CaretAt < 0 then
    CaretAt := 0;
  if CaretAt > Length(C.Text) then
    CaretAt := Length(C.Text);
  CaretChar := 0;
  for I := 1 to CharCount do
  begin
    if BytePos[I] - 1 <= CaretAt then
      CaretChar := I
    else
      Break;
  end;

  { Рухаємо лівий край, доки весь префікс до каретки вміщається. }
  StartChar := CaretChar;
  while StartChar > 0 do
  begin
    if TextWidthUtf8(Copy(C.Text, BytePos[StartChar - 1],
      BytePos[CaretChar] - BytePos[StartChar - 1])) > MaxW then
      Break;
    Dec(StartChar);
  end;

  { Вільне місце заповнюємо символами після каретки. }
  EndChar := CaretChar;
  while EndChar < CharCount do
  begin
    if TextWidthUtf8(Copy(C.Text, BytePos[StartChar],
      BytePos[EndChar + 1] - BytePos[StartChar])) > MaxW then
      Break;
    Inc(EndChar);
  end;

  FirstByte := BytePos[StartChar];
  ByteCount := BytePos[EndChar] - FirstByte;
  CaretX := TextWidthUtf8(Copy(C.Text, FirstByte, BytePos[CaretChar] - FirstByte));
end;

{ ---- малювання ---- }

procedure PaintButton(var F: TFrame; OX, OY: LongInt; const C: TControl; Focused: Boolean);
var
  X, Y, TX: LongInt;
begin
  X := OX + C.X;
  Y := OY + C.Y;
  FillRect(F, X, Y, X + C.W, Y + C.H, PatWhite);
  FrameRect(F, X, Y, X + C.W, Y + C.H, True);
  if C.IsDefault then
    FrameRect(F, X - 1, Y - 1, X + C.W + 1, Y + C.H + 1, True);
  TX := X + (C.W - TextWidthUtf8(C.Text)) div 2;
  if Focused then
  begin
    FillRect(F, X + 1, Y + 1, X + C.W - 1, Y + C.H - 1, PatBlack);
    DrawTextUtf8(F, TX, Y + 2, C.Text, False);
  end
  else
    DrawTextUtf8(F, TX, Y + 2, C.Text, True);
end;

procedure PaintCheck(var F: TFrame; OX, OY: LongInt; const C: TControl; Focused: Boolean);
var
  X, Y: LongInt;
begin
  X := OX + C.X;
  Y := OY + C.Y;
  FrameRect(F, X, Y + 1, X + 7, Y + 8, True);
  if C.Checked then
  begin
    LineF(F, X + 1, Y + 2, X + 5, Y + 6, True);
    LineF(F, X + 5, Y + 2, X + 1, Y + 6, True);
  end;
  DrawTextUtf8(F, X + 10, Y, C.Text, True);
  if Focused then
    HLine(F, X + 10, X + 10 + TextWidthUtf8(C.Text), Y + 8, True);
end;

procedure PaintField(var F: TFrame; OX, OY: LongInt; const C: TControl; Focused: Boolean);
var
  X, Y, CX, FirstByte, ByteCount, CaretX: LongInt;
begin
  X := OX + C.X;
  Y := OY + C.Y;
  FillRect(F, X, Y, X + C.W, Y + C.H, PatWhite);
  FrameRect(F, X, Y, X + C.W, Y + C.H, True);
  if Focused then
    FrameRect(F, X - 1, Y - 1, X + C.W + 1, Y + C.H + 1, True);
  DlgFieldViewport(C, FirstByte, ByteCount, CaretX);
  if ByteCount > 0 then
    DrawTextUtf8(F, X + 3, Y + 2, Copy(C.Text, FirstByte, ByteCount), True);
  if Focused then
  begin
    CX := X + 3 + CaretX;
    if CX > X + C.W - 3 then
      CX := X + C.W - 3;
    VLine(F, CX, Y + 2, Y + C.H - 2, True);
  end;
end;

procedure PaintList(var F: TFrame; OX, OY: LongInt; const C: TControl; Focused: Boolean);
var
  X, Y, I, Rows, RowY: LongInt;
begin
  X := OX + C.X;
  Y := OY + C.Y;
  FillRect(F, X, Y, X + C.W, Y + C.H, PatWhite);
  FrameRect(F, X, Y, X + C.W, Y + C.H, True);
  if Focused then
    FrameRect(F, X - 1, Y - 1, X + C.W + 1, Y + C.H + 1, True);
  Rows := VisibleRows(C);
  for I := 0 to Rows - 1 do
  begin
    if C.Top + I >= C.ItemCount then
      Break;
    RowY := Y + 1 + I * ListRowH;
    if C.Top + I = C.Sel then
    begin
      if Focused then
      begin
        FillRect(F, X + 1, RowY, X + C.W - 1, RowY + ListRowH, PatBlack);
        DrawTextUtf8(F, X + 3, RowY + 1, FitTextUtf8(C.Items[C.Top + I], C.W - 6), False);
      end
      else
      begin
        FrameRect(F, X + 1, RowY, X + C.W - 1, RowY + ListRowH, True);
        DrawTextUtf8(F, X + 3, RowY + 1, FitTextUtf8(C.Items[C.Top + I], C.W - 6), True);
      end;
    end
    else
      DrawTextUtf8(F, X + 3, RowY + 1, FitTextUtf8(C.Items[C.Top + I], C.W - 6), True);
  end;
end;

procedure DlgPaint(var F: TFrame; OX, OY: LongInt; const D: TDialog; Active: Boolean);
var
  I: LongInt;
begin
  for I := 0 to D.Count - 1 do
    case D.Ctl[I].Kind of
      ckLabel: DrawTextUtf8(F, OX + D.Ctl[I].X, OY + D.Ctl[I].Y, D.Ctl[I].Text, True);
      ckButton: PaintButton(F, OX, OY, D.Ctl[I], Active and (D.Focus = I));
      ckCheck: PaintCheck(F, OX, OY, D.Ctl[I], Active and (D.Focus = I));
      ckText: PaintField(F, OX, OY, D.Ctl[I], Active and (D.Focus = I));
      ckList: PaintList(F, OX, OY, D.Ctl[I], Active and (D.Focus = I));
    end;
end;

{ ---- керування ---- }

procedure MoveFocus(var D: TDialog; Dir: LongInt);
var
  I, N: LongInt;
begin
  if D.Count = 0 then
    Exit;
  I := D.Focus;
  if I < 0 then
    I := 0;
  for N := 1 to D.Count do
  begin
    I := (I + Dir + D.Count) mod D.Count;
    if D.Ctl[I].Kind <> ckLabel then
    begin
      D.Focus := I;
      Exit;
    end;
  end;
end;

procedure ListSelect(var C: TControl; NewSel: LongInt);
var
  Rows: LongInt;
begin
  if C.ItemCount = 0 then
    Exit;
  if NewSel < 0 then NewSel := 0;
  if NewSel >= C.ItemCount then NewSel := C.ItemCount - 1;
  C.Sel := NewSel;
  Rows := VisibleRows(C);
  if C.Sel < C.Top then C.Top := C.Sel;
  if C.Sel >= C.Top + Rows then C.Top := C.Sel - Rows + 1;
end;

{ Символ клавіші для поля: літери, цифри, пропуск, розділові знаки. #0, якщо не друкується. }

function FieldKey(var C: TControl; Key, Mods: LongInt): Boolean;
var
  T: string;
  P: LongInt;
begin
  FieldKey := True;
  T := KeyText(LayoutCur, Key, Mods);
  if T <> '' then
  begin
    if Length(C.Text) + Length(T) <= 60 then
    begin
      { Було Insert(T, C.Text, C.Caret + 1): те саме, але без вбудованої
        Insert, якої Кісточка ще не знає (стіна самозбірки, #2204). }
      C.Text := Copy(C.Text, 1, C.Caret) + T +
        Copy(C.Text, C.Caret + 1, Length(C.Text));
      Inc(C.Caret, Length(T));
    end;
    Exit;
  end;
  case Key of
    kBackspace:
      if C.Caret > 0 then
      begin
        P := C.Caret;
        { українська літера це два байти: видаляємо всю }
        while (P > 1) and ((Ord(C.Text[P]) and $C0) = $80) do
          Dec(P);
        { Було Delete(C.Text, P, C.Caret - P + 1): те саме, але без вбудованої
          Delete над ShortString, якої Кісточка ще не знає (#2204). }
        C.Text := Copy(C.Text, 1, P - 1) +
          Copy(C.Text, C.Caret + 1, Length(C.Text));
        C.Caret := P - 1;
      end;
    kLeft:
      if C.Caret > 0 then
      begin
        Dec(C.Caret);
        while (C.Caret > 0) and ((Ord(C.Text[C.Caret + 1]) and $C0) = $80) do
          Dec(C.Caret);
      end;
    kRight:
      if C.Caret < Length(C.Text) then
      begin
        Inc(C.Caret);
        while (C.Caret < Length(C.Text)) and ((Ord(C.Text[C.Caret + 1]) and $C0) = $80) do
          Inc(C.Caret);
      end;
  else
    FieldKey := False;
  end;
end;

function DefaultButton(const D: TDialog): LongInt;
var
  I: LongInt;
begin
  DefaultButton := -1;
  for I := 0 to D.Count - 1 do
    if (D.Ctl[I].Kind = ckButton) and D.Ctl[I].IsDefault then
      Exit(I);
end;

function DlgKey(var D: TDialog; Key, Mods: LongInt): Boolean;
var
  I: LongInt;
begin
  DlgKey := True;
  if D.Count = 0 then
    Exit(False);
  if Key = kTab then
  begin
    if (Mods and modShift) <> 0 then
      MoveFocus(D, -1)
    else
      MoveFocus(D, 1);
    Exit;
  end;
  if (Mods and (modCtrl or modAlt)) <> 0 then
    Exit(False);
  if Key = kEsc then
  begin
    if D.CancelCmd >= 0 then
      D.Result := D.CancelCmd;
    Exit(D.CancelCmd >= 0);
  end;
  if D.Focus >= 0 then
    case D.Ctl[D.Focus].Kind of
      ckButton:
        if (Key = kEnter) or (Key = kSpace) then
        begin
          D.Result := D.Ctl[D.Focus].Cmd;
          Exit;
        end;
      ckCheck:
        if Key = kSpace then
        begin
          D.Ctl[D.Focus].Checked := not D.Ctl[D.Focus].Checked;
          Exit;
        end;
      ckText:
        if FieldKey(D.Ctl[D.Focus], Key, Mods) then
          Exit;
      ckList:
        case Key of
          kUp:
            begin
              ListSelect(D.Ctl[D.Focus], D.Ctl[D.Focus].Sel - 1);
              Exit;
            end;
          kDown:
            begin
              ListSelect(D.Ctl[D.Focus], D.Ctl[D.Focus].Sel + 1);
              Exit;
            end;
        end;
    end;
  if Key = kEnter then
  begin
    I := DefaultButton(D);
    if I >= 0 then
    begin
      D.Result := D.Ctl[I].Cmd;
      Exit;
    end;
  end;
  DlgKey := False;
end;

function DlgClick(var D: TDialog; X, Y: LongInt): Boolean;
var
  I, Row: LongInt;
begin
  DlgClick := False;
  for I := D.Count - 1 downto 0 do
  begin
    if D.Ctl[I].Kind = ckLabel then
      Continue;
    if (X < D.Ctl[I].X) or (X >= D.Ctl[I].X + D.Ctl[I].W) or
       (Y < D.Ctl[I].Y) or (Y >= D.Ctl[I].Y + D.Ctl[I].H) then
      Continue;
    D.Focus := I;
    case D.Ctl[I].Kind of
      ckButton: D.Result := D.Ctl[I].Cmd;
      ckCheck: D.Ctl[I].Checked := not D.Ctl[I].Checked;
      ckText: D.Ctl[I].Caret := Length(D.Ctl[I].Text);
      ckList:
        begin
          Row := D.Ctl[I].Top + (Y - D.Ctl[I].Y - 1) div ListRowH;
          if (Row >= 0) and (Row < D.Ctl[I].ItemCount) then
            ListSelect(D.Ctl[I], Row);
        end;
    end;
    Exit(True);
  end;
end;

function DlgDouble(var D: TDialog; X, Y: LongInt): Boolean;
var
  I, B: LongInt;
begin
  DlgDouble := False;
  for I := D.Count - 1 downto 0 do
  begin
    if D.Ctl[I].Kind <> ckList then
      Continue;
    if (X < D.Ctl[I].X) or (X >= D.Ctl[I].X + D.Ctl[I].W) or
       (Y < D.Ctl[I].Y) or (Y >= D.Ctl[I].Y + D.Ctl[I].H) then
      Continue;
    B := DefaultButton(D);
    if B >= 0 then
    begin
      D.Result := D.Ctl[B].Cmd;
      DlgDouble := True;
    end;
    Exit;
  end;
end;

function DlgTakeResult(var D: TDialog): LongInt;
begin
  DlgTakeResult := D.Result;
  D.Result := -1;
end;

function DlgFieldText(const D: TDialog; Index: LongInt): string;
begin
  DlgFieldText := '';
  if (Index >= 0) and (Index < D.Count) and (D.Ctl[Index].Kind = ckText) then
    DlgFieldText := D.Ctl[Index].Text;
end;

function DlgListSel(const D: TDialog; Index: LongInt): LongInt;
begin
  DlgListSel := -1;
  if (Index >= 0) and (Index < D.Count) and (D.Ctl[Index].Kind = ckList) then
    DlgListSel := D.Ctl[Index].Sel;
end;

function DlgChecked(const D: TDialog; Index: LongInt): Boolean;
begin
  DlgChecked := (Index >= 0) and (Index < D.Count) and (D.Ctl[Index].Kind = ckCheck) and
    D.Ctl[Index].Checked;
end;

end.
