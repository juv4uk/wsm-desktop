{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  H1 (ADR 0033): таблиці ACPI, лише читання. RSDP, XSDT або RSDT, MADT (процесори й IOAPIC),
  HPET і MCFG. Доступ до фізичних адрес дає викликач (TWsmAcpiMap), тому розбір перевіряється
  на байтах із буфера. Кожна таблиця приймається лише з правильною контрольною сумою. Без RTL.
}
unit wsm.acpi;

{$mode fpc}{$J-}{$CODEPAGE UTF8}

interface

const
  WSM_ACPI_MAX_TABLE = 1024 * 1024;
  WSM_ACPI_MAX_ENTRIES = 128;

type
  { Повертає вказівник, за яким читаються Length байтів фізичної адреси Phys, або nil. }
  TWsmAcpiMap = function(Phys: QWord; Length: LongWord): PByte;

  TWsmAcpiPowerInfo = record
    ShutdownValid: Boolean;
    Pm1aControlPort: Word;
    Pm1bControlPort: Word;
    Pm1ControlLength: Byte;
    SleepTypeA: Byte;
    SleepTypeB: Byte;
    ResetValid: Boolean;
    ResetPort: Word;
    ResetValue: Byte;
    { Крок, на якому розбір FADT спинився. 0 — успіх; значення мають сенс
      лише для журналу завантаження, щоб відмова живлення не була німою. }
    FailStep: Byte;
  end;

  TWsmAcpiSummary = record
    Revision: Byte;
    Tables: LongInt;
    BadTables: LongInt;
    Cpus: LongInt;
    IoApics: LongInt;
    LapicAddress: QWord;
    IoApicAddress: QWord;
    HpetAddress: QWord;
    McfgBase: QWord;
    DmarAddress: QWord;      { таблиця IOMMU; 0, коли нема }
    Power: TWsmAcpiPowerInfo;
  end;

{ False, якщо RSDP або кореневий список недійсні. Окрема погана таблиця лише рахується. }
function WsmAcpiRead(Rsdp: QWord; Map: TWsmAcpiMap; var Summary: TWsmAcpiSummary): Boolean;

implementation

function ReadU16(P: PByte): Word;
begin
  ReadU16 := Word(P[0]) or (Word(P[1]) shl 8);
end;

function ReadU32(P: PByte): LongWord;
begin
  ReadU32 := LongWord(P[0]) or (LongWord(P[1]) shl 8) or (LongWord(P[2]) shl 16) or
    (LongWord(P[3]) shl 24);
end;

function ReadU64(P: PByte): QWord;
begin
  ReadU64 := QWord(ReadU32(P)) or (QWord(ReadU32(P + 4)) shl 32);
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
  SumsToZero := Sum = 0;
end;

function Signature(P: PByte; A, B, C, D: AnsiChar): Boolean;
begin
  Signature := (P[0] = Ord(A)) and (P[1] = Ord(B)) and (P[2] = Ord(C)) and (P[3] = Ord(D));
end;

{ Таблиця за фізичною адресою: спершу заголовок (довжина), далі вся таблиця й сума. }
function OpenTable(Phys: QWord; Map: TWsmAcpiMap; var Table: PByte; var Length: LongWord): Boolean;
var
  Head: PByte;
begin
  OpenTable := False;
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
  OpenTable := SumsToZero(Table, Length);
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

{ Conservative static AML subset: a unique Name (_S5_, Package(...)).
  This is deliberately not an AML interpreter; unknown encodings are rejected. }
function DecodeAmlInteger(P: PByte; Limit: LongWord; var Offset: LongWord;
  var Value: Byte): Boolean;
var
  Raw: QWord;
  Need, I: LongWord;
  Opcode: Byte;
begin
  DecodeAmlInteger := False;
  Value := 0;
  if Offset >= Limit then Exit;
  Opcode := P[Offset];
  Raw := 0;
  case Opcode of
    $00: begin Raw := 0; Need := 1; end;
    $01: begin Raw := 1; Need := 1; end;
    $0A: Need := 2;
    $0B: Need := 3;
    $0C: Need := 5;
    $0E: Need := 9;
  else
    Exit;
  end;
  if Need > Limit - Offset then Exit;
  case Opcode of
    $0A: Raw := P[Offset + 1];
    $0B: Raw := ReadU16(P + Offset + 1);
    $0C: Raw := ReadU32(P + Offset + 1);
    $0E:
      begin
        Raw := 0;
        for I := 0 to 7 do
          Raw := Raw or (QWord(P[Offset + 1 + I]) shl (I * 8));
      end;
  end;
  if Raw > 7 then Exit;
  Value := Byte(Raw);
  Inc(Offset, Need);
  DecodeAmlInteger := True;
