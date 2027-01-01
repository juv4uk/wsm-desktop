{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Журнал зонда пробної USB-збірки: що чути від заліза перед стартом ядра. Дописує
  ZOND.TXT на той самий том, з якого завантажилися, і на інші томи лише тоді, коли
  файл ZOND.TXT там уже лежить (людина сама позначила том: так журнал не губиться,
  коли образ запущено з віртуального диска, як у Ventoy). Залізо
  лише читає; до Intel ME йде один запит версії (wsm.heci). Серійних номерів,
  адрес мережі та UUID у журналі немає. }

type
  TEfiTime = record
    Year: Word;
    Month, Day, Hour, Minute, Second, Pad1: Byte;
    Nanosecond: LongWord;
    TimeZone: SmallInt;
    Daylight, Pad2: Byte;
  end;
  TGetTime = function(var Time: TEfiTime; Caps: Pointer): TStatus; ms_abi_default;
  TGetVariable = function(Name: PWideChar; const Guid: TGuid_; Attributes: PLongWord;
    var Size: PtrUInt; Data: Pointer): TStatus; ms_abi_default;
  PRuntime = ^TRuntime;
  TRuntime = record
    Header: array[0..2] of QWord;
    GetTime: TGetTime;
    SetTime, GetWakeup, SetWakeup, SetMap, ConvertPointer: Pointer;
    GetVariable: TGetVariable;
  end;
  TFileWrite = function(This: PFile; var Size: PtrUInt; Buffer: Pointer): TStatus; ms_abi_default;
  TFileClose = function(This: PFile): TStatus; ms_abi_default;

