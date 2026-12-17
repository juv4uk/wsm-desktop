{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: що ядро довело про блочний пристрій, у вигляді, який бачить «Вишня».

  Чиста логіка без заліза: запис про результат проби й текст для вікна «Система».
  Пробу пише wsm.kernel_virtio, текст читає vy_wm через хук шару ОС (OsSetStorageHook).
  Модуль у режимі довгих рядків (H+), бо хук віддає звичайний string, а ядрові модулі за
  замовчуванням працюють із коротким.

  Текст не обіцяє більше, ніж доведено: «читання» лише якщо сектор 0 справді прочитано,
  «запис» лише якщо запис і читання назад пройшли на scratch-диску.
}
unit wsm_block_info;

{$mode objfpc}{$H+}{$J-}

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
  { Найдовший рядок, який вікно «Система» покаже без обрізання. }
  WsmBlockLineMax = 44;

var
  { Єдиний знімок. Пише проба ядра, читають вікна. До проби це нулі: bpsNotProbed. }
  WsmBlockInfo: TWsmKernelBlockInfo;

{ Скидає знімок у «не пробували». }
procedure WsmBlockInfoReset;

{ Рядок для вікна. False, коли проби ще не було: вікно тоді нічого не показує. }
function WsmBlockInfoLine(const Info: TWsmKernelBlockInfo; out Line: string): Boolean;

{ Той самий рядок для знімка WsmBlockInfo; підходить як TOsStorageHook. }
function WsmBlockInfoStorageLine(out Line: string): Boolean;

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
    Result := False;
  end;
end;

function WsmBlockInfoStorageLine(out Line: string): Boolean;
begin
  Result := WsmBlockInfoLine(WsmBlockInfo, Line);
end;

end.
