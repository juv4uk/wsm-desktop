{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_drop_selftest;
{$mode objfpc}{$H+}
uses SysUtils, vy_drop;
var Fails, Checks: LongInt;

const
  DropReasonMaxBytes = 255;
  { Еталонні UTF-8 назви всіх варіантів TObjectKind. }
  ExpectedNames: array[TObjectKind] of string = (
    'файл', 'тека', 'пакет', 'програма', 'пристрій', 'диск', 'кошик'
  );

  ExpectedVerdicts: array[TObjectKind, TObjectKind] of TDropVerdict = (
    (dvDeny, dvAllow, dvDeny, dvAllow, dvDeny, dvAllow, dvNeedsConfirm),
    (dvDeny, dvAllow, dvDeny, dvAllow, dvDeny, dvAllow, dvNeedsConfirm),
    (dvDeny, dvDeny, dvDeny, dvDeny, dvDeny, dvAllow, dvNeedsConfirm),
    (dvDeny, dvDeny, dvDeny, dvDeny, dvDeny, dvDeny, dvNeedsConfirm),
    (dvDeny, dvDeny, dvDeny, dvDeny, dvDeny, dvDeny, dvDeny),
    (dvDeny, dvDeny, dvDeny, dvDeny, dvDeny, dvDeny, dvDeny),
    (dvDeny, dvDeny, dvDeny, dvDeny, dvDeny, dvDeny, dvDeny)
  );

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

{ Незалежний еталон форматування. Назви беруться з таблиці вище,
  а не з ObjectKindName: тест може виявити обрізання обох API. }
function ExpectedReason(Source, Target: TObjectKind): string;
begin
  case ExpectedVerdicts[Source, Target] of
    dvAllow:
      begin
        if (Target = okDisk) and (Source = okPackage) then
          Result := 'встановити пакет на диск'
        else if (Target = okProgram) and (Source = okFile) then
          Result := 'відкрити файл програмою'
        else
          Result := 'покласти ' + ExpectedNames[Source] + ' у ' +
            ExpectedNames[Target];
      end;
    dvNeedsConfirm:
      Result := 'видалити ' + ExpectedNames[Source] + ' — це незворотно';
    dvDeny:
      Result := ExpectedNames[Source] + ' не можна покласти на ' +
        ExpectedNames[Target];
  end;
end;

procedure TestBoundedDescriptions;
var
  Kind, Source, Target: TObjectKind;
  ActualName, ActualReason: ShortString;
  Expected: string;
begin
  { Кожне ім'я мусить збігатися з повним еталоном у байтах UTF-8. }
  for Kind := Low(TObjectKind) to High(TObjectKind) do
  begin
    ActualName := ObjectKindName(Kind);
    Check(Format('повна назва виду %d', [Ord(Kind)]),
      (Length(ExpectedNames[Kind]) <= DropReasonMaxBytes) and
      (ActualName = ExpectedNames[Kind]) and
      (Length(ActualName) = Length(ExpectedNames[Kind])));
  end;

  { 7 × 7 = 49 комбінацій. Звіряємо повний текст, не лише його межу:
    ShortString не повинен непомітно обрізати назву чи пояснення. }
  for Source := Low(TObjectKind) to High(TObjectKind) do
    for Target := Low(TObjectKind) to High(TObjectKind) do
    begin
      Check(Format('очікуваний вердикт %d → %d',
        [Ord(Source), Ord(Target)]),
        DropVerdict(Source, Target) = ExpectedVerdicts[Source, Target]);

      ActualReason := DropReason(Source, Target);
      Expected := ExpectedReason(Source, Target);
      Check(Format('повне пояснення %d → %d', [Ord(Source), Ord(Target)]),
        (Length(Expected) <= DropReasonMaxBytes) and
        (ActualReason = Expected) and
        (Length(ActualReason) = Length(Expected)));
    end;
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
  Check('пояснення заборони називає обидва',
    (Pos('пристрій', DropReason(okDevice, okDisk)) > 0) and
    (Pos('диск', DropReason(okDevice, okDisk)) > 0));

  { усі імена та всі пари мають повертати повний bounded-текст }
  TestBoundedDescriptions;

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
