{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  wsm-partition, FPC edition: build a disk layout, or refuse with a reason.

  This unit PLANS. It never runs sgdisk, never opens a block device, and never
  writes anything. `commands' are printed as data; the caller decides whether to
  execute them, and the caller is Python, which has the consent chain.

  Refusal order is copied from wsm_install/partition.py because order carries
  meaning: the cheapest and most dangerous checks come first, so a caller
  reading only the first error still learns the most important thing.

  Two refusals that exist for reasons easy to lose in a port:
    * `holds_running_system' - the disk we booted from is never a target;
    * acknowledgement must name EXACTLY the device. Absence of a discovered
      filesystem is not consent to erase the disk: --zap-all replaces the
      partition table whether or not we recognised what was on it.
}
program wsm_partition;

{$mode fpc}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes
{$IFDEF WSM_WASI}
  , fpwidestring
{$ELSE}
  , cwstring
{$ENDIF}
  , wsm_utf8_locale;

const
  EspMib = 512;
  BiosBootMib = 1;
  MinRootMib = 12 * 1024;
  SizeTolerancePercent = 2;

type
  TDisk = record
    Path: string;
    SizeBytes: Int64;
    HoldsRunningSystem: Boolean;
  end;

  TPartition = record
    Number: LongInt;
    StartMib: LongInt;
    EndMib: LongInt;      { 0 means "to the end of the disk" }
    TypeCode: string;
    Name: string;
    Role: string;
  end;

  { Невід'ємний точний дріб. Знаменник ненульовий, пара скорочується
    у RationalMake. Без рухомої коми й проміжного округлення. }
  TRational = record
    Numerator: QWord;
    Denominator: QWord;
  end;

  TRationalRoundMode = (rrmDown, rrmUp, rrmNearest);

  TLayout = record
    Firmware: string;
    DiskPath: string;
    DiskSizeBytes: Int64;
    Parts: array of TPartition;
  end;

procedure Refuse(const Code, Message: string);
begin
  WriteLn(StdErr, 'refused:', Code, ': ', Message);
  Halt(10);
end;

