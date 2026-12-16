{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперевірка чистої логіки vy_hw_modules.

  Модуль вирішує, які модулі ядра покласти в initrd. Помилка тут — це
  машина, що не завантажилась, або initrd, у який поклали зайве. Тому
  перевіряємо не «функція викликалась», а конкретні відповіді.

  Перевіряються лише чисті функції: HwFnMatch, HwInitrdWanted,
  HwFingerprint. Решта читає /sys і потребує справжнього дерева.

  Що закріплено:

    - HwFnMatch: *, ?, [a-z], [!a-z], кінець рядка, незакритий [ ;
    - HwInitrdWanted: сховище PCI, USB-контролер, HID, virtio-блок;
    - HwFingerprint: порядок не важливий, повтори не важливі,
      порожній список дає сталий відбиток.
}

program vy_hw_modules_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  vy_hw_modules;

var
  Failures: LongInt;

procedure Check(Ok: Boolean; const What: string);
begin
  if not Ok then
  begin
    WriteLn('FAIL: ', What);
    Inc(Failures);
  end;
end;

function ListOf(const A, B, C: string): THwModList;
begin
  SetLength(Result, 3);
  Result[0] := A;
  Result[1] := B;
  Result[2] := C;
end;

function TwoOf(const A, B: string): THwModList;
begin
  SetLength(Result, 2);
  Result[0] := A;
  Result[1] := B;
end;

var
  Empty: THwModList;
begin
  Failures := 0;

  { 1. HwFnMatch: зірочка. }
  Check(HwFnMatch('*', ''), 'FnMatch: * збігається з порожнім');
  Check(HwFnMatch('*', 'будь-що'), 'FnMatch: * збігається з усім');
  Check(HwFnMatch('a*', 'abc'), 'FnMatch: a* з abc');
  Check(not HwFnMatch('a*', 'bbc'), 'FnMatch: a* не з bbc');
  Check(HwFnMatch('*c', 'abc'), 'FnMatch: *c з abc');
  Check(HwFnMatch('a*c', 'abc'), 'FnMatch: a*c з abc');
  Check(HwFnMatch('a*c', 'ac'), 'FnMatch: a*c з ac — зірочка бере й нуль');
  Check(not HwFnMatch('a*c', 'abd'), 'FnMatch: a*c не з abd');

  { 2. HwFnMatch: знак питання — рівно один символ. }
  Check(HwFnMatch('a?c', 'abc'), 'FnMatch: a?c з abc');
  Check(not HwFnMatch('a?c', 'ac'), 'FnMatch: a?c не з ac — ? обов''язковий');
  Check(not HwFnMatch('a?c', 'abbc'), 'FnMatch: a?c не з abbc');

  { 3. HwFnMatch: набори. }
  Check(HwFnMatch('[abc]', 'b'), 'FnMatch: [abc] з b');
  Check(not HwFnMatch('[abc]', 'd'), 'FnMatch: [abc] не з d');
  Check(HwFnMatch('[a-z]', 'q'), 'FnMatch: [a-z] з q');
  Check(not HwFnMatch('[a-z]', 'Q'), 'FnMatch: [a-z] не з Q — регістр важливий');
  Check(HwFnMatch('[!a-z]', 'Q'), 'FnMatch: [!a-z] з Q');
  Check(not HwFnMatch('[!a-z]', 'q'), 'FnMatch: [!a-z] не з q');
  Check(HwFnMatch('[^a-z]', 'Q'), 'FnMatch: [^a-z] — теж заперечення');

  { 4. HwFnMatch: зіпсований набір не збігається ні з чим. }
  Check(not HwFnMatch('[abc', 'a'), 'FnMatch: незакритий [ не збігається');
  Check(not HwFnMatch('[]', 'a'), 'FnMatch: порожній [] не збігається');

  { 5. HwFnMatch: справжні модалиаси. }
  Check(HwFnMatch('pci:v00008086d*', 'pci:v00008086d00001234'), 'FnMatch: PCI-шаблон');
  Check(not HwFnMatch('pci:v00008086d*', 'pci:v000010DEd00001C82'),
        'FnMatch: чужий виробник не збігається');

  { 6. HwInitrdWanted: сховище PCI (клас 01) — так. }
  Check(HwInitrdWanted('pci:v00008086d0000282As00001021bc01sc06i01'),
        'InitrdWanted: PCI-сховище bc01');
  Check(HwInitrdWanted('pci:v00008086d0000282As00001021bc01sc08i02'),
        'InitrdWanted: PCI-сховище bc01, інший підклас');

  { 7. HwInitrdWanted: USB-контролер (0C/03) — так. }
  Check(HwInitrdWanted('pci:v00008086d0000A36Ds00008086bc0Csc03i30'),
        'InitrdWanted: USB-контролер bc0C sc03');

  { 8. HwInitrdWanted: відео й мережа — ні. }
  Check(not HwInitrdWanted('pci:v000010DEd00001C82s00001043bc03sc00i00'),
        'InitrdWanted: відео bc03 — не в initrd');
  Check(not HwInitrdWanted('pci:v00008086d000015B8s00001043bc02sc00i00'),
        'InitrdWanted: мережа bc02 — не в initrd');

  { 9. HwInitrdWanted: USB-накопичувач і HID — так, інше — ні. }
  Check(HwInitrdWanted('usb:v1D6Bp0002d0515dc09dsc00dp01ic08isc06ip50'),
        'InitrdWanted: usb ic08 накопичувач');
  Check(HwInitrdWanted('usb:v046DpC52Bd2410dc00dsc00dp00ic03isc01ip01'),
        'InitrdWanted: usb ic03 HID');
  Check(not HwInitrdWanted('usb:v046DpC52Bd2410dc00dsc00dp00ic01isc01ip00'),
        'InitrdWanted: usb ic01 аудіо — не в initrd');

  { 10. HwInitrdWanted: virtio-блок і 9p. }
  Check(HwInitrdWanted('virtio:d00000002v00001AF4'),
        'InitrdWanted: virtio-блок d00000002');
  Check(HwInitrdWanted('virtio:d00000009v00001AF4'),
        'InitrdWanted: virtio-9p d00000009');
  Check(not HwInitrdWanted('virtio:d00000001v00001AF4'),
        'InitrdWanted: virtio-net d00000001 — не в initrd');

  { 11. HwInitrdWanted: невідомий префікс — ні, без падіння. }
  Check(not HwInitrdWanted(''), 'InitrdWanted: порожній — ні');
  Check(not HwInitrdWanted('acpi:PNP0A03'), 'InitrdWanted: acpi — ні');

  { 12. HwFingerprint: сталість і незалежність від порядку. }
  SetLength(Empty, 0);
  Check(HwFingerprint(Empty) = 'cbf29ce484222325',
        'Fingerprint: порожній список = зсув FNV-1a, а є «' + HwFingerprint(Empty) + '»');
  Check(HwFingerprint(ListOf('a', 'b', 'c')) = HwFingerprint(ListOf('c', 'b', 'a')),
        'Fingerprint: порядок не важливий');
  Check(HwFingerprint(ListOf('a', 'a', 'b')) = HwFingerprint(TwoOf('a', 'b')),
        'Fingerprint: повтори не важливі');
  Check(HwFingerprint(ListOf('a', 'b', 'c')) <> HwFingerprint(ListOf('a', 'b', 'd')),
        'Fingerprint: різні набори — різні відбитки');
  Check(Length(HwFingerprint(ListOf('a', 'b', 'c'))) = 16,
        'Fingerprint: 16 шістнадцяткових знаків');

  if Failures = 0 then
    WriteLn('PASS: чиста логіка vy_hw_modules — контракт виконано')
  else
  begin
    WriteLn('vy_hw_modules selftest: ', Failures, ' збоїв');
    Halt(1);
  end;
end.
