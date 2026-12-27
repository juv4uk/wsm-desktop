{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Профіль заліза машини (ADR 0050, крок 1; #3531): hardware.manifest.

  Профіль — це знімок фактів машини, а не намір: його пише `bazar hardware probe`
  з того, що машина справді сказала. Формат той самий, що в system.manifest
  (ADR 0036): UTF-8, LF, рядки ключ=значення, рядок із '#' — коментар, невідомий
  ключ, повтор, неканонічний порядок і поганий cpu.level — відмова.

  Канонічний порядок ключів (інакший відхиляється):
    hardware=1
    cpu.level=v1..v4              обов'язково: з bazar_cpu_isa (/proc/cpuinfo)
    firmware.uefi=0|1             необов'язково: коли ядро виставило /sys/firmware
    pci.1=<ven>:<dev> ...         необов'язково: звіт ядра або /sys/bus/pci/devices
    disk.1=<вид>:<номер> ...      необов'язково: лише якщо факт є (див. нижче)
    evidence=wsm-profile-evidence/2   необов'язково: коли докази профілю є

  Чого машина не сказала, того в профілі НЕМА: жодних усталених значень і
  жодних вигаданих рядків. Рівень ISA не підтверджено — відмова, а не v1.

  Джерела фактів (THardwareSources, порожнє поле — усталене джерело хоста):
    cpu.level         bazar_cpu_isa.DetectCpuIsaLevel (/proc/cpuinfo);
    firmware.uefi     /sys/firmware/efi: ядро саме каже, чим завантажилось.
                      Немає теки /sys/firmware — немає й рядка;
    pci.N             звіт ядра (рядки «WSM-HW pci BB:DD.F VVVV:DDDD» з серійного
                      логу wsm.hwreport), коли шлях до звіту задано; інакше
                      /sys/bus/pci/devices/<адреса>/vendor і device — ті самі
                      файли, що читає wsm_hwcheck (він програма, не модуль, тож
                      позичити його не можна; читаємо ті самі файли);
    disk.N            НЕМАЄ джерела: wsm.hwreport дисків не звітує (лише CPU,
                      пам'ять, ACPI, SMBIOS, PCI, екран), а wsm_hwcheck блочних
                      пристроїв не торкається свідомо. Тому probe цей рядок не
                      пише; розбір і запис його розуміють (формат уже визначено);
    evidence          /etc/wsm/profiles/hardware/<виробник>/<модель>/evidence.json
                      зі схемою wsm-profile-evidence/2 (те саме місце, що читає
                      vy_hw_sysfs). Повний розбір доказів — справа vy_hw_profile;
                      тут перевіряється лише поле schema.

  Модуль лише читає звичайні файли /proc, /sys і /etc та пише текст: жодних
  пристроїв, жодних команд, жодних припущень.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit bazar_hardware;

interface

uses
  SysUtils;

const
  HardwareManifestName = 'hardware.manifest';
  HardwareFormatVersion = '1';
  { Схема доказів профілю заліза, яку розуміє vy_hw_profile. }
  HardwareEvidenceSchema = 'wsm-profile-evidence/2';
  HardwareMaxDevices = 64;
  HardwareMaxBytes = 1024 * 1024;

type
  THardwareStringArray = array of string;

  { Розібраний профіль заліза. HasFirmware=False — рядка firmware.uefi немає
    (машина про прошивку не сказала), а не «bios». }
  THardwareProfile = record
    CpuLevel: Byte;                 { 1..4, завжди з фактів машини }
    HasFirmware: Boolean;
    FirmwareUefi: Boolean;
    PciIds: THardwareStringArray;   { 'vvvv:dddd' у порядку pci.N }
    DiskIds: THardwareStringArray;  { 'вид:номер' у порядку disk.N }
    Evidence: string;               { '' — рядка evidence немає }
  end;

  { Звідки брати факти. Порожнє поле означає усталене джерело хоста. }
  THardwareSources = record
    CpuInfoPath: string;       { '' → /proc/cpuinfo }
    KernelReportPath: string;  { '' → звіту ядра немає; інакше файл із WSM-HW }
    SysRoot: string;           { '' → '/'; корінь /sys і /etc (для перевірок) }
  end;

{ Зібрати профіль із фактів машини. Немає рівня ISA — False і причина, а не v1.
  Profile очищується на кожному виході. }
function HardwareProfileProbe(const Sources: THardwareSources;
  var Profile: THardwareProfile; var ErrorText: string): Boolean;

{ Розібрати канонічний текст профілю. Усі правила формату перевіряються тут. }
function HardwareProfileParse(const Text: string; var Profile: THardwareProfile;
  var ErrorText: string): Boolean;

{ Записати профіль канонічним текстом (UTF-8, LF, без коментарів). }
function HardwareProfileSerialize(const Profile: THardwareProfile;
  var Text, ErrorText: string): Boolean;

{ Записати профіль у файл: спершу в сусідній .tmp, потім перейменувати, тож
  напівзаписаного hardware.manifest не буває. Тека мусить уже існувати. }
function HardwareProfileWrite(const Path: string; const Profile: THardwareProfile;
  var ErrorText: string): Boolean;

implementation

uses
  Classes, bazar_cpu_isa, vy_card;

const
  { Ранги канонічного порядку: менший ранг мусить іти раніше. }
  KindHardware = 0;
  KindCpuLevel = 1;
  KindFirmware = 2;
  KindPci = 3;
  KindDisk = 4;
  KindEvidence = 5;
  KindUnknown = -1;

procedure ClearProfile(var Profile: THardwareProfile);
begin
  Profile.CpuLevel := 0;
  Profile.HasFirmware := False;
  Profile.FirmwareUefi := False;
  SetLength(Profile.PciIds, 0);
  SetLength(Profile.DiskIds, 0);
  Profile.Evidence := '';
end;

function NextLine(const Text: string; var Position: SizeInt;
  var Line: string): Boolean;
var
  Stop: SizeInt;
begin
  NextLine := False;
  Line := '';
  if Position > Length(Text) then
    Exit;
  Stop := Position;
  while (Stop <= Length(Text)) and (Text[Stop] <> #10) do
    Inc(Stop);
  Line := Copy(Text, Position, Stop - Position);
  if (Line <> '') and (Line[Length(Line)] = #13) then
    Delete(Line, Length(Line), 1);
  Position := Stop + 1;
  NextLine := True;
end;

function HasControl(const Value: string): Boolean;
var
  I: SizeInt;
begin
  HasControl := False;
  for I := 1 to Length(Value) do
    if (Ord(Value[I]) < 32) or (Ord(Value[I]) = 127) then
      Exit(True);
end;

{ Ключ профілю: малі латинські, цифри, крапка (cpu.level, firmware.uefi, pci.1). }
function IsProfileKeyChar(C: Char): Boolean;
begin
  IsProfileKeyChar := (C in ['a'..'z', '0'..'9', '.']);
end;

function IsProfileValueChar(C: Char): Boolean;
begin
  IsProfileValueChar := (Ord(C) >= 32) and (Ord(C) <> 127) and (C <> '=');
end;

function IsLowerHex(C: Char): Boolean;
begin
  IsLowerHex := C in ['0'..'9', 'a'..'f'];
end;

{ '1002:1638' — рівно 4+1+4 малих шістнадцяткових. }
function IsPciId(const Value: string): Boolean;
var
  I: SizeInt;
begin
  IsPciId := False;
  if Length(Value) <> 9 then
    Exit;
  if Value[5] <> ':' then
    Exit;
  for I := 1 to 9 do
    if I <> 5 then
      if not IsLowerHex(Value[I]) then
        Exit;
  IsPciId := True;
end;

{ 'nvme:0' — вид малими літерами й канонічний номер без ведучого нуля. }
function IsDiskId(const Value: string): Boolean;
var
  ColonAt, I: SizeInt;
begin
  IsDiskId := False;
  ColonAt := Pos(':', Value);
  if (ColonAt <= 1) or (ColonAt >= Length(Value)) then
    Exit;
  if ColonAt - 1 > 16 then
    Exit;
  for I := 1 to ColonAt - 1 do
    if not (Value[I] in ['a'..'z']) then
      Exit;
  if Length(Value) - ColonAt > 9 then
    Exit;
  if (Length(Value) - ColonAt > 1) and (Value[ColonAt + 1] = '0') then
    Exit;
  for I := ColonAt + 1 to Length(Value) do
    if not (Value[I] in ['0'..'9']) then
      Exit;
  IsDiskId := True;
end;

{ Канонічний номер у ключі pci.N / disk.N: 1..Maximum, без ведучого нуля. }
function ParseOrdinal(const Suffix: string; Maximum: LongInt;
  var Ordinal: LongInt): Boolean;
var
  I: SizeInt;
  Accum: LongInt;
begin
  ParseOrdinal := False;
  Ordinal := 0;
  if (Suffix = '') or (Length(Suffix) > 9) then
    Exit;
  if (Length(Suffix) > 1) and (Suffix[1] = '0') then
    Exit;
  Accum := 0;
  for I := 1 to Length(Suffix) do
  begin
    if not (Suffix[I] in ['0'..'9']) then
      Exit;
    Accum := Accum * 10 + (Ord(Suffix[I]) - Ord('0'));
    if Accum > Maximum then
      Exit;
  end;
  if Accum = 0 then
    Exit;
  Ordinal := Accum;
  ParseOrdinal := True;
end;

function KeyKind(const Key: string; var Ordinal: LongInt): LongInt;
var
  Suffix: string;
begin
  Ordinal := 0;
  KeyKind := KindUnknown;
  if Key = 'hardware' then
    KeyKind := KindHardware
  else if Key = 'cpu.level' then
    KeyKind := KindCpuLevel
  else if Key = 'firmware.uefi' then
    KeyKind := KindFirmware
  else if Key = 'evidence' then
    KeyKind := KindEvidence
  else if Copy(Key, 1, 4) = 'pci.' then
  begin
    KeyKind := KindPci;
    Suffix := Copy(Key, 5, MaxInt);
    if not ParseOrdinal(Suffix, HardwareMaxDevices, Ordinal) then
      Ordinal := 0;
  end
  else if Copy(Key, 1, 5) = 'disk.' then
  begin
    KeyKind := KindDisk;
    Suffix := Copy(Key, 6, MaxInt);
    if not ParseOrdinal(Suffix, HardwareMaxDevices, Ordinal) then
      Ordinal := 0;
  end;
end;

function IndexOfString(const Value: string;
  const Items: THardwareStringArray): LongInt;
var
  I: LongInt;
begin
  for I := 0 to Length(Items) - 1 do
    if Items[I] = Value then
      Exit(I);
  IndexOfString := -1;
end;

{ Спільна перевірка вже зібраного профілю: нею користуються і запис, і проба. }
function ValidateProfile(const Profile: THardwareProfile;
  var ErrorText: string): Boolean;
var
  I: LongInt;
begin
  ValidateProfile := False;
  if (Profile.CpuLevel < 1) or (Profile.CpuLevel > 4) then
  begin
    ErrorText := 'cpu.level має бути v1..v4';
    Exit;
  end;
  if Length(Profile.PciIds) > HardwareMaxDevices then
  begin
    ErrorText := 'профіль заліза містить забагато pci.N';
    Exit;
  end;
  for I := 0 to Length(Profile.PciIds) - 1 do
    if not IsPciId(Profile.PciIds[I]) then
    begin
      ErrorText := 'недопустиме значення pci.' + IntToStr(I + 1) + ': ' +
        Profile.PciIds[I];
      Exit;
    end;
  if Length(Profile.DiskIds) > HardwareMaxDevices then
  begin
    ErrorText := 'профіль заліза містить забагато disk.N';
    Exit;
  end;
  for I := 0 to Length(Profile.DiskIds) - 1 do
    if not IsDiskId(Profile.DiskIds[I]) then
    begin
      ErrorText := 'недопустиме значення disk.' + IntToStr(I + 1) + ': ' +
        Profile.DiskIds[I];
      Exit;
    end;
  if (Profile.Evidence <> '') and (Profile.Evidence <> HardwareEvidenceSchema)
  then
  begin
    ErrorText := 'evidence має бути ' + HardwareEvidenceSchema + ', а не ' +
      Profile.Evidence;
    Exit;
  end;
  ValidateProfile := True;
end;

function HardwareProfileParse(const Text: string; var Profile: THardwareProfile;
  var ErrorText: string): Boolean;
var
  Position, EqualAt: SizeInt;
  I, Kind, LastKind, Ordinal, LastOrdinal: LongInt;
  Line, Key, Value: string;
  Keys: THardwareStringArray;
  First, HasCpuLevel: Boolean;
  CpuValue: Byte;
begin
  HardwareProfileParse := False;
  ErrorText := '';
  ClearProfile(Profile);

  if (Text = '') or (Length(Text) > HardwareMaxBytes) then
  begin
    ErrorText := 'профіль заліза має бути непорожнім і не більшим за 1 MiB';
    Exit;
  end;

  SetLength(Keys, 0);
  First := True;
  HasCpuLevel := False;
  LastKind := KindUnknown;
  LastOrdinal := 0;

  Position := 1;
  while NextLine(Text, Position, Line) do
  begin
    if Line = '' then
      Continue;
    if Line[1] = '#' then
      Continue;
    if HasControl(Line) then
    begin
      ErrorText := 'профіль заліза містить керівний символ';
      Exit;
    end;
    EqualAt := Pos('=', Line);
    if (EqualAt <= 1) or (EqualAt >= Length(Line)) or
       (Pos('=', Copy(Line, EqualAt + 1, MaxInt)) > 0) then
    begin
      ErrorText := 'рядок профілю заліза має формат ключ=значення';
      Exit;
    end;
    Key := Copy(Line, 1, EqualAt - 1);
    Value := Copy(Line, EqualAt + 1, MaxInt);
    for I := 1 to Length(Key) do
      if not IsProfileKeyChar(Key[I]) then
      begin
        ErrorText := 'профіль заліза містить недопустимий ключ: ' + Key;
        Exit;
      end;
    for I := 1 to Length(Value) do
      if not IsProfileValueChar(Value[I]) then
      begin
        ErrorText := 'профіль заліза містить недопустиме значення для ' + Key;
        Exit;
      end;

    Kind := KeyKind(Key, Ordinal);
    if Kind = KindUnknown then
    begin
      ErrorText := 'невідомий ключ профілю заліза: ' + Key;
      Exit;
    end;

    if First then
    begin
      if Kind <> KindHardware then
      begin
        ErrorText := 'перший ключ профілю заліза має бути hardware=1';
        Exit;
      end;
      if Value <> HardwareFormatVersion then
      begin
        ErrorText := 'невідома версія профілю заліза: ' + Value;
        Exit;
      end;
      First := False;
    end;

    if IndexOfString(Key, Keys) >= 0 then
    begin
      ErrorText := 'профіль заліза містить повторний ключ: ' + Key;
      Exit;
    end;

    if Kind < LastKind then
    begin
      ErrorText := 'неканонічний порядок ключів профілю заліза: ' + Key;
      Exit;
    end;

    case Kind of
      KindCpuLevel:
        begin
          if not CardHardwareLevelParse(Value, CpuValue) then
          begin
            ErrorText := 'cpu.level має бути v1..v4, а не ' + Value;
            Exit;
          end;
          Profile.CpuLevel := CpuValue;
          HasCpuLevel := True;
        end;
      KindFirmware:
        begin
          if (Value <> '0') and (Value <> '1') then
          begin
            ErrorText := 'firmware.uefi має бути 0 або 1, а не ' + Value;
            Exit;
          end;
          Profile.HasFirmware := True;
          Profile.FirmwareUefi := Value = '1';
        end;
      KindPci, KindDisk:
        begin
          { Нумерація кожного роду йде підряд від 1; LastOrdinal скидається
            на зміні роду (pci.N → disk.N). }
          if Kind <> LastKind then
            LastOrdinal := 0;
          if Ordinal = 0 then
          begin
            ErrorText := 'недопустимий номер ' + Key;
            Exit;
          end;
          if Ordinal <> LastOrdinal + 1 then
          begin
            if Kind = KindPci then
              ErrorText := 'неканонічний порядок pci.N: очікувався pci.' +
                IntToStr(LastOrdinal + 1) + ', а не ' + Key
            else
              ErrorText := 'неканонічний порядок disk.N: очікувався disk.' +
                IntToStr(LastOrdinal + 1) + ', а не ' + Key;
            Exit;
          end;
          if Length(Keys) > HardwareMaxDevices * 2 + 5 then
          begin
            ErrorText := 'профіль заліза містить забагато полів';
            Exit;
          end;
          LastOrdinal := Ordinal;
          if Kind = KindPci then
          begin
            if not IsPciId(Value) then
            begin
              ErrorText := 'недопустиме значення ' + Key + ': ' + Value;
              Exit;
            end;
            SetLength(Profile.PciIds, Length(Profile.PciIds) + 1);
            Profile.PciIds[High(Profile.PciIds)] := Value;
          end
          else
          begin
            if not IsDiskId(Value) then
            begin
              ErrorText := 'недопустиме значення ' + Key + ': ' + Value;
              Exit;
            end;
            SetLength(Profile.DiskIds, Length(Profile.DiskIds) + 1);
            Profile.DiskIds[High(Profile.DiskIds)] := Value;
          end;
        end;
      KindEvidence:
        begin
          if Value <> HardwareEvidenceSchema then
          begin
            ErrorText := 'evidence має бути ' + HardwareEvidenceSchema +
              ', а не ' + Value;
            Exit;
          end;
          Profile.Evidence := Value;
        end;
    end;

    LastKind := Kind;
    SetLength(Keys, Length(Keys) + 1);
    Keys[High(Keys)] := Key;
  end;

  if not HasCpuLevel then
  begin
    ErrorText := 'профіль заліза не містить cpu.level';
    ClearProfile(Profile);
    Exit;
  end;
  if not ValidateProfile(Profile, ErrorText) then
  begin
    ClearProfile(Profile);
    Exit;
  end;
  HardwareProfileParse := True;
end;

function HardwareProfileSerialize(const Profile: THardwareProfile;
  var Text, ErrorText: string): Boolean;
var
  I: LongInt;
begin
  HardwareProfileSerialize := False;
  Text := '';
  ErrorText := '';
  if not ValidateProfile(Profile, ErrorText) then
    Exit;

  Text := 'hardware=' + HardwareFormatVersion + #10 +
    'cpu.level=v' + IntToStr(Profile.CpuLevel) + #10;
  if Profile.HasFirmware then
    if Profile.FirmwareUefi then
      Text := Text + 'firmware.uefi=1' + #10
    else
      Text := Text + 'firmware.uefi=0' + #10;
  for I := 0 to Length(Profile.PciIds) - 1 do
    Text := Text + 'pci.' + IntToStr(I + 1) + '=' + Profile.PciIds[I] + #10;
  for I := 0 to Length(Profile.DiskIds) - 1 do
    Text := Text + 'disk.' + IntToStr(I + 1) + '=' + Profile.DiskIds[I] + #10;
  if Profile.Evidence <> '' then
    Text := Text + 'evidence=' + Profile.Evidence + #10;
  HardwareProfileSerialize := True;
end;

function HardwareProfileWrite(const Path: string; const Profile: THardwareProfile;
  var ErrorText: string): Boolean;
var
  Text, Dir, TempPath: string;
  Stream: TFileStream;
begin
  HardwareProfileWrite := False;
  ErrorText := '';
  if not HardwareProfileSerialize(Profile, Text, ErrorText) then
    Exit;
  if Path = '' then
  begin
    ErrorText := 'порожній шлях профілю заліза';
    Exit;
  end;
  Dir := ExtractFileDir(Path);
  if (Dir = '') or not DirectoryExists(Dir) then
  begin
    ErrorText := 'немає теки для профілю заліза: ' + Dir;
    Exit;
  end;
  TempPath := Path + '.tmp';
  Stream := TFileStream.Create(TempPath, fmCreate);
  if Length(Text) > 0 then
    Stream.WriteBuffer(Text[1], Length(Text));
  Stream.Free;
  if not RenameFile(TempPath, Path) then
  begin
    DeleteFile(TempPath);
    ErrorText := 'не вдалося записати профіль заліза: ' + Path;
    Exit;
  end;
  HardwareProfileWrite := True;
end;

{ --- факти машини --------------------------------------------------------- }

{ Перший рядок файлу, без пробілів і керівних; '' якщо файла немає. }
function ReadFirstLine(const Path: string): string;
var
  Stream: TFileStream;
  Buffer: array[0..63] of Char;
  Got, I: LongInt;
  S: string;
begin
  ReadFirstLine := '';
  if not FileExists(Path) then
    Exit;
  Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  Got := Stream.Read(Buffer, SizeOf(Buffer));
  Stream.Free;
  if Got <= 0 then
    Exit;
  S := '';
  for I := 0 to Got - 1 do
  begin
    if Buffer[I] in [#10, #13, #0] then
      Break;
    S := S + Buffer[I];
  end;
  ReadFirstLine := Trim(S);
end;

{ '0x1002' → '1002'. Не годяться — ''. }
function NormalizeHex4(const Value: string): string;
var
  S: string;
  I: LongInt;
begin
  NormalizeHex4 := '';
  S := LowerCase(Trim(Value));
  if Copy(S, 1, 2) = '0x' then
    S := Copy(S, 3, MaxInt);
  if (S = '') or (Length(S) > 4) then
    Exit;
  for I := 1 to Length(S) do
    if not IsLowerHex(S[I]) then
      Exit;
  while Length(S) < 4 do
    S := '0' + S;
  NormalizeHex4 := S;
end;

procedure AddId(var Ids: THardwareStringArray; const Id: string);
begin
  if (Id = '') or (Length(Ids) >= HardwareMaxDevices) then
    Exit;
  SetLength(Ids, Length(Ids) + 1);
  Ids[High(Ids)] := Id;
end;

{ PCI з /sys/bus/pci/devices: ті самі файли vendor/device, що читає wsm_hwcheck.
  Порядок — за адресою пристрою, щоб профіль був детермінований. }
procedure ReadSysfsPci(const Dir: string; var Ids: THardwareStringArray);
var
  SR: TSearchRec;
  Names: TStringList;
  I: LongInt;
  Vendor, Device: string;
begin
  Names := TStringList.Create;
  Names.Sorted := True;
  if FindFirst(Dir + '/*', faDirectory, SR) = 0 then
  begin
    repeat
      if (SR.Name <> '.') and (SR.Name <> '..') and
         (SR.Attr and faDirectory <> 0) then
        Names.Add(SR.Name);
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;
  for I := 0 to Names.Count - 1 do
  begin
    if Length(Ids) >= HardwareMaxDevices then
      Break;
    Vendor := NormalizeHex4(ReadFirstLine(Dir + '/' + Names[I] + '/vendor'));
    Device := NormalizeHex4(ReadFirstLine(Dir + '/' + Names[I] + '/device'));
    if (Vendor <> '') and (Device <> '') then
      AddId(Ids, Vendor + ':' + Device);
  end;
  Names.Free;
end;

{ PCI зі збереженого звіту ядра: рядки «WSM-HW pci BB:DD.F VVVV:DDDD class=...»
  (wsm.hwreport, серійний лог). Інші рядки звіту не чіпаємо. }
procedure ReadKernelReportPci(const Path: string; var Ids: THardwareStringArray);
var
  Lines: TStringList;
  I, At, Space: LongInt;
  Line, Rest, Token: string;
begin
  if not FileExists(Path) then
    Exit;
  Lines := TStringList.Create;
  Lines.LoadFromFile(Path);
  for I := 0 to Lines.Count - 1 do
  begin
    if Length(Ids) >= HardwareMaxDevices then
      Break;
    Line := Lines[I];
    At := Pos('WSM-HW pci ', Line);
    if At = 0 then
      Continue;
    Rest := Copy(Line, At + 11, MaxInt);
    Space := Pos(' ', Rest);          { адреса пристрою — не наша справа }
    if Space = 0 then
      Continue;
    Rest := Trim(Copy(Rest, Space + 1, MaxInt));
    Space := Pos(' ', Rest);
    if Space > 0 then
      Token := Copy(Rest, 1, Space - 1)
    else
      Token := Rest;
    if IsPciId(Token) then
      AddId(Ids, Token);
  end;
  Lines.Free;
end;

{ Поле-рядок JSON верхнього рівня, без повного розбору. Потрібне лише для
  schema доказів: решту доказів розбирає vy_hw_profile.HwProfileCheck. }
function JsonStringField(const Text, Name: string; var Value: string): Boolean;
var
  KeyAt, P: SizeInt;
  Quoted: string;
begin
  JsonStringField := False;
  Value := '';
  Quoted := '"' + Name + '"';
  KeyAt := Pos(Quoted, Text);
  if KeyAt = 0 then
    Exit;
  P := KeyAt + Length(Quoted);
  while (P <= Length(Text)) and (Text[P] in [' ', #9, #10, #13]) do
    Inc(P);
  if (P > Length(Text)) or (Text[P] <> ':') then
    Exit;
  Inc(P);
  while (P <= Length(Text)) and (Text[P] in [' ', #9, #10, #13]) do
    Inc(P);
  if (P > Length(Text)) or (Text[P] <> '"') then
    Exit;
  Inc(P);
  while (P <= Length(Text)) and (Text[P] <> '"') do
  begin
    if (Ord(Text[P]) < 32) or (Text[P] = '\') then
      Exit;
    Value := Value + Text[P];
    Inc(P);
  end;
  if (P > Length(Text)) or (Text[P] <> '"') then
  begin
    Value := '';
    Exit;
  end;
  JsonStringField := True;
end;

function ReadTextFile(const Path: string; MaxBytes: LongInt;
  var Text: string): Boolean;
var
  Stream: TFileStream;
  Size: LongInt;
begin
  ReadTextFile := False;
  Text := '';
  if not FileExists(Path) then
    Exit;
  Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  Size := Stream.Size;
  if Size > MaxBytes then
    Size := MaxBytes;
  SetLength(Text, Size);
  if Size > 0 then
    Stream.ReadBuffer(Text[1], Size);
  Stream.Free;
  ReadTextFile := True;
end;

{ Докази профілю заліза: /etc/wsm/profiles/hardware/<виробник>/<модель>/evidence.json.
  Беремо перший, що оголошує відому схему. Немає — порожньо, і рядка evidence
  в профілі немає. }
function ReadEvidenceSchema(const Dir: string): string;
var
  Vendors, Models: TStringList;
  SR: TSearchRec;
  I, J: LongInt;
  Text, Schema: string;
begin
  ReadEvidenceSchema := '';
  Text := '';
  Schema := '';
  if not DirectoryExists(Dir) then
    Exit;
  Vendors := TStringList.Create;
  Models := TStringList.Create;
  Vendors.Sorted := True;
  Models.Sorted := True;
  if FindFirst(Dir + '/*', faDirectory, SR) = 0 then
  begin
    repeat
      if (SR.Name <> '.') and (SR.Name <> '..') and
         (SR.Attr and faDirectory <> 0) then
        Vendors.Add(SR.Name);
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;
  for I := 0 to Vendors.Count - 1 do
  begin
    if ReadEvidenceSchema <> '' then
      Break;
    Models.Clear;
    if FindFirst(Dir + '/' + Vendors[I] + '/*', faDirectory, SR) = 0 then
    begin
      repeat
        if (SR.Name <> '.') and (SR.Name <> '..') and
           (SR.Attr and faDirectory <> 0) then
          Models.Add(SR.Name);
      until FindNext(SR) <> 0;
      FindClose(SR);
    end;
    for J := 0 to Models.Count - 1 do
    begin
      if not ReadTextFile(Dir + '/' + Vendors[I] + '/' + Models[J] +
        '/evidence.json', 64 * 1024, Text) then
        Continue;
      if not JsonStringField(Text, 'schema', Schema) then
        Continue;
      if Schema = HardwareEvidenceSchema then
      begin
        ReadEvidenceSchema := Schema;
        Break;
      end;
    end;
  end;
  Models.Free;
  Vendors.Free;
end;

function HardwareProfileProbe(const Sources: THardwareSources;
  var Profile: THardwareProfile; var ErrorText: string): Boolean;
var
  CpuInfoPath, Base, Err: string;
  Level: Byte;
begin
  HardwareProfileProbe := False;
  ErrorText := '';
  ClearProfile(Profile);

  CpuInfoPath := Sources.CpuInfoPath;
  if CpuInfoPath = '' then
    CpuInfoPath := '/proc/cpuinfo';
  Level := 0;
  if not DetectCpuIsaLevel(CpuInfoPath, Level, Err) then
  begin
    ErrorText := 'cpu.level не підтверджено: ' + Err;
    Exit;
  end;
  if (Level < 1) or (Level > 4) then
  begin
    ErrorText := 'cpu.level поза v1..v4: ' + IntToStr(Level);
    Exit;
  end;
  Profile.CpuLevel := Level;

  { '/' і '' означають сам корінь хоста; далі шляхи без подвоєних слешів. }
  if (Sources.SysRoot = '') or (Sources.SysRoot = '/') then
    Base := ''
  else
    Base := ExcludeTrailingPathDelimiter(Sources.SysRoot);

  { Прошивка: ядро саме виставляє /sys/firmware, а в ньому — efi чи ні.
    Немає /sys/firmware — машина про прошивку не сказала, і рядка немає. }
  if DirectoryExists(Base + '/sys/firmware') then
  begin
    Profile.HasFirmware := True;
    Profile.FirmwareUefi := DirectoryExists(Base + '/sys/firmware/efi');
  end;

  { PCI: звіт ядра, коли його задано (і тоді він мусить існувати), інакше /sys. }
  if Sources.KernelReportPath <> '' then
  begin
    if not FileExists(Sources.KernelReportPath) then
    begin
      ErrorText := 'немає звіту ядра: ' + Sources.KernelReportPath;
      ClearProfile(Profile);
      Exit;
    end;
    ReadKernelReportPci(Sources.KernelReportPath, Profile.PciIds);
  end
  else
    ReadSysfsPci(Base + '/sys/bus/pci/devices', Profile.PciIds);

  { Дисків не звітує ні wsm.hwreport, ні wsm_hwcheck: рядків disk.N тут немає. }
  Profile.Evidence := ReadEvidenceSchema(Base + '/etc/wsm/profiles/hardware');

  if not ValidateProfile(Profile, ErrorText) then
  begin
    ClearProfile(Profile);
    Exit;
  end;
  HardwareProfileProbe := True;
end;

end.