const
  GuidProbe: TGuid_ = (A: $3A1F9C2E; B: $7B44; C: $4E1A; D: ($9D, $6C, $1E, $2F, $8A, $53, $C0, $77));
  GuidGlobal: TGuid_ = (A: $8BE4DF61; B: $93CA; C: $11D2; D: ($AA, $0D, $00, $E0, $98, $03, $2B, $8C));
  ZondName: array[0..8] of WideChar = ('Z', 'O', 'N', 'D', '.', 'T', 'X', 'T', #0);
  ProbeName: array[0..12] of WideChar = ('W', 's', 'm', 'P', 'r', 'o', 'b', 'e', 'D', 'a', 't', 'a', #0);
  SecureName: array[0..10] of WideChar = ('S', 'e', 'c', 'u', 'r', 'e', 'B', 'o', 'o', 't', #0);

var
  Journal: array[0..4095] of Byte;
  JournalLen: PtrUInt = 0;

procedure J(Text: PAnsiChar);
begin
  while (Text^ <> #0) and (JournalLen < SizeOf(Journal)) do
  begin
    Journal[JournalLen] := Byte(Text^);
    Inc(JournalLen);
    Inc(Text);
  end;
end;

{ Число за основою 10 чи 16, щонайменше Width цифр. }
procedure JNum(Value: QWord; Base, Width: LongWord);
var
  Digits: array[0..24] of AnsiChar;
  At: LongInt;
begin
  At := 23;
  Digits[24] := #0;
  repeat
    Digits[At] := PAnsiChar('0123456789ABCDEF')[Value mod Base];
    Value := Value div Base;
    Dec(At);
  until (Value = 0) and (23 - At >= LongInt(Width));
  J(@Digits[At + 1]);
end;

procedure JHex(Value: QWord);
begin
  J('0x');
  JNum(Value, 16, 1);
end;

procedure CpuId(Leaf: LongWord; var A, B, C, D: LongWord);
var
  Regs: array[0..3] of LongWord;
  P: Pointer;
begin
  P := @Regs;
  asm
    push rbx
    mov eax, Leaf
    xor ecx, ecx
    cpuid
    mov r8, P
    mov [r8], eax
    mov [r8+4], ebx
    mov [r8+8], ecx
    mov [r8+12], edx
    pop rbx
  end ['rax', 'rcx', 'rdx', 'r8'];
  A := Regs[0];
  B := Regs[1];
  C := Regs[2];
  D := Regs[3];
end;

function RdMsr(Index: LongWord): QWord;
var
  Lo, Hi: LongWord;
begin
  asm
    mov ecx, Index
    rdmsr
    mov Lo, eax
    mov Hi, edx
  end ['rax', 'rcx', 'rdx'];
  RdMsr := (QWord(Hi) shl 32) or Lo;
end;

var
  MeBar: PtrUInt;

function MeRead(Context: Pointer; Offset: LongWord): LongWord;
begin
  MeRead := PLongWord(MeBar + Offset)^;
end;

procedure MeWrite(Context: Pointer; Offset, Value: LongWord);
begin
  PLongWord(MeBar + Offset)^ := Value;
end;

procedure MePause(Context: Pointer);
begin
  Boot^.Stall(10);
end;

procedure JournalFirmwareProbe(Runtime: PRuntime);
var
  Data: array[0..63] of Byte;
  Size: PtrUInt;
begin
  Size := SizeOf(Data);
  if (Runtime^.GetVariable(@ProbeName[0], GuidProbe, nil, Size, @Data) <> 0) or (Size <> 52) then
  begin
    J('зонд у прошивці: немає'#13#10);
    Exit;
  end;
  J('зонд у прошивці: завантажень після першого ');
  JNum(PLongWord(@Data[48])^, 10, 1);
  J(', мікрокод ');
  JHex(PLongWord(@Data[32])^);
  J(', Boot Guard ');
  JHex(Unaligned(PQWord(@Data[36])^));
  J(', TSC за 100 мс ');
  JNum(Unaligned(PQWord(@Data[24])^), 10, 1);
  J(#13#10);
end;

procedure JournalProcessor;
var
  A, B, C, D, Signature, Vendor: LongWord;
  Under: Boolean;
begin
  CpuId(0, A, Vendor, C, D);
  CpuId(1, Signature, B, C, D);
  Under := (C and LongWord($80000000)) <> 0;
  J('процесор: CPUID ');
  JHex(Signature);
  J(', VT-x ');
  if (C and (1 shl 5)) <> 0 then J('є') else J('немає');
  if Under then
    J(', над нами гіпервізор')
  else
    J(', гіпервізора над нами немає');
  J(#13#10);
  { Регістри моделі лише на справжньому Intel: деінде читання дає виняток. }
  if Under or (Vendor <> $756E6547) or ((Signature shr 8) and $F <> 6) then
    Exit;
  J('MSR: мікрокод ');
  JHex(RdMsr($8B) shr 32);
  J(', Boot Guard ');
  JHex(RdMsr($13A));
  J(', FEATURE_CONTROL ');
  JHex(RdMsr($3A));
  J(#13#10);
end;

procedure JournalPci;
var
  Bus, Dev, Func, Id, ClassReg: LongWord;
begin
  for Bus := 0 to 7 do
    for Dev := 0 to 31 do
      for Func := 0 to 7 do
      begin
        Id := WsmPciPortRead32(Bus, Dev, Func, 0);
        if (Id and $FFFF) = $FFFF then
          Continue;
        ClassReg := WsmPciPortRead32(Bus, Dev, Func, 8);
        if (ClassReg shr 24) <> 3 then
          Continue;
        J('відеокарта ');
        JNum(Bus, 16, 2); J(':'); JNum(Dev, 16, 2); J('.'); JNum(Func, 16, 1);
        J(' ');
        JNum(Id and $FFFF, 16, 4); J(':'); JNum(Id shr 16, 16, 4);
        J(#13#10);
      end;
end;

procedure JournalScreen;
type
  PGop = ^TGop;
var
  Iface: Pointer;
  G: PGop;
  Info: PModeInfo;
  InfoSize: PtrUInt;
  Number, W, H: LongWord;
begin
  Iface := nil;
  if Boot^.LocateProtocol(GuidGop, nil, Iface) <> 0 then
    Exit;
  G := PGop(Iface);
  J('екран: ');
  JNum(G^.Mode^.Info^.Width, 10, 1); J('x'); JNum(G^.Mode^.Info^.Height, 10, 1);
  J(', EDID монітора: ');
  if NativeSize(W, H) then
  begin
    JNum(W, 10, 1); J('x'); JNum(H, 10, 1);
  end
  else
    J('немає');
  J(#13#10'режими прошивки:');
  Number := 0;
  while Number < G^.Mode^.MaxMode do
  begin
    Info := nil;
    if (G^.QueryMode(Iface, Number, InfoSize, Info) = 0) and (Info <> nil) then
    begin
      J(' '); JNum(Info^.Width, 10, 1); J('x'); JNum(Info^.Height, 10, 1);
    end;
    Inc(Number);
  end;
  J(#13#10);
end;

{ Права на ділянки мікросхеми BIOS: другий доказ щодо захисту ME. Регістри SPI
  (00:1F.5) лише читаємо: HSFSTS +04, FRACC +50, FREG0.. +54. }
procedure JournalSpi;
var
  Bar: PtrUInt;
  Status, Access_, Region: LongWord;
  I: LongInt;

  procedure Right(Bit_: LongWord);
  begin
    if (Access_ and (LongWord(1) shl Bit_)) <> 0 then J('так') else J('ні');
  end;

begin
  { Прошивка зазвичай ховає цей пристрій, віддаючи FFFF замість номерів, але
    вікно регістрів лишається (так його читає й flashrom). Тому номерів не питаємо. }
  Bar := WsmPciPortRead32(0, $1F, 5, $10) and LongWord($FFFFF000);
  J('SPI: 00:1F.5 номер ');
  JHex(WsmPciPortRead32(0, $1F, 5, 0));
  J(', вікно ');
  JHex(Bar);
  J(#13#10);
  if (Bar = 0) or (Bar = LongWord($FFFFF000)) or (PLongWord(Bar + $04)^ = $FFFFFFFF) then
  begin
    J('SPI: регістрів не видно'#13#10);
    Exit;
  end;
  Status := PLongWord(Bar + $04)^;
  Access_ := PLongWord(Bar + $50)^;
  J('SPI: HSFSTS '); JHex(Status);
  J(', FRACC '); JHex(Access_);
  J(#13#10'ділянки:');
  for I := 0 to 2 do
  begin
    Region := PLongWord(Bar + $54 + PtrUInt(I) * 4)^;
    case I of
      0: J(' дескриптор ');
      1: J(', BIOS ');
    else
      J(', ME ');
    end;
    JHex(QWord(Region and $7FFF) shl 12);
    J('-');
    JHex((QWord((Region shr 16) and $7FFF) shl 12) or $FFF);
  end;
  J(#13#10'процесор може писати: дескриптор ');
  Right(8);
  J(', BIOS ');
  Right(9);
  J(', ME ');
  Right(10);
  J(#13#10'процесор може читати ME: ');
  Right(2);
  J(#13#10);
end;

procedure JournalDisks(Info: PByte);
var
  I: LongWord;
  At: PByte;
begin
  for I := 1 to PLongWord(Info + FwDisksAt + 4)^ do
  begin
    At := Info + FwDisksAt + 8 + PtrUInt(I - 1) * FwDiskBytes;
    J('диск: ');
    J(PAnsiChar(At + 16));
    J(', ');
    JNum(PQWord(At)^ shr 11, 10, 1);
    J(' МіБ'#13#10);
  end;
end;

procedure JournalMe;
const
  Offsets: array[0..5] of LongWord = ($40, $48, $60, $64, $68, $6C);
var
  I: LongInt;
  Io: TWsmHeciIo;
  Version: TWsmMeVersion;
  Status: TWsmHeciStatus;
  Bar: QWord;
begin
  if ((WsmPciPortRead32(0, $16, 0, 0) and $FFFF) <> $8086) or
     ((WsmPciPortRead32(0, $16, 0, 8) shr 16) <> $0780) then
  begin
    J('ME: пристрою 00:16.0 немає'#13#10);
    Exit;
  end;
  J('ME: HFSTS1..6');
  for I := 0 to 5 do
  begin
    J(' ');
    JHex(WsmPciPortRead32(0, $16, 0, Offsets[I]));
  end;
  J(#13#10);
  Bar := WsmPciPortRead32(0, $16, 0, $10);
  Bar := (Bar and QWord($FFFFFFF0)) or (QWord(WsmPciPortRead32(0, $16, 0, $14)) shl 32);
  if (Bar = 0) or ((WsmPciPortRead32(0, $16, 0, 4) and 2) = 0) then
  begin
    J('ME: вікно HECI вимкнене, версію не питали'#13#10);
    Exit;
  end;
  MeBar := Bar;
  Io.Context := nil;
  Io.Read := @MeRead;
  Io.Write := @MeWrite;
  Io.Pause := @MePause;
  Io.Polls := 50000;
  Status := WsmHeciFirmwareVersion(Io, Version);
  if Status <> heciOk then
  begin
    J('ME: версії немає, крок відмови ');
    JNum(Ord(Status), 10, 1);
    J(#13#10);
    Exit;
  end;
  J('ME: версія ');
  JNum(Version.Major, 10, 1); J('.'); JNum(Version.Minor, 10, 1); J('.');
  JNum(Version.Hotfix, 10, 1); J('.'); JNum(Version.Build, 10, 1);
  J(#13#10);
end;

{ Дописати блок у ZOND.TXT на томі пристрою. Create: чи заводити файл, якого нема. }
function JournalTo(Device: Pointer; Create: Boolean): Boolean;
var
  Fs: ^TSimpleFs;
  Volume, F: PFile;
  Iface: Pointer;
  Size: PtrUInt;
  Mode: QWord;
begin
  JournalTo := False;
  Iface := nil;
  if Boot^.HandleProtocol(Device, GuidSimpleFs, Iface) <> 0 then
    Exit;
  Fs := Iface;
  Volume := nil;
  if Fs^.OpenVolume(Fs, Volume) <> 0 then
    Exit;
  F := nil;
  Mode := 3;                                     { читати й писати }
  if Create then
    Mode := Mode or QWord($8000000000000000);
  if Volume^.Open(Volume, F, @ZondName[0], Mode, 0) <> 0 then
    Exit;
  F^.SetPosition(F, High(QWord));                { у кінець файлу }
  Size := JournalLen;
  JournalTo := (TFileWrite(F^.Write)(F, Size, @Journal) = 0) and (Size = JournalLen);
  JournalTo := (TFileClose(F^.Close)(F) = 0) and JournalTo;
end;

{ Свій том і всі позначені. Повертає, скільки томів прийняли запис. }
function JournalSave(Image: Pointer): LongWord;
var
  Loaded: ^TLoadedImage;
  Iface: Pointer;
  Handles: PPointer;
  Count, I: PtrUInt;
begin
  JournalSave := 0;
  Iface := nil;
  if Boot^.HandleProtocol(Image, GuidLoadedImage, Iface) <> 0 then
    Exit;
  Loaded := Iface;
  if JournalTo(Loaded^.Device, True) then
    Inc(JournalSave);
  Count := 0;
  Handles := nil;
  if TLocateHandles(Boot^.LocateHandleBuffer)(2, GuidSimpleFs, nil, Count, Handles) <> 0 then
    Exit;
  for I := 1 to Count do
    if (Handles[I - 1] <> Loaded^.Device) and JournalTo(Handles[I - 1], False) then
      Inc(JournalSave);
end;

procedure WriteZondJournal(Image: Pointer; Info: PByte; MemoryTop: QWord; DriveUsb: Boolean);
var
  Runtime: PRuntime;
  Time: TEfiTime;
  Value: Byte;
  Size: PtrUInt;
begin
  Runtime := PRuntime(System_^.RuntimeServices);
  J('=== ');
  if Runtime^.GetTime(Time, nil) = 0 then
  begin
    JNum(Time.Year, 10, 4); J('-'); JNum(Time.Month, 10, 2); J('-'); JNum(Time.Day, 10, 2);
    J(' '); JNum(Time.Hour, 10, 2); J(':'); JNum(Time.Minute, 10, 2); J(':');
    JNum(Time.Second, 10, 2);
  end;
  J(' за годинником плати ==='#13#10);
  if DriveUsb then
    J('вибір: Вишня керує USB'#13#10)
  else
    J('вибір: лише огляд'#13#10);
  JournalFirmwareProbe(Runtime);
  JournalProcessor;
  Size := 1;
  if Runtime^.GetVariable(@SecureName[0], GuidGlobal, nil, Size, @Value) = 0 then
  begin
    J('Secure Boot: ');
    if Value = 1 then J('увімкнений') else J('вимкнений');
    J(#13#10);
  end;
  J('найвища адреса пам''яті: ');
  JNum(MemoryTop shr 20, 10, 1);
  J(' МіБ'#13#10);
  JournalPci;
  JournalScreen;
  JournalDisks(Info);
  JournalMe;
  JournalSpi;
  J(#13#10);
  case JournalSave(Image) of
    0: Say('ZOND: journal NOT written');
    1: Say('ZOND: journal written to 1 volume');
  else
    Say('ZOND: journal written to 2+ volumes');
  end;
end;