end;

function DecodePackageEnd(P: PByte; DataLength: LongWord; var Offset: LongWord;
  var PackageEnd: LongWord): Boolean;
var
  Start, Follow, I: LongWord;
  Lead: Byte;
  Encoded: QWord;
begin
  DecodePackageEnd := False;
  PackageEnd := 0;
  if Offset >= DataLength then Exit;
  Start := Offset;
  Lead := P[Offset];
  Follow := Lead shr 6;
  Inc(Offset);
  if Follow = 0 then
    Encoded := Lead and $3F
  else
  begin
    Encoded := Lead and $0F;
    if Follow > DataLength - Offset then Exit;
    I := 0;
    while I < Follow do
    begin
      Encoded := Encoded or (QWord(P[Offset]) shl (4 + I * 8));
      Inc(Offset);
      Inc(I);
    end;
  end;
  if (Encoded < Offset - Start) or (Encoded > DataLength - Start) then Exit;
  PackageEnd := Start + LongWord(Encoded);
  DecodePackageEnd := True;
end;

function ReadStaticS5(P: PByte; DataLength: LongWord; var TypeA, TypeB: Byte): Boolean;
var
  I, NameOffset, Offset, PackageEnd: LongWord;
  Elements: Byte;
  Found: Boolean;
begin
  ReadStaticS5 := False;
  TypeA := 0;
  TypeB := 0;
  Found := False;
  I := 0;
  while I < DataLength do
  begin
    if P[I] = $08 then
    begin
      NameOffset := I + 1;
      if NameOffset < DataLength then
        if P[NameOffset] = $5C then Inc(NameOffset);
      if NameOffset <= DataLength then
        if DataLength - NameOffset >= 4 then
          if (P[NameOffset] = Ord('_')) and (P[NameOffset + 1] = Ord('S')) and
             (P[NameOffset + 2] = Ord('5')) and (P[NameOffset + 3] = Ord('_')) then
          begin
            if Found then Exit;
            Found := True;
            Offset := NameOffset + 4;
            if Offset >= DataLength then Exit;
            { ACPI описує _S5 як Package із двох чисел, але частина
              прошивок (зокрема таблиці QEMU) подає його одним числом.
              Обидві форми несуть той самий SLP_TYP, тому приймаємо обидві. }
            if P[Offset] = $0A then
            begin
              if Offset + 1 >= DataLength then Exit;
              TypeA := P[Offset + 1];
              TypeB := 0;
              I := Offset + 2;
              Continue;
            end;
            if P[Offset] = $00 then
            begin
              TypeA := 0;
              TypeB := 0;
              I := Offset + 1;
              Continue;
            end;
            if P[Offset] <> $12 then Exit;
            Inc(Offset);
            if not DecodePackageEnd(P, DataLength, Offset, PackageEnd) then Exit;
            if Offset >= PackageEnd then Exit;
            Elements := P[Offset];
            Inc(Offset);
            if Elements < 2 then Exit;
            if not DecodeAmlInteger(P, PackageEnd, Offset, TypeA) then Exit;
            if not DecodeAmlInteger(P, PackageEnd, Offset, TypeB) then Exit;
            I := PackageEnd;
            Continue;
          end;
    end;
    Inc(I);
  end;
  ReadStaticS5 := Found;
end;

function GasPort8(P: PByte; var Port: Word): Boolean;
var
  Address: QWord;
begin
  GasPort8 := False;
  Port := 0;
  if (P[0] <> 1) or (P[1] <> 8) or (P[2] <> 0) or (P[3] > 1) then Exit;
  Address := ReadU64(P + 4);
  if (Address = 0) or (Address > $FFFF) then Exit;
  Port := Word(Address);
  GasPort8 := True;
end;

function GasPort16(P: PByte; var Port: Word): Boolean;
var
  Address: QWord;
begin
  GasPort16 := False;
  Port := 0;
  if (P[0] <> 1) or (P[1] <> 16) or (P[2] <> 0) or
     not ((P[3] = 0) or (P[3] = 2)) then Exit;
  Address := ReadU64(P + 4);
  if (Address = 0) or (Address > $FFFE) then Exit;
  Port := Word(Address);
  GasPort16 := True;
end;

