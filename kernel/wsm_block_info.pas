{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: що ядро довело про блочний пристр╕й, у вигляд╕, який бачить ~Вишня~.

  Чиста лог╕ка без зал╕за: запис про результат проби й текст для в╕кна ~Система~.
  Пробу пише wsm.kernel_virtio, текст чита╓ vy_wm через хук шару ОС (OsSetStorageHook).
  Модуль у режим╕ довгих рядк╕в (H+), бо хук в╕дда╓ звичайний string, а ядров╕ модул╕ за
  замовчуванням працюють ╕з коротким.

  Текст не об╕ця╓ б╕льше, н╕ж доведено: ~читання~ лише якщо сектор 0 справд╕ прочитано,
  ~запис~ лише якщо запис ╕ читання назад пройшли на scratch-диску.
}
unit wsm_block_info;

{$mode objfpc}{$H+}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

type
  TWsmBlockProbeState = (bpsNotProbed, bpsAbsent, bpsSkipped, bpsFailed, bpsReady);

  TWsmKernelBlockInfo = record
    State: TWsmBlockProbeState;
    Bus, Dev, Func: Byte;
    ReadOk: Boolean;           { сектор 0 прочитано }
    FrameOk: Boolean;          { ╕ це кадр WSMB з правильною сумою }
    PayloadLength: LongWord;
    WriteTested: Boolean;      { scratch-диск: запис ╕ читання назад пройшли }
  end;

const
  { Найдовший рядок, який в╕кно ~Система~ покаже без обр╕зання. }
  WsmBlockLineMax = 44;

var
  { ╢диний зн╕мок. Пише проба ядра, читають в╕кна. До проби це нул╕: bpsNotProbed. }
  WsmBlockInfo: TWsmKernelBlockInfo;

{ Скида╓ зн╕мок у ~не пробували~. }
procedure WsmBlockInfoReset;

{ Рядок для в╕кна. False, коли проби ще не було: в╕кно тод╕ н╕чого не показу╓. }
function WsmBlockInfoLine(const Info: TWsmKernelBlockInfo; out Line: string): Boolean;

{ Рядок про VirtIO для зн╕мка WsmBlockInfo (╕ндекс 0 у WsmStorageLine). }
function WsmBlockInfoStorageLine(out Line: string): Boolean;

type
  { SATA: що ядро довело про контролер AHCI. Огляд (Inventory) лише чита╓ рег╕стри, тому на
    справжньому зал╕з╕ н╕чого не зм╕ню╓; читання сектор╕в робиться лише у в╕ртуальн╕й машин╕. }
  TWsmAhciInfo = record
    State: TWsmBlockProbeState;
    Bus, Dev, Func: Byte;
    Inventory: Boolean;        { лише огляд, без команд }
    Ports: Byte;               { реал╕зованих порт╕в }
    SataDisks: Byte;           { живих SATA-диск╕в за сигнатурою }
    ReadOk: Byte;              { диск╕в, чий сектор 0 прочитано }
  end;

var
  WsmAhciInfo: TWsmAhciInfo;

procedure WsmAhciInfoReset;
function WsmAhciInfoLine(const Info: TWsmAhciInfo; out Line: string): Boolean;

type
  { NVMe: що ядро довело про контролер. Огляд (Inventory) лише чита╓ рег╕стри; в╕дкриття й
    читання сектора робиться лише у в╕ртуальн╕й машин╕. }
  TWsmNvmeInfo = record
    State: TWsmBlockProbeState;
    Bus, Dev, Func: Byte;
    Inventory: Boolean;        { лише огляд, без команд }
    VsMajor, VsMinor: Byte;    { верс╕я з рег╕стра VS }
    ReadOk: Boolean;           { сектор 0 прочитано }
  end;

var
  WsmNvmeInfo: TWsmNvmeInfo;

procedure WsmNvmeInfoReset;
function WsmNvmeInfoLine(const Info: TWsmNvmeInfo; out Line: string): Boolean;

const
  { Ск╕льки рядк╕в про сховище може в╕ддати ядро в╕кну. }
  WsmStorageLines = 3;

{ Рядок за номером для в╕кна ~Система~: 0 VirtIO, 1 SATA, 2 NVMe. П╕дходить як TOsStorageHook. }
function WsmStorageLine(Index: LongInt; out Line: string): Boolean;

implementation

function HexNibble(V: LongInt): Char;
begin
  if V < 10 then
    Result := Chr(Ord('0') + V)
  else
    Result := Chr(Ord('a') + V - 10);
end;

function Hex2(V: Byte): string;
begin
  Result := HexNibble(V shr 4) + HexNibble(V and 15);
end;

