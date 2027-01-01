{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Вмикає Intel VT-d: пристрої дістають тотожне відображення всієї пам'яті, крім
  сторінок гіпервізора. Відмови читаються з регістрів і йдуть у журнал. Лише в
  збірці з гіпервізором; кличе wsm.vmx після проби, тому на залізі так само
  тільки після натиску V. У QEMU пробний пристрій edu доводить, що закрита
  сторінка справді закрита. }
unit wsm.kernel_vtd;

{$mode fpc}{$J-}{$CODEPAGE UTF8}{$ASMMODE INTEL}

interface

type
  TWsmVtdWalk = function(Virt: QWord): QWord;

  { Буфер гіпервізора: закриваються лише цілі сторінки всередині нього. }
  TWsmVtdRange = record
    Base: PtrUInt;
    Size: PtrUInt;
  end;

procedure WsmKernelVtdRun(BootInfo: Pointer; PhysicalOffset, RamEnd: QWord;
  Walk: TWsmVtdWalk; const Private_: array of TWsmVtdRange);
{ Для вікна «Система»: порожньо, коли VT-d не чіпали. }
function WsmVtdState: AnsiString;

implementation

uses
  wsm.acpi,
  wsm.bootinfo,
  wsm.pci,
  wsm.serial,
  wsm.vtd;

const
  PageBytes = 4096;
  RegCap = $08;
  RegEcap = $10;
  RegCommand = $18;
  RegStatus = $1C;
  RegRoot = $20;
  RegContext = $28;
  RegFaultStatus = $34;
  CommandEnable = LongWord(1) shl 31;
  CommandRoot = LongWord(1) shl 30;
  CommandFlush = LongWord(1) shl 27;
  StatusKeep = LongWord($96FFFFFF);   { біти стану, які повторюємо в команді }
  Spins = 10000000;
  EduId = LongWord($11E81234);
  EduSource = $80;
  EduTarget = $88;
  EduCount = $90;
  EduCommand = $98;
  EduBuffer = $40000;
  Pattern = $5753565944544431;
  Untouched = $1111111111111111;

var
  Tables: TWsmVtdTables;
  TableRaw: array[0..(WsmVtdPages + 1) * PageBytes - 1] of Byte;
  ProbeRaw: array[0..4 * PageBytes - 1] of Byte;
  Dmar: TWsmDmar;
  Offset: QWord;
  State: AnsiString;

procedure WriteBackCaches; assembler; nostackframe;
asm
  wbinvd
end;

function Read32(Base: QWord; Reg: LongWord): LongWord;
begin
  Read32 := PLongWord(PtrUInt(Base + Reg))^;
end;

function Read64(Base: QWord; Reg: LongWord): QWord;
begin
  Read64 := PQWord(PtrUInt(Base + Reg))^;
end;

procedure Write32(Base: QWord; Reg, Value: LongWord);
begin
  PLongWord(PtrUInt(Base + Reg))^ := Value;
end;

procedure Write64(Base: QWord; Reg: LongWord; Value: QWord);
begin
  PQWord(PtrUInt(Base + Reg))^ := Value;
end;

{ Чекає, доки біти Mask у 32-бітному регістрі стануть Want. }
function Await(Base: QWord; Reg, Mask, Want: LongWord): Boolean;
var
  I: LongInt;
begin
  for I := 1 to Spins do
    if (Read32(Base, Reg) and Mask) = Want then
      Exit(True);
  Await := False;
end;

function Command(Base: QWord; Bit, Done, Want: LongWord): Boolean;
begin
  Write32(Base, RegCommand, (Read32(Base, RegStatus) and StatusKeep) or Bit);
  Command := Await(Base, RegStatus, Done, Want);
end;

function FaultRegisters(Base: QWord; var Count: LongInt): LongWord;
var
  Cap: QWord;
begin
  Cap := Read64(Base, RegCap);
  Count := ((Cap shr 40) and $FF) + 1;
  FaultRegisters := ((Cap shr 24) and $3FF) * 16;
end;

{ Друкує й скидає накопичені відмови; Seen: чи серед них запис за адресою Want. }
function ReadFaults(Base: QWord; Want: QWord): Boolean;
var
  At: LongWord;
  I, Count: LongInt;
  F: TWsmVtdFault;
