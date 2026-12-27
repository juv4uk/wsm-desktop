{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Журнал виходів гостя на хості: порядок, переповнення кільця, розбір портів. }
program wsm_vmx_journal_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

uses
  wsm.vmx_journal,
  Strings;

var
  J: TWsmVmJournal;
  E: TWsmVmExit;
  Io: TWsmIoAccess;
  Seq: LongWord;
  I: LongInt;
  Checks, Failed: LongInt;

procedure Check(Ok: Boolean; const What: string);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Failed);
    WriteLn('ПРОВАЛ: ', What);
  end;
end;

begin
  WsmJournalReset(J);
  Check(WsmJournalStored(J) = 0, 'порожній журнал');
  Check(not WsmJournalGet(J, 0, E, Seq), 'з порожнього нічого не взяти');

  FillChar(E, SizeOf(E), 0);
  for I := 1 to 3 do
  begin
    E.Reason := WsmExitCpuid;
    E.Rip := I * $100;
    WsmJournalAdd(J, E);
  end;
  Check(WsmJournalStored(J) = 3, 'три записи');
  Check(WsmJournalGet(J, 0, E, Seq) and (Seq = 1) and (E.Rip = $100), 'перший за порядком');
  Check(WsmJournalGet(J, 2, E, Seq) and (Seq = 3) and (E.Rip = $300), 'третій за порядком');
  Check(not WsmJournalGet(J, 3, E, Seq), 'за кінцем порожньо');

  WsmJournalReset(J);
  for I := 1 to WsmJournalCapacity + 5 do
  begin
    E.Rip := I;
    WsmJournalAdd(J, E);
  end;
  Check((J.Total = WsmJournalCapacity + 5) and (WsmJournalStored(J) = WsmJournalCapacity), 'втрату видно');
  Check(WsmJournalGet(J, 0, E, Seq) and (Seq = 6) and (E.Rip = 6), 'найстаріші витіснено');
  Check(WsmJournalGet(J, WsmJournalCapacity - 1, E, Seq) and (E.Rip = WsmJournalCapacity + 5), 'найновіший на місці');

  { out 0x80, al: розмір 1, запис }
  Io := WsmIoDecode($00800000);
  Check((Io.Port = $80) and (Io.Size = 1) and not Io.IsIn and not Io.IsString, 'out у порт 0x80');
  { in eax, dx з порту 0xCF8 }
  Io := WsmIoDecode($0CF8000B);
  Check((Io.Port = $CF8) and (Io.Size = 4) and Io.IsIn and not Io.IsString, 'in із порту 0xCF8');
  Check(WsmIoDecode($00600010).IsString, 'рядковий доступ розпізнано');

  Check(StrComp(WsmExitName(WsmExitRdmsr), 'rdmsr') = 0, 'назва причини');
  Check(StrComp(WsmExitName($80000000 or WsmExitInvalidGuest), 'invalid-guest') = 0, 'старший біт не заважає');

  if Failed <> 0 then
  begin
    WriteLn('VMX-JOURNAL: провалів ', Failed, ' з ', Checks);
    Halt(1);
  end;
  WriteLn('VMX-JOURNAL=PASS checks=', Checks);
end.