function DecByte(V: Byte): string;
begin
  if V >= 100 then
    Result := Chr(Ord('0') + V div 100) + Chr(Ord('0') + (V div 10) mod 10) + Chr(Ord('0') + V mod 10)
  else if V >= 10 then
    Result := Chr(Ord('0') + V div 10) + Chr(Ord('0') + V mod 10)
  else
    Result := Chr(Ord('0') + V);
end;

function Bdf(const Info: TWsmKernelBlockInfo): string;
begin
  Result := Hex2(Info.Bus) + ':' + Hex2(Info.Dev) + '.' + HexNibble(Info.Func and 7);
end;

procedure WsmBlockInfoReset;
begin
  FillChar(WsmBlockInfo, SizeOf(WsmBlockInfo), 0);
  WsmBlockInfo.State := bpsNotProbed;
end;

function WsmBlockInfoLine(const Info: TWsmKernelBlockInfo; out Line: string): Boolean;
begin
  Line := '';
  Result := True;
  case Info.State of
    bpsAbsent:  Line := 'Диск: VirtIO нема╓';
    bpsSkipped: Line := 'Диск: пропущено';
    bpsFailed:  Line := 'Диск ' + Bdf(Info) + ': зб╕й';
    bpsReady:
      begin
        if not Info.ReadOk then
          Line := 'Диск ' + Bdf(Info) + ': не чита╓ться'
        else if not Info.FrameOk then
          Line := 'Диск ' + Bdf(Info) + ': без кадру WSMB'
        else if Info.WriteTested then
          Line := 'Диск ' + Bdf(Info) + ': читання, запис'
        else
          Line := 'Диск ' + Bdf(Info) + ': читання';
      end;
  else
    Result := False;
  end;
end;

function WsmBlockInfoStorageLine(out Line: string): Boolean;
begin
  Result := WsmBlockInfoLine(WsmBlockInfo, Line);
end;


procedure WsmAhciInfoReset;
begin
  FillChar(WsmAhciInfo, SizeOf(WsmAhciInfo), 0);
  WsmAhciInfo.State := bpsNotProbed;
end;

function WsmAhciInfoLine(const Info: TWsmAhciInfo; out Line: string): Boolean;
var
  Where: string;
begin
  Line := '';
  Result := True;
  Where := 'SATA ' + Hex2(Info.Bus) + ':' + Hex2(Info.Dev) + '.' + HexNibble(Info.Func and 7);
  case Info.State of
    bpsAbsent:  Line := 'SATA: контролера нема╓';
    bpsSkipped: Line := 'SATA: пропущено';
    bpsFailed:  Line := Where + ': зб╕й';
    bpsReady:
      begin
        if Info.Inventory then
        begin
          if Info.SataDisks = 0 then
            Line := Where + ': диск╕в нема (огляд)'
          else
            Line := Where + ': диск╕в ' + DecByte(Info.SataDisks) + ' (огляд)';
        end
        else if Info.ReadOk = 0 then
          Line := Where + ': не чита╓ться'
        else
          Line := Where + ': диск ' + DecByte(Info.ReadOk) + ', читання';
      end;
  else
    Result := False;
  end;
end;


procedure WsmNvmeInfoReset;
begin
  FillChar(WsmNvmeInfo, SizeOf(WsmNvmeInfo), 0);
  WsmNvmeInfo.State := bpsNotProbed;
end;

function WsmNvmeInfoLine(const Info: TWsmNvmeInfo; out Line: string): Boolean;
var
  Where: string;
begin
  Line := '';
  Result := True;
  Where := 'NVMe ' + Hex2(Info.Bus) + ':' + Hex2(Info.Dev) + '.' + HexNibble(Info.Func and 7);
  case Info.State of
    bpsAbsent:  Line := 'NVMe: контролера нема╓';
    bpsSkipped: Line := 'NVMe: пропущено';
    bpsFailed:  Line := Where + ': зб╕й';
    bpsReady:
      begin
        if Info.Inventory then
          Line := Where + ': v' + DecByte(Info.VsMajor) + '.' + DecByte(Info.VsMinor) + ' (огляд)'
        else if Info.ReadOk then
          Line := Where + ': диск, читання'
        else
          Line := Where + ': не чита╓ться';
      end;
  else
    Result := False;
  end;
end;

function WsmStorageLine(Index: LongInt; out Line: string): Boolean;
begin
  Line := '';
  case Index of
    0: Result := WsmBlockInfoStorageLine(Line);
    1: Result := WsmAhciInfoLine(WsmAhciInfo, Line);
    2: Result := WsmNvmeInfoLine(WsmNvmeInfo, Line);
  else
    Result := False;
  end;
end;

end.
