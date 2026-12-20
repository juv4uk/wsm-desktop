{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  wsm-hwcheck, native FPC edition: read PCI identity from sysfs and emit a
  deliberately narrow, read-only hardware report.

  This program has no Python runtime dependency. It does not claim to replace
  the former broad hardware inventory: the current native scope is PCI identity
  and available driver binding only.

  Scope of this unit: devices only, read-only, no root, no writes. Anything
  that would touch a block device is deliberately absent.
}
program wsm_hwcheck;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, Classes, BaseUnix, DateUtils;

const
  PciDevices = '/sys/bus/pci/devices';
  SchemaVersion = '1.0.0';

var
  GStamp: string;   { час збирання, той самий у шапц╕ й у доказах пристро╖в }

type
  TDevice = record
    DeviceId: string;
    Category: string;
    Bus: string;
    VendorId: string;
    ProductId: string;
    SubsystemVendorId: string;
    SubsystemDeviceId: string;
    Driver: string;
    Source: string;
  end;

function ReadTrimmed(const Path: string): string;
var
  F: TextFile;
  Line: string;
begin
  Result := '';
  if not FileExists(Path) then
    Exit;
  AssignFile(F, Path);
  {$I-} Reset(F); {$I+}
  if IOResult <> 0 then
    Exit;
  try
    if not Eof(F) then
    begin
      ReadLn(F, Line);
      Result := Trim(Line);
    end;
  finally
    CloseFile(F);
  end;
end;

