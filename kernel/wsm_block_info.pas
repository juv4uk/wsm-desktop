{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: що ядро довело про блочний пристрій, у вигляді, який бачить ~Вишня~.

  Чиста логіка без заліза: запис про результат проби й текст для вікна ~Система~.
  Пробу пише wsm.kernel_virtio, текст читає vy_wm через хук шару ОС (OsSetStorageHook).
  Модуль у режимі довгих рядків (H+), бо хук віддає звичайний string, а ядрові модулі за
  замовчуванням працюють із коротким.

  Текст не обіцяє більше, ніж доведено: ~читання~ лише якщо сектор 0 справді прочитано,
  ~запис~ лише якщо запис і читання назад пройшли на scratch-диску.
}
unit wsm_block_info;

{$mode fpc}{$H+}{$J-}{$CODEPAGE UTF8}

interface

type
  TWsmBlockProbeState = (bpsNotProbed, bpsAbsent, bpsSkipped, bpsFailed, bpsReady);

  TWsmKernelBlockInfo = record
    State: TWsmBlockProbeState;
    Bus, Dev, Func: Byte;
    ReadOk: Boolean;           { сектор 0 прочитано }
    FrameOk: Boolean;          { і це кадр WSMB з правильною сумою }
    PayloadLength: LongWord;
    WriteTested: Boolean;      { scratch-диск: запис і читання назад пройшли }
  end;

const
  { Найдовший рядок, який вікно ~Система~ покаже без обрізання. }
  WsmBlockLineMax = 44;

var
  { Єдиний знімок. Пише проба ядра, читають вікна. До проби це нулі: bpsNotProbed. }
  WsmBlockInfo: TWsmKernelBlockInfo;

{ Скидає знімок у ~не пробували~. }
procedure WsmBlockInfoReset;

{ Рядок для вікна. False, коли проби ще не було: вікно тоді нічого не показує. }
function WsmBlockInfoLine(const Info: TWsmKernelBlockInfo; var Line: string): Boolean;

{ Рядок про VirtIO для знімка WsmBlockInfo (індекс 0 у WsmStorageLine). }
function WsmBlockInfoStorageLine(var Line: string): Boolean;

type
  { SATA: що ядро довело про контролер AHCI. Огляд (Inventory) лише читає регістри, тому на
    справжньому залізі нічого не змінює; читання секторів робиться лише у віртуальній машині. }
  TWsmAhciInfo = record
    State: TWsmBlockProbeState;
    Bus, Dev, Func: Byte;
    Inventory: Boolean;        { лише огляд, без команд }
    Ports: Byte;               { реалізованих портів }
    SataDisks: Byte;           { живих SATA-дисків за сигнатурою }
    ReadOk: Byte;              { дисків, чий сектор 0 прочитано }
  end;

var
  WsmAhciInfo: TWsmAhciInfo;

procedure WsmAhciInfoReset;
function WsmAhciInfoLine(const Info: TWsmAhciInfo; var Line: string): Boolean;

type
  { NVMe: що ядро довело про контролер. Огляд (Inventory) лише читає регістри; відкриття й
    читання сектора робиться лише у віртуальній машині. }
  TWsmNvmeInfo = record
    State: TWsmBlockProbeState;
    Bus, Dev, Func: Byte;
    Inventory: Boolean;        { лише огляд, без команд }
    VsMajor, VsMinor: Byte;    { версія з регістра VS }
    ReadOk: Boolean;           { сектор 0 прочитано }
  end;

type
  { Чим скінчився запуск USB (xHCI). Заповнює wsm.kernel_xhci_hid. }
  TWsmUsbOutcome = (uoNotRun, uoInspectOnly, uoDmaFail, uoMapFail, uoPciFail, uoStartFail, uoRunning);
  { Чому драйвер відступив; urOther показує числа кроку й коду. }
  TWsmUsbReason = (urOther, urNotReady, urHaltTimeout, urResetTimeout, urRunTimeout,
    urDeaf, urRegisters, urScratchpad, urHandoff);

  TWsmUsbInfo = record
    Outcome: TWsmUsbOutcome;
    Keyboards, Mice, PortFailures: LongInt;
    Error, Code: LongInt;      { крок відмови драйвера й код завершення xHCI }
    Reason: TWsmUsbReason;
    StorageMiB: LongInt;       { прочитаний накопичувач; 0: нема }
  end;

