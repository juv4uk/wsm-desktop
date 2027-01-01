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

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, BaseUnix, DateUtils, cwstring;

const
  PciDevices = '/sys/bus/pci/devices';
  SchemaVersion = '1.0.0';

var
  GStamp: string;   { час збирання, той самий у шапці й у доказах пристроїв }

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
  ReadTrimmed := '';
  if not FileExists(Path) then
    Exit;
  Assign(F, Path);
  {$I-} Reset(F); {$I+}
  if IOResult <> 0 then
    Exit;
  if not Eof(F) then
  begin
    ReadLn(F, Line);
    ReadTrimmed := Trim(Line);
  end;
  Close(F);
end;

function JsonEscape(const Value: string): string;
var
  I: LongInt;
  C: Char;
begin
  JsonEscape := '';
  for I := 1 to Length(Value) do
  begin
    C := Value[I];
    case C of
      '"': JsonEscape := JsonEscape + '\"';
      '\': JsonEscape := JsonEscape + '\\';
      #8:  JsonEscape := JsonEscape + '\b';
      #9:  JsonEscape := JsonEscape + '\t';
      #10: JsonEscape := JsonEscape + '\n';
      #12: JsonEscape := JsonEscape + '\f';
      #13: JsonEscape := JsonEscape + '\r';
    else
      if C < #32 then
        JsonEscape := JsonEscape + Format('\u%.4x', [Ord(C)])
      else
        JsonEscape := JsonEscape + C;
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
  { Назви з enum схеми 1.0.0 (так само, як у Python-колекторі). }
  if Copy(Base, 1, 2) = '03' then
    CategoryOf := 'gpu'
  else if Copy(Base, 1, 2) = '02' then
    CategoryOf := 'network'
  else if Copy(Base, 1, 2) = '04' then
    CategoryOf := 'audio'
  else if Copy(Base, 1, 2) = '01' then
    CategoryOf := 'storage-controller'
  else if Copy(Base, 1, 4) = '0c03' then
    CategoryOf := 'usb-controller'
  else
    CategoryOf := 'other';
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
  ReadLinkName := '';
  FillChar(Buffer, SizeOf(Buffer), 0);
  Count := fpReadLink(PChar(LinkPath), @Buffer[0], SizeOf(Buffer) - 1);
  if Count <= 0 then
    Exit;
  Buffer[Count] := #0;
  ReadLinkName := StrPas(@Buffer[0]);
end;

function DriverOf(const DevicePath: string): string;
var
  Link: string;
