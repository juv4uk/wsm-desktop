{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  H1 (ADR 0033): таблиці ACPI, лише читання. RSDP, XSDT або RSDT, MADT (процесори й IOAPIC),
  HPET і MCFG. Доступ до фізичних адрес дає викликач (TWsmAcpiMap), тому розбір перевіряється
  на байтах із буфера. Кожна таблиця приймається лише з правильною контрольною сумою. Без RTL.
}
unit wsm.acpi;

{$mode objfpc}{$J-}

interface

const
  WSM_ACPI_MAX_TABLE = 1024 * 1024;
  WSM_ACPI_MAX_ENTRIES = 128;

type
  { Повертає вказівник, за яким читаються Length байтів фізичної адреси Phys, або nil. }
  TWsmAcpiMap = function(Phys: QWord; Length: LongWord): PByte;

  TWsmAcpiSummary = record
    Revision: Byte;           { ревізія RSDP: 0 це ACPI 1.0 }
    Tables: LongInt;          { прийняті таблиці зі списку }
    BadTables: LongInt;       { відкинуті: адреса, довжина чи контрольна сума }
    Cpus: LongInt;            { увімкнені або придатні до ввімкнення процесори }
    IoApics: LongInt;
    LapicAddress: QWord;
    IoApicAddress: QWord;     { першого IOAPIC }
    HpetAddress: QWord;       { 0 якщо таблиці HPET нема }
    McfgBase: QWord;          { 0 якщо таблиці MCFG нема }
    Pm1aCnt: Word;            { порт PM1a_CNT з FADT; 0 якщо нема }
  end;

{ False, якщо RSDP або кореневий список недійсні. Окрема погана таблиця лише рахується. }
function WsmAcpiRead(Rsdp: QWord; Map: TWsmAcpiMap; out Summary: TWsmAcpiSummary): Boolean;

implementation

function ReadU32(P: PByte): LongWord;
begin
  Result := LongWord(P[0]) or (LongWord(P[1]) shl 8) or (LongWord(P[2]) shl 16) or
    (LongWord(P[3]) shl 24);
end;

function ReadU64(P: PByte): QWord;
begin
  Result := QWord(ReadU32(P)) or (QWord(ReadU32(P + 4)) shl 32);
end;

function SumsToZero(P: PByte; N: LongWord): Boolean;
var
  I: LongWord;
  Sum: LongWord;
begin
  Sum := 0;
  I := 0;
  while I < N do
  begin
    Sum := (Sum + P[I]) and $FF;
    Inc(I);
  end;
  Result := Sum = 0;
end;

function Signature(P: PByte; A, B, C, D: AnsiChar): Boolean;
begin
  Result := (P[0] = Ord(A)) and (P[1] = Ord(B)) and (P[2] = Ord(C)) and (P[3] = Ord(D));
end;

{ Таблиця за фізичною адресою: спершу заголовок (довжина), далі вся таблиця й сума. }
function OpenTable(Phys: QWord; Map: TWsmAcpiMap; out Table: PByte; out Length: LongWord): Boolean;
var
  Head: PByte;
begin
  Result := False;
  Table := nil;
  Length := 0;
  if Phys = 0 then
    Exit;
  Head := Map(Phys, 36);
  if Head = nil then
    Exit;
  Length := ReadU32(Head + 4);
  if (Length < 36) or (Length > WSM_ACPI_MAX_TABLE) then
    Exit;
  Table := Map(Phys, Length);
  if Table = nil then
    Exit;
  Result := SumsToZero(Table, Length);
end;

procedure ParseMadt(T: PByte; Length: LongWord; var S: TWsmAcpiSummary);
var
  Offset, EntryLength, Flags: LongWord;
  Kind: Byte;