function ParsePositiveInt64(const OptionName, Value: string): Int64;
begin
  if (not TryStrToInt64(Value, ParsePositiveInt64)) or (ParsePositiveInt64 <= 0) then
  begin
    WriteLn(StdErr, 'wsm-partition: ', OptionName,
      ' must be a positive decimal integer, got ''', Value, '''');
    Halt(2);
  end;
end;

{ Whole block devices only. A partition (nvme0n1p1, sda1) or an image file is
  never a valid target, and guessing would erase the wrong thing. }
function IsWholeBlockDevice(const Path: string): Boolean;
var
  Base: string;
  I: LongInt;
  Digits: Boolean;
begin
  IsWholeBlockDevice := False;
  if Copy(Path, 1, 5) <> '/dev/' then
    Exit;
  Base := Copy(Path, 6, Length(Path) - 5);
  if Base = '' then
    Exit;

  { sdX / vdX / hdX: one letter only - sda1 must be rejected. }
  if ((Copy(Base, 1, 2) = 'sd') or (Copy(Base, 1, 2) = 'vd') or
      (Copy(Base, 1, 2) = 'hd')) and (Length(Base) = 3) then
  begin
    IsWholeBlockDevice := (Base[3] >= 'a') and (Base[3] <= 'z');
    Exit;
  end;

  { nvme0n1: letters, digits, 'n', digits - nvme0n1p1 must be rejected. }
  if Copy(Base, 1, 4) = 'nvme' then
  begin
    Digits := False;
    for I := 5 to Length(Base) do
    begin
      if Base[I] = 'n' then
        Digits := True
      else if not ((Base[I] >= '0') and (Base[I] <= '9')) then
        Exit;
    end;
    IsWholeBlockDevice := Digits and (Pos('p', Base) = 0);
    Exit;
  end;

  { mmcblk0: mmcblk0p1 must be rejected. }
  if Copy(Base, 1, 6) = 'mmcblk' then
  begin
    Digits := True;
    for I := 7 to Length(Base) do
      if not ((Base[I] >= '0') and (Base[I] <= '9')) then
        Digits := False;
    IsWholeBlockDevice := Digits;
    Exit;
  end;
end;

function RationalGcd(A, B: QWord): QWord;
var
  T: QWord;
begin
  while B <> 0 do
  begin
    T := A mod B;
    A := B;
    B := T;
  end;
  RationalGcd := A;
end;

{ Construct a reduced non-negative rational. A zero denominator is invalid. }
function RationalMake(ANumerator, ADenominator: QWord;
  var Value: TRational): Boolean;
var
  G: QWord;
begin
  Value.Numerator := 0;
  Value.Denominator := 0;
  RationalMake := False;
  if ADenominator = 0 then
    Exit;
  if ANumerator = 0 then
  begin
    Value.Denominator := 1;
    Exit(True);
  end;
  G := RationalGcd(ANumerator, ADenominator);
  Value.Numerator := ANumerator div G;
  Value.Denominator := ADenominator div G;
  RationalMake := True;
end;

{ Порівнює невід'ємні дроби без перехресного множення. Ланцюгові дроби
  використовують лише точні частку й остачу, тому навіть розмір диска
  на всю ширину QWord не переповнює проміжний добуток. }
function RationalCompare(const A, B: TRational): LongInt;
var
  AN, AD, BN, BD: QWord;
  AQ, BQ, AR, BR: QWord;
  ReverseOrder: Boolean;
begin
  AN := A.Numerator;
  AD := A.Denominator;
  BN := B.Numerator;
  BD := B.Denominator;
  ReverseOrder := False;
  while True do
  begin
    AQ := AN div AD;
    BQ := BN div BD;
    if AQ <> BQ then
    begin
      if AQ < BQ then
        RationalCompare := -1
      else
        RationalCompare := 1;
      if ReverseOrder then
        RationalCompare := -RationalCompare;
      Exit;
    end;

    AR := AN mod AD;
    BR := BN mod BD;
    if (AR = 0) or (BR = 0) then
    begin
      if AR = BR then
        RationalCompare := 0
      else if AR = 0 then
        RationalCompare := -1
      else
        RationalCompare := 1;
      if ReverseOrder then
        RationalCompare := -RationalCompare;
      Exit;
    end;

    AN := AD;
    AD := AR;
    BN := BD;
    BD := BR;
    ReverseOrder := not ReverseOrder;
  end;
end;

function QWordToDecimal(Value: QWord): string;
begin
  if Value = 0 then
    Exit('0');
  QWordToDecimal := '';
  while Value <> 0 do
  begin
    QWordToDecimal := Chr(Ord('0') + LongInt(Value mod 10)) + QWordToDecimal;
    Value := Value div 10;
  end;
end;

function DecimalMultiplySmall(const Value: string; Factor: Word): string;
var
  I, Carry, DigitValue: LongInt;
begin
  DecimalMultiplySmall := '';
  Carry := 0;
  for I := Length(Value) downto 1 do
  begin
    DigitValue := (Ord(Value[I]) - Ord('0')) * Factor + Carry;
    DecimalMultiplySmall := Chr(Ord('0') + (DigitValue mod 10)) + DecimalMultiplySmall;
    Carry := DigitValue div 10;
  end;
  while Carry <> 0 do
  begin
    DecimalMultiplySmall := Chr(Ord('0') + LongInt(Carry mod 10)) + DecimalMultiplySmall;
    Carry := Carry div 10;
  end;
  if DecimalMultiplySmall = '' then
    DecimalMultiplySmall := '0';
end;

function DecimalAddSmall(const Value: string; Addend: QWord): string;
var
  I: LongInt;
  Carry, Sum: QWord;
  Buf: string;
begin
  { Кісточка не присвоює елемент імені функції: спершу місцева змінна. }
  Buf := Value;
  I := Length(Buf);
  Carry := Addend;
  while (I > 0) and (Carry <> 0) do
  begin
    Sum := QWord(Ord(Buf[I]) - Ord('0')) + (Carry mod 10);
    Carry := Carry div 10;
    if Sum >= 10 then
    begin
      Sum := Sum - 10;
      Inc(Carry);
    end;
    Buf[I] := Chr(Ord('0') + LongInt(Sum));
    Dec(I);
  end;
  while Carry <> 0 do
  begin
    Buf := Chr(Ord('0') + LongInt(Carry mod 10)) + Buf;
    Carry := Carry div 10;
  end;
  DecimalAddSmall := Buf;
end;

{ Округлення невід'ємного дробу лише перед показом.
  rrmNearest: половина округлюється вгору; rrmUp не занижує дрейф.
  Проміжні добутки не утворюються: масштаб додається повторенням, а остача
  завжди менша за знаменник. }
function RationalRoundText(const Value: TRational; Scale: Word;
  Mode: TRationalRoundMode): string;
var
  Whole, Fraction, Remainder, Partial, Sum, Half: QWord;
  I: Word;
  RoundUp: Boolean;
begin
  if (Value.Denominator = 0) or (Scale = 0) then
    Exit('');
  Whole := Value.Numerator div Value.Denominator;
  Fraction := Value.Numerator mod Value.Denominator;
  RationalRoundText := DecimalMultiplySmall(QWordToDecimal(Whole), Scale);

  Remainder := 0;
  Partial := 0;
  for I := 1 to Scale do
  begin
    { Обидва доданки менші за Denominator <= High(Int64), тому сума
      вміщується в QWord навіть без 128-бітного проміжного типу. }
    Sum := Remainder + Fraction;
    if Sum >= Value.Denominator then
    begin
      Sum := Sum - Value.Denominator;
      Inc(Partial);
    end;
    Remainder := Sum;
  end;
  RationalRoundText := DecimalAddSmall(RationalRoundText, Partial);

  case Mode of
    rrmDown:
      RoundUp := False;
    rrmUp:
      RoundUp := Remainder <> 0;
    rrmNearest:
      begin
        Half := Value.Denominator div 2;
        if (Value.Denominator mod 2) <> 0 then
          Inc(Half);
        RoundUp := Remainder >= Half;
      end;
  else
    RoundUp := False;
  end;
  if RoundUp then
    RationalRoundText := DecimalAddSmall(RationalRoundText, 1);
end;

{ Друк відсотка є єдиним місцем округлення. Режим rrmUp обрано, щоб
  діагностика ніколи не показувала менший дрейф, ніж виміряно. }
function DriftPercentText(Delta, ExpectedSize: Int64): string;
var
  Value: TRational;
begin
  DriftPercentText := 'невідомо';
  if not RationalMake(QWord(Delta), QWord(ExpectedSize), Value) then
    Exit;
  DriftPercentText := RationalRoundText(Value, 100, rrmUp) + '%';
end;

{ Допуск порівнюється як дріб, а не як обрізаний цілий відсоток.
  За ADR 0046 / #3006 саме порівняння залишається точним; округлення
  дозволене лише у DriftPercentText на межі діагностичного виводу. }
function DriftExceedsTolerance(Delta, ExpectedSize: Int64): Boolean;
var
  Actual, Tolerance: TRational;
begin
  DriftExceedsTolerance := False;
  if (Delta < 0) or (ExpectedSize <= 0) then
    Exit;
  if not RationalMake(QWord(Delta), QWord(ExpectedSize), Actual) then
    Exit;
  if not RationalMake(QWord(SizeTolerancePercent), 100, Tolerance) then
    Exit;
  DriftExceedsTolerance := RationalCompare(Actual, Tolerance) > 0;
end;

procedure ValidateTarget(const Disk: TDisk; const Acknowledgement, Firmware: string;
  ExpectedSize: Int64);
var
  Minimum, Delta: Int64;
begin
  if not IsWholeBlockDevice(Disk.Path) then
    Refuse('disk.path',
      '''' + Disk.Path + ''' is not a whole block device; partitions and images are refused');

  if (Firmware <> 'uefi') and (Firmware <> 'bios') then
    Refuse('disk.firmware', 'firmware must be ''uefi'' or ''bios'', got ''' + Firmware + '''');

  if Disk.HoldsRunningSystem then
    Refuse('disk.running-system', Disk.Path + ' holds the system we are running from');

  Minimum := (MinRootMib + EspMib) * 1024 * 1024;
  if Disk.SizeBytes < Minimum then
    Refuse('disk.too-small',
      Format('%s is %d bytes; the smallest supported layout needs %d MiB',
             [Disk.Path, Disk.SizeBytes, MinRootMib + EspMib]));

  if Acknowledgement <> Disk.Path then
    Refuse('disk.acknowledgement',
      'refusing destructive partition-table replacement without an acknowledgement ' +
      'that names exactly ''' + Disk.Path + ''' (got ''' + Acknowledgement + ''')');

  if ExpectedSize > 0 then
  begin
    Delta := Disk.SizeBytes - ExpectedSize;
    if Delta < 0 then
      Delta := -Delta;
    if DriftExceedsTolerance(Delta, ExpectedSize) then
      Refuse('disk.size-drift',
        Format('%s: фактичний розмір %d байтів, очікуваний %d (%s дрейфу, ' +
               'округлено вгору); перевищено точний допуск %d%%, можливо, диск замінили',
               [Disk.Path, Disk.SizeBytes, ExpectedSize,
                DriftPercentText(Delta, ExpectedSize), SizeTolerancePercent]));
  end;
end;

procedure AddPart(var Layout: TLayout; Number, StartMib, EndMib: LongInt;
  const TypeCode, Name, Role: string);
var
  Index: LongInt;
begin
  Index := Length(Layout.Parts);
  SetLength(Layout.Parts, Index + 1);
  Layout.Parts[Index].Number := Number;
  Layout.Parts[Index].StartMib := StartMib;
  Layout.Parts[Index].EndMib := EndMib;
  Layout.Parts[Index].TypeCode := TypeCode;
  Layout.Parts[Index].Name := Name;
  Layout.Parts[Index].Role := Role;
end;

function BuildPlan(const Disk: TDisk; const Firmware, Acknowledgement: string;
  ExpectedSize: Int64): TLayout;
var
  Cursor: LongInt;
begin
  ValidateTarget(Disk, Acknowledgement, Firmware, ExpectedSize);

  BuildPlan.Firmware := Firmware;
  BuildPlan.DiskPath := Disk.Path;
  BuildPlan.DiskSizeBytes := Disk.SizeBytes;
  SetLength(BuildPlan.Parts, 0);

  Cursor := 1;
  if Firmware = 'bios' then
  begin
    AddPart(BuildPlan, 1, Cursor, Cursor + BiosBootMib, 'ef02', 'wsm-bios-boot', 'bios-grub');
    Inc(Cursor, BiosBootMib);
  end
  else
  begin
    AddPart(BuildPlan, 1, Cursor, Cursor + EspMib, 'ef00', 'wsm-esp', 'esp');
    Inc(Cursor, EspMib);
  end;

  { End 0 means "rest of the disk"; sgdisk reads it that way. }
  AddPart(BuildPlan, Length(BuildPlan.Parts) + 1, Cursor, 0, '8300', 'wsm-root', 'root');
end;

procedure EmitLayout(const Layout: TLayout);
var
  I: LongInt;
  EndText: string;
begin
  Write('{"firmware":"', Layout.Firmware, '"');
  Write(',"disk":"', Layout.DiskPath, '"');
  Write(',"disk_size_bytes":', Layout.DiskSizeBytes);
  Write(',"partitions":[');
  for I := 0 to High(Layout.Parts) do
  begin
    if I > 0 then Write(',');
    if Layout.Parts[I].EndMib = 0 then
      EndText := '0'
    else
      EndText := IntToStr(Layout.Parts[I].EndMib) + 'MiB';
    Write('{"number":', Layout.Parts[I].Number);
    Write(',"start":"', Layout.Parts[I].StartMib, 'MiB"');
    Write(',"end":"', EndText, '"');
    Write(',"typecode":"', Layout.Parts[I].TypeCode, '"');
    Write(',"name":"', Layout.Parts[I].Name, '"');
    Write(',"role":"', Layout.Parts[I].Role, '"}');
  end;
  Write('],"commands":[');
  Write('["sgdisk","--zap-all","', Layout.DiskPath, '"]');
  for I := 0 to High(Layout.Parts) do
  begin
    Write(',["sgdisk","--new=', Layout.Parts[I].Number, ':', Layout.Parts[I].StartMib, 'MiB:');
    if Layout.Parts[I].EndMib = 0 then Write('0') else Write(Layout.Parts[I].EndMib, 'MiB');
    Write('","--typecode=', Layout.Parts[I].Number, ':', Layout.Parts[I].TypeCode);
    Write('","--change-name=', Layout.Parts[I].Number, ':', Layout.Parts[I].Name);
    Write('","', Layout.DiskPath, '"]');
  end;
  Write('],"executed":false');
  WriteLn('}');
end;

{ Розбір того самого рядка опцій, що приходить у командному рядку, але зі stdin.

  Навіщо окрема процедура: гілка stdin і гілка argv мусять приймати однаковий
  синтаксис, інакше "те саме через stdin" стане другим, тихо іншим входом.
  Розбір навмисно простий - токени через пробіл, без лапок: значення тут це
  шляхи й числа, у яких пробілів немає. Якщо колись з'явиться значення з
  пробілом, це треба буде вирішувати явно, а не мовчки. }
procedure ParseStdinOptions(const Line: string;
                            var Disk: TDisk;
                            var Firmware, Acknowledgement: string;
                            var ExpectedSize: Int64);
var
  Tokens: TStringList;
  Index: LongInt;
  Name, Value: string;
begin
  Tokens := TStringList.Create;
  try
    Tokens.Delimiter := ' ';
    Tokens.StrictDelimiter := True;
    Tokens.DelimitedText := Line;
    Index := 0;
    while Index < Tokens.Count do
    begin
      Name := Tokens[Index];
      if Name = '' then
      begin
        Inc(Index);
        Continue;
      end;
      if Name = '--holds-running-system' then
      begin
        Disk.HoldsRunningSystem := True;
        Inc(Index);
        Continue;
      end;
      if Index + 1 >= Tokens.Count then
      begin
        WriteLn(StdErr, 'wsm-partition: option ', Name, ' needs a value');
        Halt(2);
      end;
      Value := Tokens[Index + 1];
      if Name = '--disk' then
        Disk.Path := Value
      else if Name = '--size' then
        Disk.SizeBytes := ParsePositiveInt64('--size', Value)
      else if Name = '--firmware' then
        Firmware := Value
      else if Name = '--ack' then
        Acknowledgement := Value
      else if Name = '--expected-size' then
        ExpectedSize := ParsePositiveInt64('--expected-size', Value)
      else
      begin
        WriteLn(StdErr, 'wsm-partition: unknown option ', Name);
        Halt(2);
      end;
      Inc(Index, 2);
    end;
  finally
    Tokens.Free;
  end;
end;

{ Самотест чистої перевірки цілого диска. Нічого не читає й не пише. }
function RunSelfTest: LongInt;
var
  Fails: LongInt;
  A, B: TRational;
  LargeDiskBytes, LargeToleranceFloor: QWord;

  procedure Check(const Cond: Boolean; const What: string);
  begin
    if not Cond then
    begin
      Inc(Fails);
      WriteLn('FAIL ', What);
    end;
  end;

begin
  Fails := 0;
  Check(IsWholeBlockDevice('/dev/sda'), 'sda - цілий диск');
  Check(IsWholeBlockDevice('/dev/vda'), 'vda - цілий диск');
  Check(IsWholeBlockDevice('/dev/hdb'), 'hdb - цілий диск');
  Check(not IsWholeBlockDevice('/dev/sda1'), 'sda1 - розділ, не диск');
  Check(not IsWholeBlockDevice('/dev/vda12'), 'vda12 - розділ, не диск');
  Check(IsWholeBlockDevice('/dev/nvme0n1'), 'nvme0n1 - цілий диск');
  Check(not IsWholeBlockDevice('/dev/nvme0n1p1'), 'nvme0n1p1 - розділ, не диск');
  Check(not IsWholeBlockDevice('/tmp/sda'), 'шлях не з /dev/ відхиляється');
  Check(not IsWholeBlockDevice('/dev/'), 'порожнє ім''я відхиляється');
  Check(not IsWholeBlockDevice('/dev/sd'), 'sd без літери відхиляється');
  Check(not IsWholeBlockDevice('/dev/sdab'), 'sdab із двох літер відхиляється');

  Check(RationalMake(1, 2, A) and RationalMake(2, 3, B) and
        (RationalCompare(A, B) < 0),
        'точне порівняння нерівних дробів');
  Check(RationalMake(512, 4096, A) and RationalMake(1, 8, B) and
        (RationalCompare(A, B) = 0),
        'різні одиниці секторів дають той самий дріб');
  Check(RationalMake(3, 2, A) and RationalMake(1, 1, B) and
        (RationalCompare(A, B) > 0),
        'остача непарного поділу не відкидається');
  Check(RationalMake(1, 0, A) = False,
        'нульовий знаменник відхиляється');

  Check(RationalMake(1, 3, A) and
        (RationalRoundText(A, 100, rrmDown) = '33'),
        'режим округлення вниз');
  Check(RationalMake(1, 3, A) and
        (RationalRoundText(A, 100, rrmUp) = '34'),
        'режим округлення вгору');
  Check(RationalMake(3, 8, A) and
        (RationalRoundText(A, 100, rrmNearest) = '38'),
        'найближче значення, половина вгору');
  Check(RationalMake(201, 10000, A) and
        (RationalRoundText(A, 100, rrmUp) = '3'),
        'дрейф округлюється лише на межі виводу');

  LargeDiskBytes := 1000204886016;
  LargeToleranceFloor := LargeDiskBytes div 50;
  Check(not DriftExceedsTolerance(Int64(LargeToleranceFloor),
                                  Int64(LargeDiskBytes)),
        'контрольний диск: дрейф нижче 2% приймається точно');
  Check(DriftExceedsTolerance(Int64(LargeToleranceFloor + 1),
                              Int64(LargeDiskBytes)),
        'контрольний диск: перший байт понад 2% відхиляється точно');

  WriteLn('wsm_partition selftest: ', Fails, ' збоїв');
  if Fails = 0 then
    WriteLn('усі перевірки пройдено');
  RunSelfTest := Fails;
end;

var
  Disk: TDisk;
  Firmware, Acknowledgement, Arg, ArgList: string;
  ExpectedSize: Int64;
  I: LongInt;
  Layout: TLayout;
begin
{$ifndef WSM_WASI}
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
    Halt(RunSelfTest);
{$endif}
  Firmware := '';
  Acknowledgement := '';
  ExpectedSize := 0;
  Disk.Path := '';
  Disk.SizeBytes := 0;
  Disk.HoldsRunningSystem := False;

  // Вхід читається з argv, доки argv не передано, а потім із stdin.
  //
  // Навіщо: рівень witness спільного WASI-профілю (wsm-target-contract) дозволяє
  // fd_read, fd_write і proc_exit, а args_get/args_sizes_get відкладає - модуль
  // отримує власне запрошення господаря, а не значення, яке господар склав.
  // Планувальнику argv не потрібен: його вхід це числа. Тому коли аргументів
  // немає, той самий рядок опцій читається зі stdin - і набір імпортів стає
  // рівним witness.
  //
  // Формат stdin той самий, що командний рядок, один рядок:
  //   --disk /dev/sda --size 500107862016 --firmware uefi --ack /dev/sda
  // Це дозволяє подати модулю вхід, не даючи йому доступу до запрошення.
  {$ifdef WSM_WASI}
  // У WASI-збиранні argv не читається взагалі: рівень witness відкладає
  // args_get/args_sizes_get, і наявність гілки - навіть недосяжної - лишає імпорт
  // у модулі. Тому вхід тут завжди stdin.
  if EOF(Input) then
  begin
    WriteLn(StdErr, 'usage: wsm-partition --disk DEV --size BYTES --firmware uefi|bios ',
                    '--ack DEV [--expected-size BYTES] [--holds-running-system]');
    WriteLn(StdErr, '       (options come on one stdin line)');
    Halt(2);
  end;
  ReadLn(ArgList);
  {$else}
  if ParamCount = 0 then
  begin
    if EOF(Input) then
    begin
      WriteLn(StdErr, 'usage: wsm-partition --disk DEV --size BYTES --firmware uefi|bios ',
                      '--ack DEV [--expected-size BYTES] [--holds-running-system]');
      WriteLn(StdErr, '       (or the same options on one stdin line)');
      Halt(2);
    end;
    ReadLn(ArgList);
  end
  else
    ArgList := '';

  I := 1;
  while I <= ParamCount do
  begin
    Arg := ParamStr(I);
    if (Arg = '--disk') and (I < ParamCount) then
    begin
      Disk.Path := ParamStr(I + 1); Inc(I, 2);
    end
    else if (Arg = '--size') and (I < ParamCount) then
    begin
      Disk.SizeBytes := ParsePositiveInt64('--size', ParamStr(I + 1)); Inc(I, 2);
    end
    else if (Arg = '--firmware') and (I < ParamCount) then
    begin
      Firmware := ParamStr(I + 1); Inc(I, 2);
    end
    else if (Arg = '--ack') and (I < ParamCount) then
    begin
      Acknowledgement := ParamStr(I + 1); Inc(I, 2);
    end
    else if (Arg = '--expected-size') and (I < ParamCount) then
    begin
      ExpectedSize := ParsePositiveInt64('--expected-size', ParamStr(I + 1)); Inc(I, 2);
    end
    else if Arg = '--holds-running-system' then
    begin
      Disk.HoldsRunningSystem := True; Inc(I);
    end
    else
    begin
      WriteLn(StdErr, 'usage: wsm-partition --disk DEV --size BYTES --firmware uefi|bios ',
                      '--ack DEV [--expected-size BYTES] [--holds-running-system]');
      Halt(2);
    end;
  end;
  {$endif}

  {$ifdef WSM_WASI}
  ParseStdinOptions(ArgList, Disk, Firmware, Acknowledgement, ExpectedSize);
  {$else}
  if ParamCount = 0 then
    ParseStdinOptions(ArgList, Disk, Firmware, Acknowledgement, ExpectedSize);
  {$endif}

  if (Disk.Path = '') or (Disk.SizeBytes <= 0) or (Firmware = '') then
  begin
    WriteLn(StdErr, 'usage: wsm-partition --disk DEV --size BYTES --firmware uefi|bios ',
                    '--ack DEV [--expected-size BYTES] [--holds-running-system]');
    Halt(2);
  end;

  Layout := BuildPlan(Disk, Firmware, Acknowledgement, ExpectedSize);
  EmitLayout(Layout);
end.
