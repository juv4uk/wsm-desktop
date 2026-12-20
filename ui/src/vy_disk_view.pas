{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  В╕кно "Диски": стан ╕ текст перегляду сектора. Лог╕ка окремо в╕д в╕кна (ADR 0035): в╕кно
  (vy_diski) лише виклика╓ ц╕ д╕╖ й малю╓ рядки, самотест виклика╓ те саме.

  Що показу╓: вибраний диск, номер сектора, половину сектора (256 байт╕в, 16 рядк╕в по 16 байт╕в)
  у ш╕стнадцятковому вигляд╕ й символами ASCII. Лише читання: через OsDiskRead, який поверта╓
  дан╕, що ╖х дало ядро (K6), або код причини, чому даних нема. Н╕чого не вигаду╓: без диск╕в
  каже, чому ╖х нема, а зб╕й читання показу╓ кодом, а не старими байтами.
}
unit vy_disk_view;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  vy_os_types;

const
  DiskViewCols = 72;
  DiskViewRows = 21;
  DiskViewFirstByteRow = 4;   { перший рядок байт╕в }
  DiskViewByteRows = 16;
  DiskViewInputMax = 18;      { цифр номера сектора: менше за межу QWord }

{ Початковий стан: перший диск, сектор 0, перша половина. Чита╓ диск. }
procedure DiskViewReset;
{ Чита╓ сектор знову (кнопка "Оновити"). }
procedure DiskViewReload;
procedure DiskViewNextDisk;
{ Зсув на Delta сектор╕в, без виходу за меж╕ диска. }
procedure DiskViewMoveSector(Delta: Int64);
procedure DiskViewFirst;
procedure DiskViewLast;
{ Перейти до сектора; поза межами диска лиша╓ поточний ╕ показу╓ помилку. }
procedure DiskViewGoto(Lba: QWord);
{ Друга половина, якщо була перша, ╕ навпаки. }
procedure DiskViewToggleHalf;
{ Рядок вниз: перша половина, дал╕ друга, дал╕ перша половина наступного сектора. Угору навпаки. }
procedure DiskViewStepDown;
procedure DiskViewStepUp;
{ Введення номера сектора цифрами. }
procedure DiskViewDigit(Digit: LongInt);
procedure DiskViewBackspace;
procedure DiskViewClearInput;
procedure DiskViewEnter;

function DiskViewHasDisk: Boolean;
function DiskViewDiskIndex: LongInt;
function DiskViewSectorNumber: QWord;
function DiskViewHalfIndex: LongInt;
function DiskViewStatus: LongInt;
function DiskViewIsFirst: Boolean;
function DiskViewIsLast: Boolean;
{ Зв╕ря╓ стан з наявними дисками й за потреби чита╓ сектор; виклика╓ться перед малюванням. }
procedure DiskViewRefresh;
{ Рядок в╕кна Row (0..DiskViewRows - 1), до DiskViewCols кл╕тинок. }
function DiskViewLine(Row: LongInt): string;

implementation

uses
  vy_os;

var
  Disk: LongInt = 0;
  Lba: QWord = 0;
  Half: LongInt = 0;
  Sector: TOsSector;
  Loaded: Boolean = False;
  LoadedCount: LongInt = -1;   { ск╕льки диск╕в було, коли сектор читали }
  Status: LongInt = OsDiskOk;
  Notice: LongInt = OsDiskOk;   { разова прим╕тка (сектор за межами), не зб╕й читання }
  Input: string[DiskViewInputMax] = '';

{ Обмежений рядок для коротких числових п╕дпис╕в. ╤менований тип -
  бо FPC не дозволя╓ string[N] безпосередньо в тип╕ повернення. }
type
  TDiskNum = string[31];


function U64(V: QWord): TDiskNum;
var
  S: TDiskNum;
  D: LongInt;
begin
  if V = 0 then
    Exit('0');
  S := '';
  while V > 0 do
  begin
    D := LongInt(V mod 10);
    S := Chr(Ord('0') + D) + S;
    V := V div 10;
  end;
  Result := S;
end;

