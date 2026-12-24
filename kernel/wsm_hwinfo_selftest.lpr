{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест рядків вікна ~Залізо~. Без заліза: факти підставні. }
program wsm_hwinfo_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  wsm_hwinfo;

var
  Checks, Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

procedure Eq(const Name, Got, Want: string);
begin
  Check(Name + ': «' + Got + '»', Got = Want);
end;

function LineOf(const Info: TWsmHwInfo; Index: LongInt): string;
begin
  if not WsmHwInfoLine(Info, Index, Result) then
    Result := '<немає>';
end;

{ Чотири байти тексту як регістр CPUID (молодший байт перший). }
function Reg(const S: ShortString): LongWord;
var
  I: LongInt;
begin
  Result := 0;
  for I := 1 to Length(S) do
    Result := Result or (LongWord(Ord(S[I])) shl (8 * (I - 1)));
end;

function Pci(Bus, Dev, Func: Byte; Vendor, Device: Word; C, S, P: Byte): TWsmHwPci;
begin
  Result.Bus := Bus;
  Result.Dev := Dev;
  Result.Func := Func;
  Result.Vendor := Vendor;
  Result.Device := Device;
  Result.ClassCode := C;
  Result.SubClass := S;
  Result.ProgIf := P;
end;

var
  I: TWsmHwInfo;
  Line: string;
  N: LongInt;
begin
  { Назва процесора: пробіли на початку й подвійні всередині прибираються, нуль кінчає. }
  Eq('brand', WsmHwBrandText([Reg('  In'), Reg('tel '), Reg(' Cor'), Reg('e  i'), Reg('5'#0'xx')]),
    'Intel Core i5');
  Eq('brand empty', WsmHwBrandText([0, 0, 0, 0]), '');

  FillChar(I, SizeOf(I), 0);
  Check('unknown has no lines', not WsmHwInfoLine(I, 0, Line));

  I.Known := True;
  I.Brand := 'Intel Core i5-6400';
  I.Vendor := 'GenuineIntel';
  I.Family := 6;
  I.Model := 94;
  I.Level := 3;
  I.Threads := 4;
  I.MemKiB := 16646144;
  I.ScreenWidth := 1920;
  I.ScreenHeight := 1080;
  I.Pci[0] := Pci(0, 0, 0, $8086, $191F, $06, $00, $00);
  I.Pci[1] := Pci(0, $14, 0, $8086, $A12F, $0C, $03, $30);
  I.Pci[2] := Pci(0, $17, 0, $8086, $A102, $01, $06, $01);
  I.Pci[3] := Pci(2, 0, 0, $10EC, $8168, $02, $00, $00);
  I.Pci[4] := Pci(1, 0, 0, $10DE, $1C82, $03, $00, $00);
  I.Pci[5] := Pci(3, 0, 0, $ABCD, $0001, $FF, $00, $00);
  I.Pci[6] := Pci(0, 4, 0, $1AF4, $1001, $01, $00, $00);
  I.PciStored := 7;
  I.PciTotal := 7;

  Eq('cpu', LineOf(I, 0), 'Процесор: Intel Core i5-6400');
  Eq('level', LineOf(I, 1), 'x86-64-v3, потоків 4, родина 6, модель 94');
  Eq('memory', LineOf(I, 2), 'Пам''ять: 16256 МіБ придатної');
  Eq('screen', LineOf(I, 3), 'Екран: 1920x1080');
  Eq('count', LineOf(I, 4), 'Пристроїв PCI: 7');
  Eq('bridge has no verdict', LineOf(I, 5), '00:00.0 міст процесора: Intel 191f');
  Eq('xhci', LineOf(I, 6), '00:14.0 USB 3: Intel a12f, є драйвер');
  Eq('sata', LineOf(I, 7), '00:17.0 диски SATA: Intel a102, є драйвер');
  Eq('network', LineOf(I, 8), '02:00.0 мережа: Realtek 8168, без драйвера');
  Eq('video', LineOf(I, 9), '01:00.0 відео: NVIDIA 1c82, екран від прошивки');
  Eq('unknown vendor and class', LineOf(I, 10), '03:00.0 пристрій: abcd 0001, без драйвера');
  Eq('virtio disk', LineOf(I, 11), '00:04.0 диски: QEMU 1001, є драйвер');
  Eq('past end', LineOf(I, 12), '<немає>');
  Eq('negative', LineOf(I, -1), '<немає>');

  { Кожен рядок мусить уміститися в пункт списку вікна (string[95]). }
  for N := 0 to 11 do
    Check('fits list item', Length(LineOf(I, N)) <= 95);

  { Порожні факти називаються невідомими, а не нулями. }
  I.Brand := '';
  I.Level := 0;
  I.Threads := 0;
  I.MemKiB := 0;
  I.ScreenWidth := 0;
  I.PciStored := 0;
  I.PciTotal := 80;
  Eq('vendor instead of brand', LineOf(I, 0), 'Процесор: GenuineIntel');
  Eq('no level', LineOf(I, 1), 'нижче x86-64-v1, родина 6, модель 94');
  Eq('no memory', LineOf(I, 2), 'Пам''ять: невідомо');
  Eq('no screen', LineOf(I, 3), 'Екран: невідомо');
  Eq('truncated list is said', LineOf(I, 4), 'Пристроїв PCI: 80, показано 0');

  { Хук читає глобальний знімок. }
  WsmHwInfo := I;
  Check('hook', WsmHwLine(0, Line) and (Line = 'Процесор: GenuineIntel'));

  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures > 0 then
    Halt(1);
  WriteLn('WSM_HWINFO_SELFTEST=PASS');
end.
