{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Залізо, на якому завантажилась ~Вишня~, словами для вікна ~Залізо~.

  Чиста логіка без заліза: запис із фактами й рядки з нього. Факти пише wsm.hwreport
  (CPUID, карта пам'яті, PCI), читає vy_wm через хук шару ОС (OsSetHardwareHook).

  Рядки не обіцяють більше, ніж відомо: ~є драйвер~ означає лише, що драйвер такого
  пристрою є в ядрі, а не що він зараз працює. Невідомий виробник лишається числом.
}
unit wsm_hwinfo;

{$mode objfpc}{$H+}{$J-}{$CODEPAGE UTF8}

interface

const
  WsmHwPciMax = 64;
  WsmHwBrandMax = 48;

type
  TWsmHwPci = record
    Bus, Dev, Func: Byte;
    Vendor, Device: Word;
    ClassCode, SubClass, ProgIf: Byte;
  end;

  TWsmHwInfo = record
    Known: Boolean;                  { факти зібрано }
    Brand: string[WsmHwBrandMax];    { назва процесора з CPUID; може бути порожня }
    Vendor: string[12];
    Family, Model: LongWord;
    Level: Byte;                     { x86-64-v1..v4; 0 нижче v1 }
    Threads: LongWord;               { логічні процесори з ACPI; 0 невідомо }
    MemKiB: QWord;                   { придатна пам'ять; 0 невідомо }
    ScreenWidth, ScreenHeight: LongWord;
    PciStored: LongInt;              { скільки записів у Pci }
    PciTotal: LongInt;               { скільки знайдено на шині }
    Pci: array[0..WsmHwPciMax - 1] of TWsmHwPci;
  end;

var
  { Єдиний знімок. До збирання це нулі: Known = False. }
  WsmHwInfo: TWsmHwInfo;

{ Назва процесора з регістрів листів 80000002h..80000004h: по чотири регістри на лист у
  порядку EAX, EBX, ECX, EDX. Зайві пробіли прибрано. }
function WsmHwBrandText(const Regs: array of LongWord): string;

{ Що це за пристрій, за кодом класу PCI. Невідомий клас дає ~пристрій~. }
function WsmHwPciKind(ClassCode, SubClass, ProgIf: Byte): string;

{ Виробник за кодом; порожньо, якщо коду нема в переліку. }
function WsmHwPciVendor(Vendor: Word): string;

{ Що ~Вишня~ вміє з пристроєм; порожньо для службових пристроїв (мости). }
function WsmHwPciSupport(const Dev: TWsmHwPci): string;

{ Рядок номер Index (з нуля). False за кінцем переліку. }
function WsmHwInfoLine(const Info: TWsmHwInfo; Index: LongInt; out Line: string): Boolean;

{ Те саме для знімка WsmHwInfo: сигнатура хука шару ОС. }
function WsmHwLine(Index: LongInt; out Line: string): Boolean;

implementation

const
  HeadLines = 5;

function Dec_(V: QWord): string;
begin
  Result := '';
  repeat
    Result := Chr(Ord('0') + V mod 10) + Result;
    V := V div 10;
  until V = 0;
end;

function HexDigits(V: LongWord; Digits: LongInt): string;
const
  Hex = '0123456789abcdef';
var
  I: LongInt;
begin
  Result := '';
  for I := Digits - 1 downto 0 do
    Result := Result + Hex[((V shr (I * 4)) and 15) + 1];
end;

function WsmHwBrandText(const Regs: array of LongWord): string;
var
  I, K: LongInt;
  Ch: Byte;
  Space: Boolean;
begin
  Result := '';
  Space := False;
  for I := 0 to High(Regs) do
    for K := 0 to 3 do
    begin
      Ch := Byte(Regs[I] shr (8 * K));
      if Ch = 0 then
        Exit;
      if Ch = 32 then
      begin
        Space := Result <> '';
        Continue;
      end;
      if (Ch < 32) or (Ch > 126) then
        Continue;
      if Space then
        Result := Result + ' ';
      Space := False;
      Result := Result + Chr(Ch);
    end;
end;

function WsmHwPciKind(ClassCode, SubClass, ProgIf: Byte): string;
begin
  Result := 'пристрій';
  case ClassCode of
    $01:
      case SubClass of
        $01: Result := 'диски IDE';
        $06: Result := 'диски SATA';
        $08: Result := 'диск NVMe';
        $04: Result := 'RAID';
      else
        Result := 'диски';
      end;
    $02: Result := 'мережа';
    $03: Result := 'відео';
    $04:
      case SubClass of
        $01, $03: Result := 'звук';
      else
        Result := 'мультимедіа';
      end;
    $05: Result := 'пам''ять';
    $06:
      case SubClass of
        $00: Result := 'міст процесора';
        $01: Result := 'міст ISA';
        $04: Result := 'міст PCI';
      else
        Result := 'міст';
      end;
    $07: Result := 'зв''язок';
    $08: Result := 'системний вузол';
    $09: Result := 'ввід';
    $0C:
      case SubClass of
        $03:
          case ProgIf of
            $30: Result := 'USB 3';
            $20: Result := 'USB 2';
          else
            Result := 'USB';
          end;
        $05: Result := 'SMBus';
      else
        Result := 'послідовна шина';
      end;
    $0D: Result := 'бездротовий зв''язок';
    $10: Result := 'шифрування';
    $11: Result := 'збір даних';
  end;
end;

function WsmHwPciVendor(Vendor: Word): string;
begin
  case Vendor of
    $8086: Result := 'Intel';
    $1022, $1002: Result := 'AMD';
    $10DE: Result := 'NVIDIA';
    $10EC: Result := 'Realtek';
    $14E4: Result := 'Broadcom';
    $168C: Result := 'Atheros';
    $1969: Result := 'Atheros';
    $1B21: Result := 'ASMedia';
    $1B4B: Result := 'Marvell';
    $1106: Result := 'VIA';
    $144D: Result := 'Samsung';
    $15B7: Result := 'SanDisk';
    $1987: Result := 'Phison';
    $2646: Result := 'Kingston';
    $1AF4, $1B36: Result := 'QEMU';
    $1234: Result := 'QEMU';
    $15AD: Result := 'VMware';
    $80EE: Result := 'VirtualBox';
  else
    Result := '';
  end;
end;

function WsmHwPciSupport(const Dev: TWsmHwPci): string;
begin
  Result := 'без драйвера';
  if Dev.ClassCode = $06 then
  begin
    Result := '';
    Exit;
  end;
  if Dev.ClassCode = $03 then
  begin
    Result := 'екран від прошивки';
    Exit;
  end;
  if (Dev.ClassCode = $0C) and (Dev.SubClass = $03) and (Dev.ProgIf = $30) then
  begin
    Result := 'є драйвер';
    Exit;
  end;
  if (Dev.ClassCode = $01) and (Dev.SubClass = $06) and (Dev.ProgIf = $01) then
  begin
    Result := 'є драйвер';
    Exit;
  end;
  if (Dev.ClassCode = $01) and (Dev.SubClass = $08) and (Dev.ProgIf = $02) then
  begin
    Result := 'є драйвер';
    Exit;
  end;
  if (Dev.Vendor = $1AF4) and ((Dev.Device = $1001) or (Dev.Device = $1042)) then
  begin
    Result := 'є драйвер';
    Exit;
  end;
end;

function PciLine(const Dev: TWsmHwPci): string;
var
  Name, Support: string;
begin
  Name := WsmHwPciVendor(Dev.Vendor);
  if Name = '' then
    Name := HexDigits(Dev.Vendor, 4);
  Result := HexDigits(Dev.Bus, 2) + ':' + HexDigits(Dev.Dev, 2) + '.' + HexDigits(Dev.Func, 1) +
    ' ' + WsmHwPciKind(Dev.ClassCode, Dev.SubClass, Dev.ProgIf) + ': ' + Name + ' ' +
    HexDigits(Dev.Device, 4);
  Support := WsmHwPciSupport(Dev);
  if Support <> '' then
    Result := Result + ', ' + Support;
end;

function WsmHwInfoLine(const Info: TWsmHwInfo; Index: LongInt; out Line: string): Boolean;
var
  Name: string;
begin
  Line := '';
  Result := False;
  if (not Info.Known) or (Index < 0) or (Index >= HeadLines + Info.PciStored) then
    Exit;
  Result := True;
  case Index of
    0:
      begin
        Name := Info.Brand;
        if Name = '' then
          Name := Info.Vendor;
        Line := 'Процесор: ' + Name;
      end;
    1:
      begin
        if Info.Level = 0 then
          Line := 'нижче x86-64-v1'
        else
          Line := 'x86-64-v' + Dec_(Info.Level);
        if Info.Threads > 0 then
          Line := Line + ', потоків ' + Dec_(Info.Threads);
        Line := Line + ', родина ' + Dec_(Info.Family) + ', модель ' + Dec_(Info.Model);
      end;
    2:
      if Info.MemKiB = 0 then
        Line := 'Пам''ять: невідомо'
      else
        Line := 'Пам''ять: ' + Dec_(Info.MemKiB shr 10) + ' МіБ придатної';
    3:
      if Info.ScreenWidth = 0 then
        Line := 'Екран: невідомо'
      else
        Line := 'Екран: ' + Dec_(Info.ScreenWidth) + 'x' + Dec_(Info.ScreenHeight);
    4:
      begin
        Line := 'Пристроїв PCI: ' + Dec_(Info.PciTotal);
        if Info.PciTotal > Info.PciStored then
          Line := Line + ', показано ' + Dec_(Info.PciStored);
      end;
  else
    Line := PciLine(Info.Pci[Index - HeadLines]);
  end;
end;

function WsmHwLine(Index: LongInt; out Line: string): Boolean;
begin
  Result := WsmHwInfoLine(WsmHwInfo, Index, Line);
end;

end.