begin
  ReadFaults := False;
  At := FaultRegisters(Base, Count);
  for I := 0 to Count - 1 do
  begin
    F := WsmVtdFaultDecode(Read64(Base, At), Read64(Base, At + 8));
    if F.Valid then
    begin
      Say('WSM-VTD FAULT gpa=0x');
      SayHex64(F.Address, 16);
      Say(' source=0x');
      SayHex(F.Source, 4);
      Say(' reason=0x');
      SayHex(F.Reason, 2);
      if F.IsRead then
        Say(' read'#10)
      else
        Say(' write'#10);
      if not F.IsRead and (F.Address = Want) then
        ReadFaults := True;
      Write32(Base, At + 12, LongWord($80000000));
    end;
    Inc(At, 16);
  end;
  Write32(Base, RegFaultStatus, Read32(Base, RegFaultStatus));
end;

function Enable(Base: QWord): Boolean;
var
  Cap, Ecap, Iotlb: QWord;
  I: LongInt;
begin
  Cap := Read64(Base, RegCap);
  Ecap := Read64(Base, RegEcap);
  if (Ecap and 1) = 0 then
    WriteBackCaches;                    { блок читає таблиці повз кеш }
  Write64(Base, RegRoot, WsmVtdRootPhys(Tables));
  if not Command(Base, CommandRoot, CommandRoot, CommandRoot) then
    Exit(False);
  if (Cap and (1 shl 4)) <> 0 then
    if not Command(Base, CommandFlush, CommandFlush, 0) then
      Exit(False);
  { скидаємо кеш контекстів, далі IOTLB: обидва цілком }
  Write64(Base, RegContext, (QWord(1) shl 63) or (QWord(1) shl 61));
  if not Await(Base, RegContext + 4, LongWord($80000000), 0) then
    Exit(False);
  Iotlb := ((Ecap shr 8) and $3FF) * 16 + 8;
  Write64(Base, Iotlb, (QWord(1) shl 63) or (QWord(1) shl 60));
  I := 0;
  while (Read64(Base, Iotlb) shr 63) <> 0 do
  begin
    Inc(I);
    if I > Spins then
      Exit(False);
  end;
  Enable := Command(Base, CommandEnable, CommandEnable, CommandEnable);
end;

function ProbePage(Index: LongInt): PQWord;
begin
  ProbePage := PQWord(((PtrUInt(@ProbeRaw[0]) + PageBytes - 1) and not PtrUInt(PageBytes - 1)) +
    PtrUInt(Index) * PageBytes);
end;

{ Один прогін DMA пробного пристрою: 8 байтів. }
function Transfer(Edu, Source, Target: QWord; ToMemory: Boolean): Boolean;
var
  I: LongInt;
  Cmd: QWord;
begin
  Write64(Edu, EduSource, Source);
  Write64(Edu, EduTarget, Target);
  Write64(Edu, EduCount, 8);
  Cmd := 1;
  if ToMemory then
    Cmd := 3;
  Write64(Edu, EduCommand, Cmd);
  for I := 1 to Spins do
    if (Read64(Edu, EduCommand) and 1) = 0 then
      Exit(True);
  Transfer := False;
end;

{ Лише QEMU: пристрій пише в звичайну сторінку (мусить дійти) і в закриту (мусить
  відбитися). Інші пристрої не чіпаємо. }
procedure ProbeEdu(Base: QWord; Walk: TWsmVtdWalk);
var
  D: LongWord;
  Edu, Source, Open_, Closed: QWord;
  Ok: Boolean;
  { Окремі змінні: Кісточка ще не присвоює крізь результат функції. }
  Page0, Page1, Page2: PQWord;
begin
  D := 0;
  while (D < 32) and (WsmPciPortRead32(0, D, 0, 0) <> EduId) do
    Inc(D);
  if D = 32 then
    Exit;
  { дозвіл на DMA: пам'ять і володіння шиною }
  WsmPciPortWrite32(0, D, 0, 4, WsmPciPortRead32(0, D, 0, 4) or 6);
  Edu := Offset + (WsmPciPortRead32(0, D, 0, $10) and LongWord($FFFFFFF0));
  Page0 := ProbePage(0);
  Page1 := ProbePage(1);
  Page2 := ProbePage(2);
  Page0^ := Pattern;
  Page1^ := Untouched;
  Page2^ := Untouched;
  Source := Walk(PtrUInt(Page0));
  Open_ := Walk(PtrUInt(Page1));
  Closed := Walk(PtrUInt(Page2));
  Ok := Transfer(Edu, Source, EduBuffer, False) and Transfer(Edu, EduBuffer, Open_, True) and
    (Page1^ = Pattern);
  if not Ok then
  begin
    Say('WSM-VTD FAIL step=dma-open'#10);
    State := 'відмова: пробний DMA не дійшов';
    Exit;
  end;
  Say('WSM-VTD DMA=open'#10);
  ReadFaults(Base, 0);                  { до цієї миті відмов не чекаємо }
  Ok := Transfer(Edu, EduBuffer, Closed, True) and (Page2^ = Untouched);
  if Ok and ReadFaults(Base, Closed) then
    Say('WSM-VTD DMA=blocked'#10)
  else
  begin
    Say('WSM-VTD FAIL step=dma-closed'#10);
    State := 'відмова: закрита сторінка не закрита';
  end;
end;

function MapPhysical(Phys: QWord; Length: LongWord): PByte;
begin
  if Phys >= QWord(1) shl 46 then
    Exit(nil);
  MapPhysical := PByte(PtrUInt(Offset + Phys));
end;

function ProtectPages(Walk: TWsmVtdWalk; Base, Size: PtrUInt): Boolean;
var
  At: PtrUInt;
begin
  At := (Base + PageBytes - 1) and not PtrUInt(PageBytes - 1);
  while At + PageBytes <= Base + Size do
  begin
    if not WsmVtdProtect(Tables, Walk(At)) then
      Exit(False);
    Inc(At, PageBytes);
  end;
  ProtectPages := True;
end;

procedure WsmKernelVtdRun(BootInfo: Pointer; PhysicalOffset, RamEnd: QWord;
  Walk: TWsmVtdWalk; const Private_: array of TWsmVtdRange);
var
  Rsdp, Base, Sagaw, Limit: QWord;
  Summary: TWsmAcpiSummary;
  Table: PByte;
  Aligned: PtrUInt;
  I: LongInt;
  Levels: Byte;
begin
  Offset := PhysicalOffset;
  if not WsmBootInfoReadRsdp(BootInfo, Rsdp) or
     not WsmAcpiRead(Rsdp, @MapPhysical, Summary) or (Summary.DmarAddress = 0) then
  begin
    Say('WSM-VTD support=none'#10);
    State := 'VT-d нема';
    Exit;
  end;
  Table := MapPhysical(Summary.DmarAddress, 8);
  if not WsmDmarParse(Table, PLongWord(Table + 4)^, Dmar) then
  begin
    Say('WSM-VTD FAIL step=dmar'#10);
    State := 'відмова: таблиця DMAR';
    Exit;
  end;
  { усі блоки мусять уміти ту саму глибину й сторінки по 2 МіБ, і бути вимкненими }
  Sagaw := 6;
  for I := 0 to Dmar.Units - 1 do
  begin
    Base := Offset + Dmar.Registers[I];
    Sagaw := Sagaw and (Read64(Base, RegCap) shr 8);
    if ((Read64(Base, RegCap) shr 34) and 1) = 0 then
      Sagaw := 0;
    if (Read32(Base, RegStatus) and CommandEnable) <> 0 then
    begin
      Say('WSM-VTD FAIL step=already-on'#10);
      State := 'VT-d уже ввімкнула прошивка, не чіпаємо';
      Exit;
    end;
  end;
  if (Sagaw and 2) <> 0 then
    Levels := 3
  else
    Levels := 4;

  Aligned := (PtrUInt(@TableRaw[0]) + PageBytes - 1) and not PtrUInt(PageBytes - 1);
  for I := 0 to WsmVtdPages - 1 do
  begin
    Tables.Table[I] := PWsmVtdTable(Aligned + PtrUInt(I) * PageBytes);
    Tables.Phys[I] := Walk(PtrUInt(Tables.Table[I]));
  end;
  Limit := QWord(4) shl 30;
  if RamEnd > Limit then
    Limit := RamEnd;
  if (Sagaw = 0) or not WsmVtdBuild(Tables, Levels, Limit) then
  begin
    Say('WSM-VTD FAIL step=tables'#10);
    State := 'відмова: таблиці';
    Exit;
  end;
  for I := 0 to High(Private_) do
    if not ProtectPages(Walk, Private_[I].Base, Private_[I].Size) then
    begin
      Say('WSM-VTD FAIL step=protect'#10);
      State := 'відмова: захист сторінок';
      Exit;
    end;
  if not ProtectPages(Walk, Aligned, WsmVtdPages * PageBytes) or
     not WsmVtdProtect(Tables, Walk(PtrUInt(ProbePage(2)))) then
  begin
    Say('WSM-VTD FAIL step=protect'#10);
    State := 'відмова: захист сторінок';
    Exit;
  end;

  for I := 0 to Dmar.Units - 1 do
    if not Enable(Offset + Dmar.Registers[I]) then
    begin
      Say('WSM-VTD FAIL step=enable'#10);
      State := 'відмова: увімкнення';
      Exit;
    end;
  Say('WSM-VTD ON=ok'#10);
  State := 'VT-d ok';
  { пробний пристрій стоїть за першим блоком; є лише в QEMU }
  ProbeEdu(Offset + Dmar.Registers[0], Walk);
end;

function WsmVtdState: AnsiString;
begin
  WsmVtdState := State;
end;

end.
