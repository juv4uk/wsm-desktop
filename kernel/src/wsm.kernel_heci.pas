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
{$mode fpc}{$modeswitch out}{$modeswitch result}{$ASMMODE INTEL}{$H+}{$CODEPAGE UTF8}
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
  Lines: array[0..4] of string;     { чотири про ME, п'ятий про мікрокод }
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

{ Ще два запити на читання: чи є віддалене керування й чи відкрита прошивка. }
procedure AskMore(const Io: TWsmHeciIo);
var
  Sku: LongWord;
  Flash: Byte;
begin
  if WsmHeciSku(Io, Sku) = heciOk then
  begin
    Say('WSM-HECI sku=0x');
    SayHex(Sku, 8);
    Say(#10);
    if WsmHeciManageability(Sku) then
      Lines[2] := 'ME: віддалене кер.: є'
    else
      Lines[2] := 'ME: віддалене кер.: ні';
  end
  else
    Fail('sku');
  if WsmHeciFlashAccess(Io, Flash) = heciOk then
  begin
    Say('WSM-HECI flash=');
    SayDec(Flash);
    Say(#10);
    case Flash of
      0: Lines[3] := 'ME: запис прошивки: ні';
      1: Lines[3] := 'ME: прошивку замкнено';
    else
      Lines[3] := 'ME: прошивку ВІДКРИТО';
    end;
  end
  else
    Fail('flash');
end;

{ Ревізія мікрокоду процесора, який тепер працює. Спосіб за Intel SDM: обнулити
  MSR $8B, виконати CPUID(1) і прочитати старшу половину. }
function Microcode: LongWord; assembler; nostackframe;
asm
  push rbx
  mov ecx, $8B
  xor eax, eax
  xor edx, edx
  wrmsr
  mov eax, 1
  cpuid
  mov ecx, $8B
  rdmsr
  mov eax, edx
  pop rbx
end;

procedure ReportMicrocode;
var
  Rev, I: LongWord;
  S: string;
begin
  Rev := Microcode;
  Say('WSM-CPU microcode=0x');
  SayHex(Rev, 8);
  Say(#10);
  { 0 або самі одиниці віддає гіпервізор, що ховає справжню ревізію }
  if (Rev = 0) or (Rev = High(LongWord)) then
    Exit;
  S := '';
  for I := 0 to 7 do
    S := S + Copy('0123456789abcdef', ((Rev shr (28 - 4 * I)) and 15) + 1, 1);
  Lines[4] := 'Мікрокод: 0x' + S;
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
  ReportMicrocode;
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
        AskMore(Io);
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