var
  WsmUsbInfo: TWsmUsbInfo;

{ Рядок про USB для пробної збірки: людина на справжньому комп'ютері не має
  журналу порту, тож екран це єдиний свідок. }
function WsmUsbInfoLine(const Info: TWsmUsbInfo): string;
{ Рядки про диски, а четвертим (номер 3) рядок про USB. }
function WsmTrialStorageLine(Index: LongInt; var Line: string): Boolean;

var
  WsmNvmeInfo: TWsmNvmeInfo;

procedure WsmNvmeInfoReset;
function WsmNvmeInfoLine(const Info: TWsmNvmeInfo; var Line: string): Boolean;

const
  { Скільки рядків про сховище може віддати ядро вікну. }
  WsmStorageLines = 3;

{ Рядок за номером для вікна ~Система~: 0 VirtIO, 1 SATA, 2 NVMe. Підходить як TOsStorageHook. }
function WsmStorageLine(Index: LongInt; var Line: string): Boolean;

implementation

function HexNibble(V: LongInt): Char;
begin
  if V < 10 then
    HexNibble := Chr(Ord('0') + V)
  else
    HexNibble := Chr(Ord('a') + V - 10);
end;

function Hex2(V: Byte): string;
begin
  Hex2 := HexNibble(V shr 4) + HexNibble(V and 15);
end;

function DecByte(V: Byte): string;
begin
  if V >= 100 then
    DecByte := Chr(Ord('0') + V div 100) + Chr(Ord('0') + (V div 10) mod 10) + Chr(Ord('0') + V mod 10)
  else if V >= 10 then
    DecByte := Chr(Ord('0') + V div 10) + Chr(Ord('0') + V mod 10)
  else
    DecByte := Chr(Ord('0') + V);
end;

function Bdf(const Info: TWsmKernelBlockInfo): string;
begin
  Bdf := Hex2(Info.Bus) + ':' + Hex2(Info.Dev) + '.' + HexNibble(Info.Func and 7);
end;

procedure WsmBlockInfoReset;
begin
  FillChar(WsmBlockInfo, SizeOf(WsmBlockInfo), 0);
  WsmBlockInfo.State := bpsNotProbed;
end;

function WsmBlockInfoLine(const Info: TWsmKernelBlockInfo; var Line: string): Boolean;
begin
  Line := '';
  WsmBlockInfoLine := True;
  case Info.State of
    bpsAbsent:  Line := 'Диск: VirtIO немає';
    bpsSkipped: Line := 'Диск: пропущено';
    bpsFailed:  Line := 'Диск ' + Bdf(Info) + ': збій';
    bpsReady:
      begin
        if not Info.ReadOk then
          Line := 'Диск ' + Bdf(Info) + ': не читається'
        else if not Info.FrameOk then
          Line := 'Диск ' + Bdf(Info) + ': без кадру WSMB'
        else if Info.WriteTested then
          Line := 'Диск ' + Bdf(Info) + ': читання, запис'
        else
          Line := 'Диск ' + Bdf(Info) + ': читання';
      end;
  else
    WsmBlockInfoLine := False;
  end;
end;

function WsmBlockInfoStorageLine(var Line: string): Boolean;
begin
  WsmBlockInfoStorageLine := WsmBlockInfoLine(WsmBlockInfo, Line);
end;


procedure WsmAhciInfoReset;
begin
  FillChar(WsmAhciInfo, SizeOf(WsmAhciInfo), 0);
  WsmAhciInfo.State := bpsNotProbed;
end;

function WsmAhciInfoLine(const Info: TWsmAhciInfo; var Line: string): Boolean;
var
  Where: string;
begin
  Line := '';
  WsmAhciInfoLine := True;
  Where := 'SATA ' + Hex2(Info.Bus) + ':' + Hex2(Info.Dev) + '.' + HexNibble(Info.Func and 7);
  case Info.State of
    bpsAbsent:  Line := 'SATA: контролера немає';
    bpsSkipped: Line := 'SATA: пропущено';
    bpsFailed:  Line := Where + ': збій';
    bpsReady:
      begin
        if Info.Inventory then
        begin
          if Info.SataDisks = 0 then
            Line := Where + ': дисків нема (огляд)'
          else
            Line := Where + ': дисків ' + DecByte(Info.SataDisks) + ' (огляд)';
        end
        else if Info.ReadOk = 0 then
          Line := Where + ': не читається'
        else
          Line := Where + ': диск ' + DecByte(Info.ReadOk) + ', читання';
      end;
  else
    WsmAhciInfoLine := False;
  end;