function HexDigit(N: LongInt): Char;
begin
  if N < 10 then Result := Chr(Ord('0') + N)
  else Result := Chr(Ord('A') + N - 10);
end;

function Hex(V: LongInt; Digits: LongInt): TDiskNum;
var
  I: LongInt;
begin
  Result := '';
  for I := Digits - 1 downto 0 do
    Result := Result + HexDigit((V shr (4 * I)) and 15);
end;

function Count: LongInt;
begin
  Result := OsDiskCount;
end;

function SectorsOfDisk: QWord;
var
  Name: string;
  N: QWord;
begin
  if OsDiskInfo(Disk, Name, N) then Result := N else Result := 0;
end;

procedure Load;
begin
  Loaded := True;
  LoadedCount := Count;
  FillChar(Sector, SizeOf(Sector), 0);
  Status := OsDiskRead(Disk, Lba, Sector);
end;

procedure Ensure;
begin
  { Диски з'являються п╕сля запуску столу (ядро проходить проби вже пот╕м): наб╕р зм╕нився, значить
    старий стан не годиться. }
  if Loaded and (LoadedCount <> Count) then
  begin
    Disk := 0;
    Lba := 0;
    Half := 0;
    Input := '';
    Loaded := False;
  end;
  if not Loaded then
    Load;
end;

procedure Select(NewDisk: LongInt; NewLba: QWord; NewHalf: LongInt);
begin
  Notice := OsDiskOk;
  Disk := NewDisk;
  Lba := NewLba;
  Half := NewHalf;
  Input := '';
  Load;
end;

procedure DiskViewReset;
begin
  Select(0, 0, 0);
end;

procedure DiskViewReload;
begin
  Load;
end;

function DiskViewHasDisk: Boolean;
begin
  Result := Count > 0;
end;

procedure DiskViewNextDisk;
var
  N: LongInt;
begin
  N := Count;
  if N = 0 then
    Exit;
  Select((Disk + 1) mod N, 0, 0);
end;

function DiskViewIsFirst: Boolean;
begin
  Result := (Lba = 0) and (Half = 0);
end;

function DiskViewIsLast: Boolean;
var
  N: QWord;
begin
  N := SectorsOfDisk;
  Result := (N = 0) or ((Lba = N - 1) and (Half = 1));
end;

procedure DiskViewMoveSector(Delta: Int64);
var
  N: QWord;
  New: QWord;
begin
  N := SectorsOfDisk;
  if N = 0 then
    Exit;
  if Delta >= 0 then
  begin
    if QWord(Delta) >= N - Lba then New := N - 1 else New := Lba + QWord(Delta);
  end
  else
  begin
    if QWord(-Delta) >= Lba then New := 0 else New := Lba - QWord(-Delta);
  end;
  Select(Disk, New, Half);
end;

procedure DiskViewFirst;
begin
  if SectorsOfDisk > 0 then
    Select(Disk, 0, 0);
end;

procedure DiskViewLast;
var
  N: QWord;
begin
  N := SectorsOfDisk;
  if N > 0 then
    Select(Disk, N - 1, 0);
end;

procedure DiskViewGoto(Lba: QWord);
begin
  if Lba >= SectorsOfDisk then
  begin
    { Поточний сектор ╕ його байти лишаються на екран╕, ╓ лише прим╕тка. }
    Notice := OsDiskRange;
    Exit;
  end;
  Select(Disk, Lba, Half);
end;

procedure DiskViewToggleHalf;
begin
  Notice := OsDiskOk;
  Half := 1 - Half;
end;

procedure DiskViewStepDown;
var
  N: QWord;
begin
  Notice := OsDiskOk;
  if Half = 0 then
    Half := 1
  else
  begin
    N := SectorsOfDisk;
    if (N > 0) and (Lba + 1 < N) then
      Select(Disk, Lba + 1, 0);
  end;
end;

procedure DiskViewStepUp;
begin
  Notice := OsDiskOk;
  if Half = 1 then
    Half := 0
  else if Lba > 0 then
    Select(Disk, Lba - 1, 1);
end;

