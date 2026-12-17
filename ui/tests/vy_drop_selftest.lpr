{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_drop_selftest;
{$mode objfpc}{$H+}
uses SysUtils, vy_drop;
var
  Fails, Checks: LongInt;
  Kind, Source, Target: TObjectKind;
  NameText, ReasonText: ShortString;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

begin
  Fails := 0; Checks := 0;
  WriteLn('== Кидки між обʼєктами ==');

  { дозволені }
  Check('пакет на диск — встановити',
    DropVerdict(okPackage, okDisk) = dvAllow);
  Check('файл у теку — покласти',
    DropVerdict(okFile, okFolder) = dvAllow);
  Check('тека в теку — покласти',
    DropVerdict(okFolder, okFolder) = dvAllow);
  Check('файл на програму — відкрити',
    DropVerdict(okFile, okProgram) = dvAllow);

  { руйнівні — з підтвердженням }
  Check('файл у кошик — підтвердити',
    DropVerdict(okFile, okTrash) = dvNeedsConfirm);
  Check('пакет у кошик — підтвердити',
    DropVerdict(okPackage, okTrash) = dvNeedsConfirm);

  { заборонені }
  Check('пристрій у кошик — ніколи',
    DropVerdict(okDevice, okTrash) = dvDeny);
  Check('диск у кошик — ніколи',
    DropVerdict(okDisk, okTrash) = dvDeny);
  Check('пристрій на диск — ніколи',
    DropVerdict(okDevice, okDisk) = dvDeny);
  Check('пакет на програму — ніколи',
    DropVerdict(okPackage, okProgram) = dvDeny);
  Check('щось на пристрій — ніколи',
    DropVerdict(okFile, okDevice) = dvDeny);
  Check('на файл — ніколи',
    DropVerdict(okFile, okFile) = dvDeny);

  { пояснення }
  Check('пояснення встановлення',
    DropReason(okPackage, okDisk) = 'встановити пакет на диск');
  Check('пояснення видалення містить «незворотно»',
    Pos('незворотно', DropReason(okFile, okTrash)) > 0);
  Check('пояснення заборони повне',
    DropReason(okDevice, okDisk) =
      'пристрій не можна покласти на диск');

  { Усі назви й пояснення повертаються bounded ShortString.
    Перевіряємо кожний елемент переліку та всі 49 пар. }
  for Kind := Low(TObjectKind) to High(TObjectKind) do
  begin
    NameText := ObjectKindName(Kind);
    Check('назва обʼєкта bounded (' + IntToStr(Ord(Kind)) + ')',
      (NameText <> '') and (Length(NameText) <= 255));
  end;

  for Source := Low(TObjectKind) to High(TObjectKind) do
    for Target := Low(TObjectKind) to High(TObjectKind) do
    begin
      ReasonText := DropReason(Source, Target);
      Check('пояснення bounded (' + IntToStr(Ord(Source)) + ',' +
        IntToStr(Ord(Target)) + ')',
        (ReasonText <> '') and (Length(ReasonText) <= 255));
    end;

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
