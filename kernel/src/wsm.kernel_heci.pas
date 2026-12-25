{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Intel ME на цій машині: стан із PCI 00:16.0 і версія прошивки через HECI
  (wsm.heci). Нічого в конфігураційний простір не пишеться; у регістри HECI йде
  лише обмін запитом версії, прошивка ME не змінюється. Без пристрою (наприклад
  у QEMU) проба мовчки завершується одним маркером.

  Маркери в serial:
    WSM-HECI device=none
    WSM-HECI hfsts1=0x.. state=N mode=N mfg=0|1
    WSM-HECI version=11.8.50.3425
    WSM-HECI status=fail stage=... }
unit wsm.kernel_heci;
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
{$asmmode intel}

interface

procedure WsmKernelHeciProbe(BootInfo: Pointer);

{ Рядки для вікна ~Система~; False, якщо сказати про цей номер нема чого. }
function WsmHeciLine(Index: LongInt; out Line: string): Boolean;

implementation

uses
  wsm.heci,
  wsm.pci,
  wsm.kernel_hw,
  wsm.serial;

var
  Lines: array[0..1] of string;
  Bar: QWord;

{ Порт $80 нічого не робить, а читання триває близько мікросекунди; таймер тут ще
  не годиться, бо переривання вимкнені. }
procedure Pause(Context: Pointer);
begin
  asm
    in al, $80
  end;
end;

function ReadReg(Context: Pointer; Offset: LongWord): LongWord;
begin
  if not WsmHwMmioRead(@Hw, Bar + Offset, 4, Result) then
    Result := 0;
end;

procedure WriteReg(Context: Pointer; Offset, Value: LongWord);
begin
  WsmHwMmioWrite(@Hw, Bar + Offset, 4, Value);
end;

function Cfg(Offset: LongWord): LongWord;
begin
  Result := WsmPciPortRead32(0, $16, 0, Offset);
end;

procedure Fail(Stage: PAnsiChar);
begin
  Say('WSM-HECI status=fail stage=');
  Say(Stage);
  Say(#10);
end;

procedure WsmKernelHeciProbe(BootInfo: Pointer);
var
  Io: TWsmHeciIo;
  State: TWsmMeState;
  Version: TWsmMeVersion;
  Status: TWsmHeciStatus;
  Hfsts1: LongWord;
  Text: string;
begin
  { Intel, клас 07.80 ~інший пристрій зв'язку~. }
  if ((Cfg(0) and $FFFF) <> $8086) or ((Cfg(8) shr 16) <> $0780) then
  begin
    Say('WSM-HECI device=none'#10);
    Exit;
  end;
  Hfsts1 := Cfg($40);
  State := WsmHeciState(Hfsts1);
  Say('WSM-HECI hfsts1=0x');
  SayHex(Hfsts1, 8);
  Say(' state=');
  SayDec(State.WorkingState);
  Say(' mode=');
  SayDec(State.OperationMode);
  Say(' mfg=');
  SayDec(Ord(State.ManufacturingMode));
  Say(#10);
  if State.ManufacturingMode then
    Lines[1] := 'ME: режим виробн.: так'
  else
    Lines[1] := 'ME: режим виробн.: ні';
  Lines[0] := 'Intel ME: версія невідома';

  if (State.WorkingState <> 5) or (State.OperationMode <> 0) then
  begin
    Fail('me-not-normal');
    Exit;
  end;
  { Пам'ять пристрою мусить бути ввімкнена прошивкою: PCI ми не переналаштовуємо. }
  Bar := (QWord(Cfg($14)) shl 32) or (Cfg($10) and LongWord($FFFFFFF0));
  if ((Cfg(4) and 2) = 0) or (Bar = 0) then
  begin
    Fail('bar');
    Exit;
  end;
  if (WsmHwSetup(BootInfo) <> nil) or not WsmHwEnsureMapped(@Hw, Bar, 16) then
  begin
    Fail('map');
    Exit;
  end;
  Io.Context := nil;
  Io.Read := @ReadReg;
  Io.Write := @WriteReg;
  Io.Pause := @Pause;
  Io.Polls := 500000;
  Status := WsmHeciFirmwareVersion(Io, Version);
  case Status of
    heciOk:
      begin
        Text := WsmHwDecName(Version.Major) + '.' + WsmHwDecName(Version.Minor) + '.' +
          WsmHwDecName(Version.Hotfix) + '.' + WsmHwDecName(Version.Build);
        Lines[0] := 'Intel ME: ' + Text;
        Say('WSM-HECI version=');
        Say(PAnsiChar(Text));
        Say(#10);
      end;
    heciNotReady: Fail('not-ready');
    heciNoRoom: Fail('no-room');
    heciNoAnswer: Fail('no-answer');
  else
    Fail('bad-answer');
  end;
end;

function WsmHeciLine(Index: LongInt; out Line: string): Boolean;
begin
  Line := '';
  if (Index >= 0) and (Index <= High(Lines)) then
    Line := Lines[Index];
  Result := Line <> '';
end;

end.