procedure DiskViewDigit(Digit: LongInt);
begin
  Notice := OsDiskOk;
  if (Digit < 0) or (Digit > 9) or (Length(Input) >= DiskViewInputMax) then
    Exit;
  if (Input = '0') then
    Input := '';
  Input := Input + Chr(Ord('0') + Digit);
end;

procedure DiskViewBackspace;
begin
  if Length(Input) > 0 then
    SetLength(Input, Length(Input) - 1);
end;

procedure DiskViewClearInput;
begin
  Input := '';
end;

procedure DiskViewEnter;
var
  I: LongInt;
  V: QWord;
begin
  if Input = '' then
    Exit;
  V := 0;
  for I := 1 to Length(Input) do
    V := V * 10 + QWord(Ord(Input[I]) - Ord('0'));
  Input := '';
  DiskViewGoto(V);
end;

function DiskViewDiskIndex: LongInt;
begin
  Result := Disk;
end;

function DiskViewSectorNumber: QWord;
begin
  Result := Lba;
end;

function DiskViewHalfIndex: LongInt;
begin
  Result := Half;
end;

function DiskViewStatus: LongInt;
begin
  if Status <> OsDiskOk then Result := Status else Result := Notice;
end;

function StatusText(Code: LongInt): string;
begin
  case Code of
    OsDiskOk: Result := '';
    OsDiskNone: Result := 'Такого диска нема';
    OsDiskRange: Result := 'Сектор за межами диска';
    OsDiskFail: Result := 'Диск не прочитався; байт╕в нема';
    OsDiskOff: Result := 'Читання диск╕в у ц╕й зб╕рц╕ недоступне';
  else
    Result := 'Нев╕дома помилка читання';
  end;
end;

function ByteRow(RowIndex: LongInt): string;
var
  Base, I, B: LongInt;
  Ascii: string;
begin
  Base := Half * 256 + RowIndex * 16;
  Result := Hex(Base, 4) + ': ';
  Ascii := '';
  for I := 0 to 15 do
  begin
    B := Sector[Base + I];
    Result := Result + Hex(B, 2) + ' ';
    if (B >= 32) and (B < 127) then Ascii := Ascii + Chr(B) else Ascii := Ascii + '.';
  end;
  Result := Result + '|' + Ascii + '|';
end;

procedure DiskViewRefresh;
begin
  if Count > 0 then
    Ensure;
end;

function DiskViewLine(Row: LongInt): string;
var
  Name: string;
  Sectors: QWord;
begin
  Result := '';
  if (Row < 0) or (Row >= DiskViewRows) then
    Exit;
  if Count = 0 then
  begin
    case Row of
      0: Result := 'Диск╕в для читання нема';
      1: Result := 'Читання да╓ лише ядро у в╕ртуальн╕й машин╕.';
      2: Result := 'На ф╕зичн╕й машин╕ ядро лише огляда╓ рег╕стри:';
      3: Result := 'див. рядки про диски на стор╕нц╕ "Система".';
    end;
    Exit;
  end;
  if Disk >= Count then
    Select(0, 0, 0);
  Ensure;
  OsDiskInfo(Disk, Name, Sectors);
  case Row of
    0: Result := 'Диск ' + U64(Disk + 1) + ' з ' + U64(Count) + ': ' + Name;
    1: Result := 'Сектор ' + U64(Lba) + ' з ' + U64(Sectors) + ', байти ' +
         Hex(Half * 256, 4) + '-' + Hex(Half * 256 + 255, 4);
    2: if Input <> '' then Result := 'Перейти до сектора: ' + Input + '_'
       else Result := 'Цифри й Enter: перейти до сектора';
    3: Result := StatusText(DiskViewStatus);
    DiskViewFirstByteRow..DiskViewFirstByteRow + DiskViewByteRows - 1:
      if Status = OsDiskOk then Result := ByteRow(Row - DiskViewFirstByteRow);
    DiskViewRows - 1: Result := 'Tab: диск  Л╕во/право: сектор  Вгору/вниз: половина  PgUp/PgDn: 16';
  end;
end;

end.
