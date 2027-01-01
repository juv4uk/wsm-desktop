{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Вікно "Диски": стан і текст перегляду сектора. Логіка окремо від вікна (ADR 0035): вікно
  (vy_diski) лише викликає ці дії й малює рядки, самотест викликає те саме.

  Що показує: вибраний диск, номер сектора, половину сектора (256 байтів, 16 рядків по 16 байтів)
  у шістнадцятковому вигляді й символами ASCII. Лише читання: через OsDiskRead, який повертає
  дані, що їх дало ядро (K6), або код причини, чому даних нема. Нічого не вигадує: без дисків
  каже, чому їх нема, а збій читання показує кодом, а не старими байтами.
}
unit vy_disk_view;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_os_types;

const
  DiskViewCols = 72;
  DiskViewRows = 21;
  DiskViewFirstByteRow = 4;   { перший рядок байтів }
  DiskViewByteRows = 16;
  DiskViewInputMax = 18;      { цифр номера сектора: менше за межу QWord }

{ Початковий стан: перший диск, сектор 0, перша половина. Читає диск. }
procedure DiskViewReset;
{ Читає сектор знову (кнопка "Оновити"). }
procedure DiskViewReload;
procedure DiskViewNextDisk;
{ Зсув на Delta секторів, без виходу за межі диска. }
procedure DiskViewMoveSector(Delta: Int64);
procedure DiskViewFirst;
procedure DiskViewLast;
{ Перейти до сектора; поза межами диска лишає поточний і показує помилку. }
procedure DiskViewGoto(Lba: QWord);
{ Друга половина, якщо була перша, і навпаки. }
procedure DiskViewToggleHalf;
{ Рядок вниз: перша половина, далі друга, далі перша половина наступного сектора. Угору навпаки. }
procedure DiskViewStepDown;
procedure DiskViewStepUp;
{ Введення номера сектора цифрами. }
procedure DiskViewDigit(Digit: LongInt);
procedure DiskViewBackspace;
procedure DiskViewClearInput;
procedure DiskViewEnter;

function DiskViewHasDisk: Boolean;
{ Чи набирають зараз номер сектора. }
function DiskViewHasInput: Boolean;
function DiskViewDiskIndex: LongInt;
function DiskViewSectorNumber: QWord;
function DiskViewHalfIndex: LongInt;
function DiskViewStatus: LongInt;
function DiskViewIsFirst: Boolean;
function DiskViewIsLast: Boolean;
{ Звіряє стан з наявними дисками й за потреби читає сектор; викликається перед малюванням. }
procedure DiskViewRefresh;
{ Рядок вікна Row (0..DiskViewRows - 1), до DiskViewCols клітинок. }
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
  LoadedCount: LongInt = -1;   { скільки дисків було, коли сектор читали }
  Status: LongInt = OsDiskOk;
  Notice: LongInt = OsDiskOk;   { разова примітка (сектор за межами), не збій читання }
  Input: string[DiskViewInputMax] = '';

{ Обмежений рядок для коротких числових підписів. Іменований тип -
  бо FPC не дозволяє string[N] безпосередньо в типі повернення. }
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
  U64 := S;
end;

function HexDigit(N: LongInt): Char;
begin
  if N < 10 then HexDigit := Chr(Ord('0') + N)
  else HexDigit := Chr(Ord('A') + N - 10);
end;

function Hex(V: LongInt; Digits: LongInt): TDiskNum;
var
  I: LongInt;
begin
  Hex := '';
  for I := Digits - 1 downto 0 do
    Hex := Hex + HexDigit((V shr (4 * I)) and 15);
end;

function Count: LongInt;
begin
  Count := OsDiskCount;
end;

function SectorsOfDisk: QWord;
var
  Name: string;
  N: QWord;