function JsonEscape(const Value: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := '';
  for I := 1 to Length(Value) do
  begin
    C := Value[I];
    case C of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      #8:  Result := Result + '\b';
      #9:  Result := Result + '\t';
      #10: Result := Result + '\n';
      #12: Result := Result + '\f';
      #13: Result := Result + '\r';
    else
      if C < #32 then
        Result := Result + Format('\u%.4x', [Ord(C)])
      else
        Result := Result + C;
    end;
  end;
end;

{ sysfs writes the class as 0xCCSShh; the report wants a category name. }
function CategoryOf(const ClassValue: string): string;
var
  Base: string;
begin
  Base := LowerCase(ClassValue);
  if Copy(Base, 1, 2) = '0x' then
    Base := Copy(Base, 3, Length(Base) - 2);
  { Назви з enum схеми 1.0.0 (так само, як у Python-колектор╕). }
  if Copy(Base, 1, 2) = '03' then
    Result := 'gpu'
  else if Copy(Base, 1, 2) = '02' then
    Result := 'network'
  else if Copy(Base, 1, 2) = '04' then
    Result := 'audio'
  else if Copy(Base, 1, 2) = '01' then
    Result := 'storage-controller'
  else if Copy(Base, 1, 4) = '0c03' then
    Result := 'usb-controller'
  else
    Result := 'other';
end;

{ Basename of a sysfs symlink, or '' when the link is absent.

  The RTL signature is fpReadLink(name, linkname: pchar; maxlen: size_t): cint -
  it fills a caller buffer and returns a length. There is no one-argument
  form returning a string, and FPC 3.2.2 does not convert AnsiString to PChar
  implicitly, so the first argument must be wrapped: the compiler proved both
  points with
    wsm_hwcheck.pas(89,45) Error: Incompatible type for arg no. 1:
    Got "AnsiString", expected "PChar"
}
function ReadLinkName(const LinkPath: string): string;
var
  Buffer: array[0..1023] of Char;
  Count: SizeInt;
begin
  Result := '';
  FillChar(Buffer, SizeOf(Buffer), 0);
  Count := fpReadLink(PChar(LinkPath), @Buffer[0], SizeOf(Buffer) - 1);
  if Count <= 0 then
    Exit;
  Buffer[Count] := #0;
  Result := StrPas(@Buffer[0]);
end;

function DriverOf(const DevicePath: string): string;
var
  Link: string;
begin
  { A bound device has a `driver' symlink; its basename is the module name. }
  Link := ReadLinkName(DevicePath + '/driver');
  if Link = '' then
    Result := ''
  else
    Result := ExtractFileName(Link);
end;

procedure EmitDevice(const DevicePath: string; var First: Boolean);
var
  D: TDevice;
  Name: string;
begin
  Name := ExtractFileName(DevicePath);
  D.DeviceId := 'pci-' + Name;
  D.Bus := 'pci';
  D.VendorId := ReadTrimmed(DevicePath + '/vendor');
  D.ProductId := ReadTrimmed(DevicePath + '/device');
  if (D.VendorId = '') and (D.ProductId = '') then
    Exit;
  D.SubsystemVendorId := ReadTrimmed(DevicePath + '/subsystem_vendor');
  D.SubsystemDeviceId := ReadTrimmed(DevicePath + '/subsystem_device');
  D.Category := CategoryOf(ReadTrimmed(DevicePath + '/class'));
  D.Driver := DriverOf(DevicePath);
  D.Source := 'sysfs:/bus/pci/devices/' + Name;

  if not First then
    Write(',');
  First := False;

  Write('{"device_id":"', JsonEscape(D.DeviceId), '"');
  Write(',"category":"', JsonEscape(D.Category), '"');
  Write(',"bus":"pci"');
  Write(',"discovery_status":"discovered"');
  { local_path обов'язковий: Python кладе його першим полем identity, ╕ саме з
    нього чита╓ться адреса пристрою. Без нього дв╕ реал╕зац╕╖ неможливо
    з╕ставити за пристроями - ╕ паритетний тест показав саме це. }
  Write(',"identity":{"local_path":"/bus/pci/devices/', JsonEscape(Name), '",');
  Write('"vendor_id":"', JsonEscape(D.VendorId), '"');
  Write(',"device_id":"', JsonEscape(D.ProductId), '"');
  if D.SubsystemVendorId <> '' then
    Write(',"subsystem_vendor_id":"', JsonEscape(D.SubsystemVendorId), '"');
  if D.SubsystemDeviceId <> '' then
    Write(',"subsystem_device_id":"', JsonEscape(D.SubsystemDeviceId), '"');
  Write('}');
  { Словник статус╕в мусить бути той самий, що в Python-колектор╕:
    bound / none-known / unknown. "unbound" не зустр╕ча╓ться н╕де в Python,
    тому паритетний тест на ньому б падав - ╕ правильно. }
  if D.Driver = '' then
    Write(',"driver":{"status":"none-known"}')
  else
    Write(',"driver":{"status":"bound","module":"', JsonEscape(D.Driver), '"}');
  { The Python collector emits these three as explicit unknowns; a native
    reader that invented values here would be worse than one that says so. }
  Write(',"firmware":{"requirement":"unknown","runtime_status":"unknown"}');
  Write(',"functional_tests":[]');
  Write(',"evidence":[{"kind":"live-observation","source":"', JsonEscape(D.Source),
        '","observed_at":"', GStamp, '","confidence":"confirmed",',
        '"summary":"PCI identity and driver binding read from sysfs."}]');
  Write('}');
end;

{ Обов'язков╕ поля схеми 1.0.0, як╕ ран╕ше не писались: без них зв╕т не проходить
  перев╕рку споживача. Н╕чого не вгаду╓ться: що не в╕домо, те "unknown". }
function ArchitectureName: string;
begin
  Result := 'unknown';
{$IFDEF CPUX86_64}
  Result := 'x86_64';
{$endif}
{$IFDEF CPUAARCH64}
  Result := 'aarch64';
{$endif}
{$IFDEF CPUI386}
  Result := 'i686';
{$endif}
end;

function BootModeName: string;
begin
  if DirectoryExists('/sys/firmware/efi') then
    Result := 'uefi'
  else if DirectoryExists('/sys/firmware') then
    Result := 'bios'
  else
    Result := 'unknown';
end;

function ReportIdNow: string;
begin
  Result := 'hwcheck-' + FormatDateTime('yyyymmddhhnnss', LocalTimeToUniversal(Now)) +
    '-' + IntToStr(fpGetPid);
end;

procedure EmitReportHeader;
var
  Kernel: string;
begin
  Kernel := ReadTrimmed('/proc/sys/kernel/osrelease');
  if Kernel = '' then
    Kernel := 'unknown';
  Write(',"report_id":"', JsonEscape(ReportIdNow), '"');
  GStamp := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss"Z"', LocalTimeToUniversal(Now));
  Write(',"collected_at":"', GStamp, '"');
  Write(',"environment":{"architecture":"', ArchitectureName, '","kernel_release":"', JsonEscape(Kernel),
        '","boot_mode":"', BootModeName, '","virtualization":"unknown"}');
  Write(',"collectors":[{"name":"wsm-hwcheck","version":"0.1.0-fpc","available":true,',
        '"scope":"unprivileged-read-only"}]');
  Write(',"privacy":{"profile":"strict-local","network_upload_performed":false,',
        '"sensitive_identifiers_included":false,"network_requests_performed":false}');
end;

{ Самотест чистих функц╕й: CategoryOf, JsonEscape ╕ ArchitectureName н╕чого не
  читають ╕з sysfs ╕ н╕чого не пишуть, тому ╖х можна перев╕рити без PCI-шини,
  без root ╕ без ф╕кстур. Запуск: ./wsm-hwcheck --selftest; код виходу - к╕льк╕сть
  збо╖в, тож 0 ╕ ╓ зелений результат. }
function RunSelfTest: LongInt;
var
  Fails: LongInt;
  Arch: string;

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

  { CategoryOf: клас sysfs 0xCCSShh -> назва категор╕╖ з enum схеми 1.0.0. }
  Check(CategoryOf('0x030000') = 'gpu', 'CategoryOf 0x030000 -> gpu');
  Check(CategoryOf('0x020000') = 'network', 'CategoryOf 0x020000 -> network');
  Check(CategoryOf('0x040300') = 'audio', 'CategoryOf 0x040300 -> audio');
  Check(CategoryOf('0x010601') = 'storage-controller',
        'CategoryOf 0x010601 -> storage-controller');
  Check(CategoryOf('0x0c0330') = 'usb-controller', 'CategoryOf 0x0c0330 -> usb-controller');
  Check(CategoryOf('0x060000') = 'other', 'CategoryOf 0x060000 -> other');
  { Преф╕кс 0x необов'язковий, рег╕стр не ма╓ значення, порожн╕й клас - "other". }
  Check(CategoryOf('030000') = 'gpu', 'CategoryOf без преф╕кса 0x -> gpu');
  Check(CategoryOf('0X0300') = 'gpu', 'CategoryOf у верхньому рег╕стр╕ -> gpu');
  Check(CategoryOf('') = 'other', 'CategoryOf порожн╕й -> other');

  { JsonEscape: лапка й зворотна коса екрануються, кер╕вн╕ символи - у \uXXXX. }
  Check(JsonEscape('') = '', 'JsonEscape порожн╕й -> порожн╕й');
  Check(JsonEscape('abc') = 'abc', 'JsonEscape не ч╕па╓ звичайний текст');
  Check(JsonEscape('"') = '\"', 'JsonEscape лапка -> \"');
  Check(JsonEscape('\') = '\\', 'JsonEscape зворотна коса -> \\');
  Check(JsonEscape(#8) = '\b', 'JsonEscape #8 -> \b');
  Check(JsonEscape(#9) = '\t', 'JsonEscape #9 -> \t');
  Check(JsonEscape(#10) = '\n', 'JsonEscape #10 -> \n');
  Check(JsonEscape(#12) = '\f', 'JsonEscape #12 -> \f');
  Check(JsonEscape(#13) = '\r', 'JsonEscape #13 -> \r');
  Check(JsonEscape(#1) = '\u0001', 'JsonEscape #1 -> \u0001');
  Check((Length(JsonEscape(#31)) = 6) and (Copy(JsonEscape(#31), 1, 2) = '\u'),
        'JsonEscape #31 -> \uXXXX завдовжки 6');
  Check(JsonEscape('a"b') = 'a\"b', 'JsonEscape екрану╓ лапку всередин╕ рядка');

  { ArchitectureName: лише з в╕домого перел╕ку, н╕коли не порожн╕й. }
  Arch := ArchitectureName;
  Check((Arch = 'x86_64') or (Arch = 'aarch64') or (Arch = 'i686') or (Arch = 'unknown'),
        'ArchitectureName з в╕домого перел╕ку, а не порожн╕й: ' + Arch);

  if Fails = 0 then
    WriteLn('wsm-hwcheck selftest: 0 збо╖в, ус╕ перев╕рки пройдено')
  else
    WriteLn('wsm-hwcheck selftest: ', Fails, ' збо╖в');
  Result := Fails;
end;

var
  SearchRec: TSearchRec;
  First: Boolean;
  Found: Boolean;
  Count: Integer;
begin
  { Самотест - окремий режим роботи, тому сто╖ть перед першою перев╕ркою аргумент╕в.
    Умовна комп╕ляц╕я тут обов'язкова: ParamCount/ParamStr потягли б args_get у
    WASI-збирання, а воно цього ╕мпорту не оголошу╓ - тому г╕лка лиша╓ться
    нативною. }
  {$ifndef WSM_WASI}
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
    Halt(RunSelfTest);
  {$endif}

  if ParamCount > 0 then
  begin
    WriteLn(StdErr, 'usage: wsm-hwcheck');
    Halt(2);
  end;

  if not DirectoryExists(PciDevices) then
  begin
    WriteLn(StdErr, 'wsm-hwcheck: no PCI bus at ', PciDevices);
    Halt(3);
  end;

  Write('{"schema_version":"', SchemaVersion, '"');
  EmitReportHeader;
  Write(',"devices":[');

  First := True;
  Found := False;
  Count := 0;
  { faAnyFile, а не faDirectory: записи /sys/bus/pci/devices - це symlink-и на
    каталоги, ╕ ф╕льтр за faDirectory в╕дкидав ╖х ус╕. Паритетний тест це
    показав одразу: Python бачив десятки пристро╖в, нативна верс╕я - нуль.
    Тому беремо все, а каталог перев╕ря╓мо через DirectoryExists, яка йде за
    symlink-ом. }
  if FindFirst(PciDevices + '/*', faAnyFile, SearchRec) = 0 then
  begin
    try
      repeat
        if (SearchRec.Name = '.') or (SearchRec.Name = '..') then
          Continue;
        if not DirectoryExists(PciDevices + '/' + SearchRec.Name) then
          Continue;
        EmitDevice(PciDevices + '/' + SearchRec.Name, First);
        Inc(Count);
        Found := True;
      until FindNext(SearchRec) <> 0;
    finally
      FindClose(SearchRec);
    end;
  end;

  Write(']');
  { A report with no devices is a finding, not a success. }
  if not Found then
    Write(',"warnings":["no PCI devices were readable from sysfs"]');
  Write(',"limitations":["PCI identity only; USB, CPU and memory are not collected here"]');
  WriteLn('}');

  if not Found then
    Halt(4);
end.
