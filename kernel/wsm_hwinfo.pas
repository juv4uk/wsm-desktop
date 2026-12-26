{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Залізо, на якому завантажилась ~Вишня~, словами для вікна ~Залізо~.

  Чиста логіка без заліза: запис із фактами й рядки з нього. Факти пише wsm.hwreport
  (CPUID, карта пам'яті, PCI), читає vy_wm через хук шару ОС (OsSetHardwareHook).

  Рядки не обіцяють більше, ніж відомо: ~є драйвер~ означає лише, що драйвер такого
  пристрою є в ядрі, а не що він зараз працює. Невідомий виробник лишається числом.
}
unit wsm_hwinfo;

{$mode fpc}{$H+}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm_smbios;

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
    Smbios: TWsmSmbios;              { плата, BIOS і модулі; порожньо, якщо нема }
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

{ Виробник модуля пам'яті: SMBIOS часто дає лише код JEDEC (~859B~). Відомі коди стають
  назвою, решта лишається як є. }
function WsmHwMemoryMaker(const Maker: string): string;

{ Рядок номер Index (з нуля). False за кінцем переліку. }
function WsmHwInfoLine(const Info: TWsmHwInfo; Index: LongInt; var Line: string): Boolean;

{ Те саме для знімка WsmHwInfo: сигнатура хука шару ОС. }
function WsmHwLine(Index: LongInt; var Line: string): Boolean;

implementation

function Dec_(V: QWord): string;
begin
  Dec_ := '';
  repeat
    Dec_ := Chr(Ord('0') + V mod 10) + Dec_;
    V := V div 10;
  until V = 0;
end;

function HexDigits(V: LongWord; Digits: LongInt): string;
const
  Hex = '0123456789abcdef';
var
  I: LongInt;
begin
  HexDigits := '';
  for I := Digits - 1 downto 0 do
    HexDigits := HexDigits + Hex[((V shr (I * 4)) and 15) + 1];
end;

function WsmHwBrandText(const Regs: array of LongWord): string;
var
  I, K: LongInt;
  Ch: Byte;
  Space: Boolean;
begin
  WsmHwBrandText := '';
  Space := False;
  for I := 0 to High(Regs) do
    for K := 0 to 3 do
    begin
      Ch := Byte(Regs[I] shr (8 * K));
      if Ch = 0 then
        Exit;
      if Ch = 32 then
      begin
        Space := WsmHwBrandText <> '';
        Continue;
      end;
      if (Ch < 32) or (Ch > 126) then
        Continue;
      if Space then
        WsmHwBrandText := WsmHwBrandText + ' ';
      Space := False;
      WsmHwBrandText := WsmHwBrandText + Chr(Ch);
    end;
end;

function WsmHwPciKind(ClassCode, SubClass, ProgIf: Byte): string;
begin
  WsmHwPciKind := 'пристрій';
  case ClassCode of
    $01:
      case SubClass of
        $01: WsmHwPciKind := 'диски IDE';
        $06: WsmHwPciKind := 'диски SATA';
        $08: WsmHwPciKind := 'диск NVMe';
        $04: WsmHwPciKind := 'RAID';
      else
        WsmHwPciKind := 'диски';
      end;
    $02: WsmHwPciKind := 'мережа';
    $03: WsmHwPciKind := 'відео';
    $04:
      case SubClass of
        $01, $03: WsmHwPciKind := 'звук';
      else
        WsmHwPciKind := 'мультимедіа';
      end;
    $05: WsmHwPciKind := 'пам''ять';
    $06:
      case SubClass of
        $00: WsmHwPciKind := 'міст процесора';
        $01: WsmHwPciKind := 'міст ISA';
        $04: WsmHwPciKind := 'міст PCI';
      else
        WsmHwPciKind := 'міст';
      end;
    $07: WsmHwPciKind := 'зв''язок';
    $08: WsmHwPciKind := 'системний вузол';
    $09: WsmHwPciKind := 'ввід';
    $0C:
      case SubClass of
        $03:
          case ProgIf of
            $30: WsmHwPciKind := 'USB 3';
            $20: WsmHwPciKind := 'USB 2';
          else
            WsmHwPciKind := 'USB';
          end;
        $05: WsmHwPciKind := 'SMBus';
      else
        WsmHwPciKind := 'послідовна шина';
      end;
    $0D: WsmHwPciKind := 'бездротовий зв''язок';
    $10: WsmHwPciKind := 'шифрування';
    $11: WsmHwPciKind := 'збір даних';
  end;
end;

function WsmHwPciVendor(Vendor: Word): string;
begin
  case Vendor of
    $8086: WsmHwPciVendor := 'Intel';
    $1022, $1002: WsmHwPciVendor := 'AMD';
    $10DE: WsmHwPciVendor := 'NVIDIA';
    $10EC: WsmHwPciVendor := 'Realtek';
    $14E4: WsmHwPciVendor := 'Broadcom';
    $168C: WsmHwPciVendor := 'Atheros';
    $1969: WsmHwPciVendor := 'Atheros';
    $1B21: WsmHwPciVendor := 'ASMedia';
    $1B4B: WsmHwPciVendor := 'Marvell';
    $1106: WsmHwPciVendor := 'VIA';
    $144D: WsmHwPciVendor := 'Samsung';
    $15B7: WsmHwPciVendor := 'SanDisk';
    $1987: WsmHwPciVendor := 'Phison';
    $2646: WsmHwPciVendor := 'Kingston';
    $1AF4, $1B36: WsmHwPciVendor := 'QEMU';
    $1234: WsmHwPciVendor := 'QEMU';
    $15AD: WsmHwPciVendor := 'VMware';
    $80EE: WsmHwPciVendor := 'VirtualBox';
  else
    WsmHwPciVendor := '';
  end;
end;

function WsmHwPciSupport(const Dev: TWsmHwPci): string;
begin
  WsmHwPciSupport := 'без драйвера';
  if Dev.ClassCode = $06 then
  begin
    WsmHwPciSupport := '';
    Exit;
  end;
  if Dev.ClassCode = $03 then
  begin
    WsmHwPciSupport := 'екран від прошивки';
    Exit;
  end;
  if (Dev.ClassCode = $0C) and (Dev.SubClass = $03) and (Dev.ProgIf = $30) then
  begin
    WsmHwPciSupport := 'є драйвер';
    Exit;
  end;
  if (Dev.ClassCode = $01) and (Dev.SubClass = $06) and (Dev.ProgIf = $01) then
  begin
    WsmHwPciSupport := 'є драйвер';
    Exit;
  end;
  if (Dev.ClassCode = $01) and (Dev.SubClass = $08) and (Dev.ProgIf = $02) then
  begin
    WsmHwPciSupport := 'є драйвер';
    Exit;
  end;
  if (Dev.Vendor = $1AF4) and ((Dev.Device = $1001) or (Dev.Device = $1042)) then
  begin
    WsmHwPciSupport := 'є драйвер';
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
  PciLine := HexDigits(Dev.Bus, 2) + ':' + HexDigits(Dev.Dev, 2) + '.' + HexDigits(Dev.Func, 1) +
    ' ' + WsmHwPciKind(Dev.ClassCode, Dev.SubClass, Dev.ProgIf) + ': ' + Name + ' ' +
    HexDigits(Dev.Device, 4);
  Support := WsmHwPciSupport(Dev);
  if Support <> '' then
    PciLine := PciLine + ', ' + Support;
end;

function WsmHwMemoryMaker(const Maker: string): string;
begin
  { Низкою умов: ~case~ по рядку Кісточка ще не компілює. }
  WsmHwMemoryMaker := Maker;
  if Maker = '80CE' then WsmHwMemoryMaker := 'Samsung';
  if Maker = '80AD' then WsmHwMemoryMaker := 'SK hynix';
  if Maker = '802C' then WsmHwMemoryMaker := 'Micron';
  if Maker = '859B' then WsmHwMemoryMaker := 'Crucial';
  if Maker = '0198' then WsmHwMemoryMaker := 'Kingston';
  if Maker = '029E' then WsmHwMemoryMaker := 'Corsair';
  if Maker = '04CB' then WsmHwMemoryMaker := 'A-DATA';
  if Maker = '04CD' then WsmHwMemoryMaker := 'G.Skill';
  if Maker = '04EF' then WsmHwMemoryMaker := 'TeamGroup';
end;

{ Дві непорожні частини через пробіл. }
function Joined(const A, B: string): string;
begin
  if A = '' then
    Joined := B
  else if B = '' then
    Joined := A
  else
    Joined := A + ' ' + B;
end;

{ Дату BIOS SMBIOS пише як ~місяць/день/рік~. }
function BiosDay(const S: string): string;
begin
  if (Length(S) = 10) and (S[3] = '/') and (S[6] = '/') then
    BiosDay := Copy(S, 4, 2) + '.' + Copy(S, 1, 2) + '.' + Copy(S, 7, 4)
  else
    BiosDay := S;
end;

function ModuleLine(const M: TWsmSmbiosModule): string;
var
  Kind: string;
begin
  ModuleLine := M.Slot;
  if ModuleLine = '' then
    ModuleLine := 'модуль';
  ModuleLine := ModuleLine + ':';
  if M.SizeMiB = 0 then
    ModuleLine := ModuleLine + ' розмір невідомий'
  else if M.SizeMiB mod 1024 = 0 then
    ModuleLine := ModuleLine + ' ' + Dec_(M.SizeMiB shr 10) + ' ГіБ'
  else
    ModuleLine := ModuleLine + ' ' + Dec_(M.SizeMiB) + ' МіБ';
  Kind := WsmSmbiosMemoryKind(M.Kind);
  if Kind <> '' then
    ModuleLine := ModuleLine + ' ' + Kind;
  if M.SpeedMT > 0 then
    ModuleLine := ModuleLine + ' ' + Dec_(M.SpeedMT) + ' МТ/с';
end;

function WsmHwInfoLine(const Info: TWsmHwInfo; Index: LongInt; var Line: string): Boolean;
var
  Name, Maker, Day: string;
  N, I: LongInt;

  { Чи наступний рядок переліку той, якого просять. }
  function Take: Boolean;
  begin
    Take := N = Index;
    Inc(N);
  end;

begin
  Line := '';
  WsmHwInfoLine := False;
  if (not Info.Known) or (Index < 0) then
    Exit;
  WsmHwInfoLine := True;
  N := 0;
  if Take then
  begin
    Name := Info.Brand;
    if Name = '' then
      Name := Info.Vendor;
    Line := 'Процесор: ' + Name;
    Exit;
  end;
  if Take then
  begin
    if Info.Level = 0 then
      Line := 'нижче x86-64-v1'
    else
      Line := 'x86-64-v' + Dec_(Info.Level);
    if Info.Threads > 0 then
      Line := Line + ', потоків ' + Dec_(Info.Threads);
    Line := Line + ', родина ' + Dec_(Info.Family) + ', модель ' + Dec_(Info.Model);
    Exit;
  end;
  { Плата; а як прошивка назвала лише весь комп'ютер, то його. }
  Name := Joined(Info.Smbios.BoardMaker, Info.Smbios.BoardProduct);
  if Name <> '' then
  begin
    if Take then
    begin
      Line := 'Плата: ' + Name;
      Exit;
    end;
  end
  else
  begin
    Name := Joined(Info.Smbios.SystemMaker, Info.Smbios.SystemProduct);
    if (Name <> '') and Take then
    begin
      Line := 'Комп''ютер: ' + Name;
      Exit;
    end;
  end;
  Name := Joined(Info.Smbios.BiosVendor, Info.Smbios.BiosVersion);
  if (Name <> '') and Take then
  begin
    Line := 'BIOS: ' + Name;
    Day := BiosDay(Info.Smbios.BiosDate);
    if Day <> '' then
      Line := Line + ', ' + Day;
    Exit;
  end;
  if Take then
  begin
    if Info.MemKiB = 0 then
      Line := 'Пам''ять: невідомо'
    else
      Line := 'Пам''ять: ' + Dec_(Info.MemKiB shr 10) + ' МіБ придатної';
    Exit;
  end;
  if Info.Smbios.Slots > 0 then
  begin
    if Take then
    begin
      Line := 'Модулів пам''яті: ' + Dec_(Info.Smbios.ModuleCount) + ', гнізд ' + Dec_(Info.Smbios.Slots);
      Exit;
    end;
    for I := 0 to Info.Smbios.ModuleCount - 1 do
    begin
      if Take then
      begin
        Line := ModuleLine(Info.Smbios.Modules[I]);
        Exit;
      end;
      Maker := WsmHwMemoryMaker(Info.Smbios.Modules[I].Maker);
      Name := Joined(Maker, Info.Smbios.Modules[I].Part);
      if (Name <> '') and Take then
      begin
        Line := '  ' + Name;
        Exit;
      end;
    end;
  end;
  if Take then
  begin
    if Info.ScreenWidth = 0 then
      Line := 'Екран: невідомо'
    else
      Line := 'Екран: ' + Dec_(Info.ScreenWidth) + 'x' + Dec_(Info.ScreenHeight);
    Exit;
  end;
  if Take then
  begin
    Line := 'Пристроїв PCI: ' + Dec_(Info.PciTotal);
    if Info.PciTotal > Info.PciStored then
      Line := Line + ', показано ' + Dec_(Info.PciStored);
    Exit;
  end;
  I := Index - N;
  WsmHwInfoLine := I < Info.PciStored;
  if WsmHwInfoLine then
    Line := PciLine(Info.Pci[I]);
end;

function WsmHwLine(Index: LongInt; var Line: string): Boolean;
begin
  WsmHwLine := WsmHwInfoLine(WsmHwInfo, Index, Line);
end;

end.