end;


procedure WsmNvmeInfoReset;
begin
  FillChar(WsmNvmeInfo, SizeOf(WsmNvmeInfo), 0);
  WsmNvmeInfo.State := bpsNotProbed;
end;

function WsmNvmeInfoLine(const Info: TWsmNvmeInfo; var Line: string): Boolean;
var
  Where: string;
begin
  Line := '';
  WsmNvmeInfoLine := True;
  Where := 'NVMe ' + Hex2(Info.Bus) + ':' + Hex2(Info.Dev) + '.' + HexNibble(Info.Func and 7);
  case Info.State of
    bpsAbsent:  Line := 'NVMe: контролера немає';
    bpsSkipped: Line := 'NVMe: пропущено';
    bpsFailed:  Line := Where + ': збій';
    bpsReady:
      begin
        if Info.Inventory then
          Line := Where + ': v' + DecByte(Info.VsMajor) + '.' + DecByte(Info.VsMinor) + ' (огляд)'
        else if Info.ReadOk then
          Line := Where + ': диск, читання'
        else
          Line := Where + ': не читається';
      end;
  else
    WsmNvmeInfoLine := False;
  end;
end;

function WsmStorageLine(Index: LongInt; var Line: string): Boolean;
begin
  Line := '';
  case Index of
    0: WsmStorageLine := WsmBlockInfoStorageLine(Line);
    1: WsmStorageLine := WsmAhciInfoLine(WsmAhciInfo, Line);
    2: WsmStorageLine := WsmNvmeInfoLine(WsmNvmeInfo, Line);
  else
    WsmStorageLine := False;
  end;
end;

function UsbNum(V: LongInt): string;
begin
  if V < 0 then
    V := 0;
  if V >= 10 then
    UsbNum := UsbNum(V div 10) + Chr(Ord('0') + V mod 10)
  else
    UsbNum := Chr(Ord('0') + V);
end;

function WsmUsbInfoLine(const Info: TWsmUsbInfo): string;
begin
  case Info.Outcome of
    uoNotRun: WsmUsbInfoLine := 'USB: xHCI не піднято';
    uoInspectOnly: WsmUsbInfoLine := 'USB: лише огляд';
    uoDmaFail: WsmUsbInfoLine := 'USB: збій на кроці DMA';
    uoMapFail: WsmUsbInfoLine := 'USB: збій на кроці MMIO';
    uoPciFail: WsmUsbInfoLine := 'USB: збій на кроці PCI';
    uoStartFail:
      case Info.Reason of
        urNotReady: WsmUsbInfoLine := 'USB: контролер не готовий';
        urHaltTimeout: WsmUsbInfoLine := 'USB: не зупинився вчасно';
        urResetTimeout: WsmUsbInfoLine := 'USB: не скинувся вчасно';
        urRunTimeout: WsmUsbInfoLine := 'USB: не запустився вчасно';
        urDeaf: WsmUsbInfoLine := 'USB: немає відповіді';
        urRegisters: WsmUsbInfoLine := 'USB: регістри недоступні';
        urScratchpad: WsmUsbInfoLine := 'USB: забагато scratchpad';
        urHandoff: WsmUsbInfoLine := 'USB: збій передавання BIOS';
      else
        WsmUsbInfoLine := 'USB: відмова, код ' + UsbNum(Info.Error) + '/' + UsbNum(Info.Code);
      end;
  else
    WsmUsbInfoLine := 'USB: клав. ' + UsbNum(Info.Keyboards) + ', миші ' + UsbNum(Info.Mice) +
      ', збоїв ' + UsbNum(Info.PortFailures);
    if Info.StorageMiB > 0 then
      WsmUsbInfoLine := WsmUsbInfoLine + ', накопичувач ' + UsbNum(Info.StorageMiB) + ' МіБ';
  end;
end;

function WsmTrialStorageLine(Index: LongInt; var Line: string): Boolean;
begin
  if Index <> 3 then
    begin WsmTrialStorageLine := WsmStorageLine(Index, Line); Exit; end;
  Line := WsmUsbInfoLine(WsmUsbInfo);
  WsmTrialStorageLine := True;
end;

end.