begin
  if OsDiskInfo(Disk, Name, N) then SectorsOfDisk := N else SectorsOfDisk := 0;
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
  { Диски з'являються після запуску столу (ядро проходить проби вже потім): набір змінився, значить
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
  { Повторне читання — це новий запит: разова примітка («сектор за межами»)
    стосувалася попереднього, і тримати її далі означало б показувати відмову
    там, де сектор уже прочитано. }
  Notice := OsDiskOk;
  Load;
end;

function DiskViewHasDisk: Boolean;
begin
  DiskViewHasDisk := Count > 0;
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
  DiskViewIsFirst := (Lba = 0) and (Half = 0);
end;

function DiskViewIsLast: Boolean;
var
  N: QWord;
begin
  N := SectorsOfDisk;
  DiskViewIsLast := (N = 0) or ((Lba = N - 1) and (Half = 1));
end;

procedure DiskViewMoveSector(Delta: Int64);
var
  N: QWord;
  NextLba: QWord;
begin
  N := SectorsOfDisk;
  if N = 0 then
    Exit;
  if Delta >= 0 then
  begin
    if QWord(Delta) >= N - Lba then NextLba := N - 1 else NextLba := Lba + QWord(Delta);
  end
  else
  begin
    if QWord(-Delta) >= Lba then NextLba := 0 else NextLba := Lba - QWord(-Delta);
  end;
  Select(Disk, NextLba, Half);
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
    { Поточний сектор і його байти лишаються на екрані, є лише примітка. }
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

function DiskViewHasInput: Boolean;
begin
  DiskViewHasInput := Input <> '';
end;

function DiskViewDiskIndex: LongInt;
begin
  DiskViewDiskIndex := Disk;
end;

function DiskViewSectorNumber: QWord;
begin
  DiskViewSectorNumber := Lba;
end;

function DiskViewHalfIndex: LongInt;
begin
  DiskViewHalfIndex := Half;
end;

function DiskViewStatus: LongInt;
begin
  { «Сектор за межами диска» — відповідь на щойно зроблений запит, і вона не
    робить жодного читання. Тому вона старша за Status: інакше попередній збій
    читання ховає її під «Диск не прочитався; байтів нема», і людина бачить
    збій там, де вікно насправді відмовило (K6 NVMe, вікно «Диски»). }
  if Notice = OsDiskRange then
    DiskViewStatus := OsDiskRange
  else if Status <> OsDiskOk then
    DiskViewStatus := Status
  else
    DiskViewStatus := Notice;
end;

function StatusText(Code: LongInt): string;
begin
  case Code of
    OsDiskOk: StatusText := '';
    OsDiskNone: StatusText := 'Такого диска нема';
    OsDiskRange: StatusText := 'Сектор за межами диска';
    OsDiskFail: StatusText := 'Диск не прочитався; байтів нема';
    OsDiskOff: StatusText := 'Читання дисків у цій збірці недоступне';
  else
    StatusText := 'Невідома помилка читання';
  end;
end;

function ByteRow(RowIndex: LongInt): string;
var
  Base, I, B: LongInt;
  Ascii: string;
begin
  Base := Half * 256 + RowIndex * 16;
  ByteRow := Hex(Base, 4) + ': ';
  Ascii := '';
  for I := 0 to 15 do
  begin
    B := Sector[Base + I];
    ByteRow := ByteRow + Hex(B, 2) + ' ';
    if (B >= 32) and (B < 127) then Ascii := Ascii + Chr(B) else Ascii := Ascii + '.';
  end;
  ByteRow := ByteRow + '|' + Ascii + '|';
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
  DiskViewLine := '';
  if (Row < 0) or (Row >= DiskViewRows) then
    Exit;
  if Count = 0 then
  begin
    case Row of
      0: DiskViewLine := 'Дисків для читання нема';
      1: DiskViewLine := 'Читання дає лише ядро у віртуальній машині.';
      2: DiskViewLine := 'На фізичній машині ядро лише оглядає регістри:';
      3: DiskViewLine := 'див. рядки про диски на сторінці "Система".';
    end;
    Exit;
  end;
  if Disk >= Count then
    Select(0, 0, 0);
  Ensure;
  OsDiskInfo(Disk, Name, Sectors);
  case Row of
    0: DiskViewLine := 'Диск ' + U64(Disk + 1) + ' з ' + U64(Count) + ': ' + Name;
    1: DiskViewLine := 'Сектор ' + U64(Lba) + ' з ' + U64(Sectors) + ', байти ' +
         Hex(Half * 256, 4) + '-' + Hex(Half * 256 + 255, 4);
    2: if Input <> '' then DiskViewLine := 'Перейти до сектора: ' + Input + '_'
       else DiskViewLine := 'Цифри й Enter: перейти до сектора. Enter без цифр: файли';
    3: DiskViewLine := StatusText(DiskViewStatus);
    DiskViewFirstByteRow..DiskViewFirstByteRow + DiskViewByteRows - 1:
      if Status = OsDiskOk then DiskViewLine := ByteRow(Row - DiskViewFirstByteRow);
    DiskViewRows - 1: DiskViewLine := 'Tab: диск  Ліво/право: сектор  Вгору/вниз: половина  PgUp/PgDn: 16';
  end;
end;

end.