procedure ParseFadt(T: PByte; TableLength: LongWord; Map: TWsmAcpiMap;
  var Power: TWsmAcpiPowerInfo);
var
  DsdtAddress: QWord;
  Pm1a, Pm1b: LongWord;
  Dsdt: PByte;
  DsdtLength: LongWord;
  TypeA, TypeB: Byte;
begin
  Power := Default(TWsmAcpiPowerInfo);
  if TableLength < 90 then begin Power.FailStep := 1; Exit; end;

  if TableLength >= 129 then
    if ReadU64(T + 120) <> 0 then
      if GasPort8(T + 116, Power.ResetPort) then
      begin
        Power.ResetValue := T[128];
        Power.ResetValid := True;
      end;

  if T[89] <> 2 then begin Power.FailStep := 2; Exit; end;
  Pm1a := ReadU32(T + 64);
  Pm1b := ReadU32(T + 68);
  if (TableLength >= 184) and (ReadU64(T + 176) <> 0) then
  begin
    if not GasPort16(T + 172, Power.Pm1aControlPort) then
    begin
      Power.FailStep := 3;
      Exit;
    end;
    Pm1a := Power.Pm1aControlPort;
  end
  else
  begin
    if (Pm1a = 0) or (Pm1a > $FFFE) then
    begin
      Power.FailStep := 3;
      Exit;
    end;
    Power.Pm1aControlPort := Word(Pm1a);
  end;

  if (TableLength >= 196) and (ReadU64(T + 188) <> 0) then
  begin
    if not GasPort16(T + 184, Power.Pm1bControlPort) then
    begin
      Power.FailStep := 4;
      Exit;
    end;
    Pm1b := Power.Pm1bControlPort;
  end
  else if Pm1b <> 0 then
  begin
    if Pm1b > $FFFE then
    begin
      Power.FailStep := 4;
      Exit;
    end;
    Power.Pm1bControlPort := Word(Pm1b);
  end;
  if (Power.Pm1bControlPort <> 0) and
     (Power.Pm1bControlPort = Power.Pm1aControlPort) then
  begin
    Power.FailStep := 5;
    Exit;
  end;

  DsdtAddress := ReadU32(T + 40);
  if TableLength >= 148 then
    if ReadU64(T + 140) <> 0 then
      DsdtAddress := ReadU64(T + 140);
  if (DsdtAddress = 0) or
     not OpenTable(DsdtAddress, Map, Dsdt, DsdtLength) then
  begin
    Power.FailStep := 6;
    Exit;
  end;
  if not Signature(Dsdt, 'D', 'S', 'D', 'T') then
  begin
    Power.FailStep := 7;
    Exit;
  end;
  if not ReadStaticS5(Dsdt + 36, DsdtLength - 36, TypeA, TypeB) then
  begin
    Power.FailStep := 8;
    Exit;
  end;

  Power.Pm1ControlLength := T[89];
  Power.SleepTypeA := TypeA;
  Power.SleepTypeB := TypeB;
  Power.ShutdownValid := True;
end;

function WsmAcpiRead(Rsdp: QWord; Map: TWsmAcpiMap; var Summary: TWsmAcpiSummary): Boolean;
var
  R, Root, T: PByte;
  RootPhys, Phys: QWord;
  RootLength, TableLength, FullLength: LongWord;
  EntrySize, Count, I: LongInt;
  WantXsdt, FadtSeen, PowerAmbiguous: Boolean;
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
  Summary.DmarAddress := 0;
  Summary.Power := Default(TWsmAcpiPowerInfo);
  FadtSeen := False;
  PowerAmbiguous := False;
  WsmAcpiRead := False;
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
    else if Signature(T, 'H', 'P', 'E', 'T') then
    begin
      if TableLength >= 52 then
        Summary.HpetAddress := ReadU64(T + 44);
    end
    else if Signature(T, 'M', 'C', 'F', 'G') then
    begin
      if TableLength >= 60 then
        Summary.McfgBase := ReadU64(T + 44);
    end
    else if Signature(T, 'D', 'M', 'A', 'R') then
      Summary.DmarAddress := Phys
    else if Signature(T, 'F', 'A', 'C', 'P') then
    begin
      if FadtSeen then
      begin
        Summary.Power := Default(TWsmAcpiPowerInfo);
        PowerAmbiguous := True;
      end
      else
      begin
        FadtSeen := True;
        if not PowerAmbiguous then
          ParseFadt(T, TableLength, Map, Summary.Power);
      end;
    end;
  end;
  WsmAcpiRead := True;
end;

end.
