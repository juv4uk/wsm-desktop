{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Журнал виходів гостя: що гість робив і де. Чистий модуль без заліза, тому
  перевіряється на хості. Кільце тримає останні WsmJournalCapacity записів, а
  лічильник пам'ятає, скільки їх було всього: втрата видна, а не мовчазна. }
unit wsm.vmx_journal;
{$mode fpc}{$J-}{$CODEPAGE UTF8}

interface

const
  WsmJournalCapacity = 64;

  { Базові причини виходу VMX (Intel SDM, додаток C). }
  WsmExitException = 0;
  WsmExitTripleFault = 2;
  WsmExitCpuid = 10;
  WsmExitHlt = 12;
  WsmExitCrAccess = 28;
  WsmExitIo = 30;
  WsmExitRdmsr = 31;
  WsmExitWrmsr = 32;
  WsmExitInvalidGuest = 33;
  WsmExitMonitorTrap = 37;      { вихід після однієї команди }
  WsmExitEptViolation = 48;
  WsmExitPreemption = 52;       { вийшов час гостя (сторож) }

type
  TWsmVmExit = record
    Reason: LongWord;
    Rip: QWord;
    Qualification: QWord;
    Rax, Rcx, Rdx: QWord;      { регістри гостя в мить виходу }
    GuestPhys: QWord;          { фізична адреса для порушення EPT }
    Width: Byte;               { доступ до сторожової: байтів; 0 невідомо }
    Value: QWord;              { що прочитано чи записано }
  end;

  TWsmVmJournal = record
    Total: LongWord;
    Items: array[0..WsmJournalCapacity - 1] of TWsmVmExit;
  end;

  { Кваліфікація виходу через порт вводу-виводу. }
  TWsmIoAccess = record
    Port: Word;
    Size: Byte;                { 1, 2 або 4 байти }
    IsIn, IsString: Boolean;
  end;

procedure WsmJournalReset(var J: TWsmVmJournal);
procedure WsmJournalAdd(var J: TWsmVmJournal; const E: TWsmVmExit);
function WsmJournalStored(const J: TWsmVmJournal): LongWord;
{ Index від 0 (найстаріший збережений). Seq отримує номер події з 1. }
function WsmJournalGet(const J: TWsmVmJournal; Index: LongWord;
  var E: TWsmVmExit; var Seq: LongWord): Boolean;
function WsmExitName(Reason: LongWord): PAnsiChar;
function WsmIoDecode(Qualification: QWord): TWsmIoAccess;

implementation

procedure WsmJournalReset(var J: TWsmVmJournal);
begin
  FillChar(J, SizeOf(J), 0);
end;

procedure WsmJournalAdd(var J: TWsmVmJournal; const E: TWsmVmExit);
begin
  J.Items[J.Total mod WsmJournalCapacity] := E;
  Inc(J.Total);
end;

function WsmJournalStored(const J: TWsmVmJournal): LongWord;
begin
  if J.Total < WsmJournalCapacity then
    WsmJournalStored := J.Total
  else
    WsmJournalStored := WsmJournalCapacity;
end;

function WsmJournalGet(const J: TWsmVmJournal; Index: LongWord;
  var E: TWsmVmExit; var Seq: LongWord): Boolean;
var
  First: LongWord;
begin
  FillChar(E, SizeOf(E), 0);
  Seq := 0;
  if Index >= WsmJournalStored(J) then
    Exit(False);
  First := J.Total - WsmJournalStored(J);
  Seq := First + Index + 1;
  E := J.Items[(First + Index) mod WsmJournalCapacity];
  WsmJournalGet := True;
end;

function WsmExitName(Reason: LongWord): PAnsiChar;
begin
  case Reason and $FFFF of
    WsmExitTripleFault: WsmExitName := 'triple-fault';
    WsmExitCpuid: WsmExitName := 'cpuid';
    WsmExitHlt: WsmExitName := 'hlt';
    WsmExitPreemption: WsmExitName := 'timeout';
    WsmExitCrAccess: WsmExitName := 'cr';
    WsmExitIo: WsmExitName := 'io';
    WsmExitRdmsr: WsmExitName := 'rdmsr';
    WsmExitWrmsr: WsmExitName := 'wrmsr';
    WsmExitInvalidGuest: WsmExitName := 'invalid-guest';
    WsmExitException: WsmExitName := 'exception';
    WsmExitEptViolation: WsmExitName := 'ept';
  else
    WsmExitName := 'other';
  end;
end;

function WsmIoDecode(Qualification: QWord): TWsmIoAccess;
begin
  WsmIoDecode.Size := (Qualification and 7) + 1;
  WsmIoDecode.IsIn := (Qualification and 8) <> 0;
  WsmIoDecode.IsString := (Qualification and 16) <> 0;
  WsmIoDecode.Port := (Qualification shr 16) and $FFFF;
end;

end.
