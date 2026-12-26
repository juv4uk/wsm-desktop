{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Залізо, на якому завантажилась ~Вишня~, словами для вікна ~Залізо~.

  Чиста логіка без заліза: запис із фактами й рядки з нього. Факти пише wsm.hwreport
  (CPUID, карта пам'яті, PCI), читає vy_wm через хук шару ОС (OsSetHardwareHook).

  Рядки не обіцяють більше, ніж відомо: ~є драйвер~ означає лише, що драйвер такого
  пристрою є в ядрі, а не що він зараз працює. Невідомий виробник лишається числом.
}
unit wsm_hwinfo;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$J-}{$CODEPAGE UTF8}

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
function WsmHwInfoLine(const Info: TWsmHwInfo; Index: LongInt; out Line: string): Boolean;

{ Те саме для знімка WsmHwInfo: сигнатура хука шару ОС. }
function WsmHwLine(Index: LongInt; out Line: string): Boolean;

implementation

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

function WsmHwMemoryMaker(const Maker: string): string;
begin
  { Низкою умов: ~case~ по рядку Кісточка ще не компілює. }
  Result := Maker;
  if Maker = '80CE' then Result := 'Samsung';
  if Maker = '80AD' then Result := 'SK hynix';
  if Maker = '802C' then Result := 'Micron';
  if Maker = '859B' then Result := 'Crucial';
  if Maker = '0198' then Result := 'Kingston';
  if Maker = '029E' then Result := 'Corsair';
  if Maker = '04CB' then Result := 'A-DATA';
  if Maker = '04CD' then Result := 'G.Skill';
  if Maker = '04EF' then Result := 'TeamGroup';
end;

{ Дві непорожні частини через пробіл. }
function Joined(const A, B: string): string;
begin
  if A = '' then
    Result := B
  else if B = '' then
    Result := A
  else
    Result := A + ' ' + B;
end;

{ Дату BIOS SMBIOS пише як ~місяць/день/рік~. }
function BiosDay(const S: string): string;
begin
  if (Length(S) = 10) and (S[3] = '/') and (S[6] = '/') then
    Result := Copy(S, 4, 2) + '.' + Copy(S, 1, 2) + '.' + Copy(S, 7, 4)
  else
    Result := S;
end;

function ModuleLine(const M: TWsmSmbiosModule): string;
var
  Kind: string;
begin
  Result := M.Slot;
  if Result = '' then
    Result := 'модуль';
  Result := Result + ':';
  if M.SizeMiB = 0 then
    Result := Result + ' розмір невідомий'
  else if M.SizeMiB mod 1024 = 0 then
    Result := Result + ' ' + Dec_(M.SizeMiB shr 10) + ' ГіБ'
  else
    Result := Result + ' ' + Dec_(M.SizeMiB) + ' МіБ';
  Kind := WsmSmbiosMemoryKind(M.Kind);
  if Kind <> '' then
    Result := Result + ' ' + Kind;
  if M.SpeedMT > 0 then
    Result := Result + ' ' + Dec_(M.SpeedMT) + ' МТ/с';
end;

function WsmHwInfoLine(const Info: TWsmHwInfo; Index: LongInt; out Line: string): Boolean;
var
  Name, Maker, Day: string;
  N, I: LongInt;

  { Чи наступний рядок переліку той, якого просять. }
  function Take: Boolean;
  begin
    Result := N = Index;
    Inc(N);
  end;

begin
  Line := '';
  Result := False;
  if (not Info.Known) or (Index < 0) then
    Exit;
  Result := True;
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
  Result := I < Info.PciStored;
  if Result then
    Line := PciLine(Info.Pci[I]);
end;

function WsmHwLine(Index: LongInt; out Line: string): Boolean;
begin
  Result := WsmHwInfoLine(WsmHwInfo, Index, Line);
end;

end.