begin
  if Length < 44 then
    Exit;
  S.LapicAddress := ReadU32(T + 36);
  Offset := 44;
  while Offset + 2 <= Length do
  begin
    Kind := T[Offset];
    EntryLength := T[Offset + 1];
    { Нульова чи обрізана довжина зациклила б розбір. }
    if (EntryLength < 2) or (Offset + EntryLength > Length) then
      Exit;
    case Kind of
      0:  { процесор: локальний APIC }
        if EntryLength >= 8 then
        begin
          Flags := ReadU32(T + Offset + 4);
          if (Flags and 3) <> 0 then
            Inc(S.Cpus);
        end;
      1:  { IOAPIC }
        if EntryLength >= 12 then
        begin
          if S.IoApics = 0 then
            S.IoApicAddress := ReadU32(T + Offset + 4);
          Inc(S.IoApics);
        end;
      5:  { 64-бітна адреса локального APIC }
        if EntryLength >= 12 then
          S.LapicAddress := ReadU64(T + Offset + 4);
      9:  { процесор: x2APIC }
        if EntryLength >= 16 then
        begin
          Flags := ReadU32(T + Offset + 8);
          if (Flags and 3) <> 0 then
            Inc(S.Cpus);
        end;
    end;
    Offset := Offset + EntryLength;
  end;
end;

function WsmAcpiRead(Rsdp: QWord; Map: TWsmAcpiMap; out Summary: TWsmAcpiSummary): Boolean;
var
  R, Root, T: PByte;
  RootPhys, Phys: QWord;
  RootLength, TableLength, FullLength: LongWord;
  EntrySize, Count, I: LongInt;
  WantXsdt: Boolean;
begin
  Summary.Revision := 0;
  Summary.Tables := 0;
  Summary.BadTables := 0;
  Summary.Cpus := 0;
  Summary.IoApics := 0;
  Summary.LapicAddress := 0;
  Summary.IoApicAddress := 0;
  Summary.HpetAddress := 0;
  Summary.McfgBase := 0;
  Summary.Pm1aCnt := 0;
  Result := False;
  if (Rsdp = 0) or (Map = nil) then
    Exit;

  R := Map(Rsdp, 20);
  if (R = nil) or not Signature(R, 'R', 'S', 'D', ' ') or not Signature(R + 4, 'P', 'T', 'R', ' ')
    or not SumsToZero(R, 20) then
    Exit;
  Summary.Revision := R[15];
  RootPhys := ReadU32(R + 16);
  WantXsdt := False;
  if Summary.Revision >= 2 then
  begin
    R := Map(Rsdp, 36);
    if R = nil then
      Exit;
    FullLength := ReadU32(R + 20);
    if (FullLength < 36) or (FullLength > 4096) then
      Exit;
    R := Map(Rsdp, FullLength);
    if (R = nil) or not SumsToZero(R, FullLength) then
      Exit;
    if ReadU64(R + 24) <> 0 then
    begin
      RootPhys := ReadU64(R + 24);
      WantXsdt := True;
    end;
  end;

  if not OpenTable(RootPhys, Map, Root, RootLength) then
    Exit;
  if WantXsdt then
  begin
    if not Signature(Root, 'X', 'S', 'D', 'T') then
      Exit;
    EntrySize := 8;
  end
  else
  begin
    if not Signature(Root, 'R', 'S', 'D', 'T') then
      Exit;
    EntrySize := 4;
  end;

  Count := (RootLength - 36) div LongWord(EntrySize);
  if Count > WSM_ACPI_MAX_ENTRIES then
    Count := WSM_ACPI_MAX_ENTRIES;
  for I := 0 to Count - 1 do
  begin
    if EntrySize = 8 then
      Phys := ReadU64(Root + 36 + I * 8)
    else
      Phys := ReadU32(Root + 36 + I * 4);
    if not OpenTable(Phys, Map, T, TableLength) then
    begin
      Inc(Summary.BadTables);
      Continue;
    end;
    Inc(Summary.Tables);
    if Signature(T, 'A', 'P', 'I', 'C') then
      ParseMadt(T, TableLength, Summary)
    else if Signature(T, 'F', 'A', 'C', 'P') then
    begin
      { FADT: PM1a_CNT_BLK — 4-байтний порт за зсувом 64. Потрібен для
        вимкнення через ACPI S5 (задача #1817). }
      if TableLength >= 68 then
        Summary.Pm1aCnt := Word(ReadU32(T + 64) and $FFFF);
    end
    else if Signature(T, 'H', 'P', 'E', 'T') then
    begin
      if TableLength >= 52 then
        Summary.HpetAddress := ReadU64(T + 44);
    end
    else if Signature(T, 'M', 'C', 'F', 'G') then
    begin
      if TableLength >= 60 then
        Summary.McfgBase := ReadU64(T + 44);
    end;
  end;
  Result := True;
end;

end.