begin
  { A bound device has a `driver' symlink; its basename is the module name. }
  Link := ReadLinkName(DevicePath + '/driver');
  if Link = '' then
    DriverOf := ''
  else
    DriverOf := ExtractFileName(Link);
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
  { local_path обов'язковий: Python кладе його першим полем identity, і саме з
    нього читається адреса пристрою. Без нього дві реалізації неможливо
    зіставити за пристроями - і паритетний тест показав саме це. }
  Write(',"identity":{"local_path":"/bus/pci/devices/', JsonEscape(Name), '",');
  Write('"vendor_id":"', JsonEscape(D.VendorId), '"');
  Write(',"device_id":"', JsonEscape(D.ProductId), '"');
  if D.SubsystemVendorId <> '' then
    Write(',"subsystem_vendor_id":"', JsonEscape(D.SubsystemVendorId), '"');
  if D.SubsystemDeviceId <> '' then
    Write(',"subsystem_device_id":"', JsonEscape(D.SubsystemDeviceId), '"');
  Write('}');
  { Словник статусів мусить бути той самий, що в Python-колекторі:
    bound / none-known / unknown. "unbound" не зустрічається ніде в Python,
    тому паритетний тест на ньому б падав - і правильно. }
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

{ Обов'язкові поля схеми 1.0.0, які раніше не писались: без них звіт не проходить
  перевірку споживача. Нічого не вгадується: що не відомо, те "unknown". }
function ArchitectureName: string;
begin
  ArchitectureName := 'unknown';
{$IFDEF CPUX86_64}
  ArchitectureName := 'x86_64';
{$endif}
{$IFDEF CPUAARCH64}
  ArchitectureName := 'aarch64';
{$endif}
{$IFDEF CPUI386}
  ArchitectureName := 'i686';
{$endif}
end;

function BootModeName: string;
begin
  if DirectoryExists('/sys/firmware/efi') then
    BootModeName := 'uefi'
  else if DirectoryExists('/sys/firmware') then
    BootModeName := 'bios'
  else
    BootModeName := 'unknown';
end;

function ReportIdNow: string;
begin
  ReportIdNow := 'hwcheck-' + FormatDateTime('yyyymmddhhnnss', LocalTimeToUniversal(Now)) +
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

{ Самотест чистих функцій: CategoryOf, JsonEscape і ArchitectureName нічого не
  читають із sysfs і нічого не пишуть, тому їх можна перевірити без PCI-шини,
  без root і без фікстур. Запуск: ./wsm-hwcheck --selftest; код виходу - кількість
  збоїв, тож 0 і є зелений результат. }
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

  { CategoryOf: клас sysfs 0xCCSShh -> назва категорії з enum схеми 1.0.0. }
  Check(CategoryOf('0x030000') = 'gpu', 'CategoryOf 0x030000 -> gpu');
  Check(CategoryOf('0x020000') = 'network', 'CategoryOf 0x020000 -> network');
  Check(CategoryOf('0x040300') = 'audio', 'CategoryOf 0x040300 -> audio');
  Check(CategoryOf('0x010601') = 'storage-controller',
        'CategoryOf 0x010601 -> storage-controller');
  Check(CategoryOf('0x0c0330') = 'usb-controller', 'CategoryOf 0x0c0330 -> usb-controller');
  Check(CategoryOf('0x060000') = 'other', 'CategoryOf 0x060000 -> other');
  { Префікс 0x необов'язковий, регістр не має значення, порожній клас - "other". }
  Check(CategoryOf('030000') = 'gpu', 'CategoryOf без префікса 0x -> gpu');
  Check(CategoryOf('0X0300') = 'gpu', 'CategoryOf у верхньому регістрі -> gpu');
  Check(CategoryOf('') = 'other', 'CategoryOf порожній -> other');

  { JsonEscape: лапка й зворотна коса екрануються, керівні символи - у \uXXXX. }
  Check(JsonEscape('') = '', 'JsonEscape порожній -> порожній');
  Check(JsonEscape('abc') = 'abc', 'JsonEscape не чіпає звичайний текст');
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
  Check(JsonEscape('a"b') = 'a\"b', 'JsonEscape екранує лапку всередині рядка');

  { ArchitectureName: лише з відомого переліку, ніколи не порожній. }
  Arch := ArchitectureName;
  Check((Arch = 'x86_64') or (Arch = 'aarch64') or (Arch = 'i686') or (Arch = 'unknown'),
        'ArchitectureName з відомого переліку, а не порожній: ' + Arch);

  if Fails = 0 then
    WriteLn('wsm-hwcheck selftest: 0 збоїв, усі перевірки пройдено')
  else
    WriteLn('wsm-hwcheck selftest: ', Fails, ' збоїв');
  RunSelfTest := Fails;
end;

var
  SearchRec: TSearchRec;
  First: Boolean;
  Found: Boolean;
  Count: LongInt;
begin
  { Самотест - окремий режим роботи, тому стоїть перед першою перевіркою аргументів.
    Умовна компіляція тут обов'язкова: ParamCount/ParamStr потягли б args_get у
    WASI-збирання, а воно цього імпорту не оголошує - тому гілка лишається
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
    каталоги, і фільтр за faDirectory відкидав їх усі. Паритетний тест це
    показав одразу: Python бачив десятки пристроїв, нативна версія - нуль.
    Тому беремо все, а каталог перевіряємо через DirectoryExists, яка йде за
    symlink-ом. }
  if FindFirst(PciDevices + '/*', faAnyFile, SearchRec) = 0 then
  begin
    repeat
      if (SearchRec.Name = '.') or (SearchRec.Name = '..') then
        Continue;
      if not DirectoryExists(PciDevices + '/' + SearchRec.Name) then
        Continue;
      EmitDevice(PciDevices + '/' + SearchRec.Name, First);
      Inc(Count);
      Found := True;
    until FindNext(SearchRec) <> 0;
    FindClose(SearchRec);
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
