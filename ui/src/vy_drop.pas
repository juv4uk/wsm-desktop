{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Що можна кинути на що.

  Пряма маніпуляція без прихованої магії: якщо кидок неможливий —
  інтерфейс не дає його зробити взагалі, а не повідомляє про помилку
  після. Тому рішення ухвалюється ДО дії, чистою функцією над двома
  видами об''єктів.

  Три відповіді, не дві:
    dvAllow         — можна, без питань;
    dvNeedsConfirm  — можна, але з явним підтвердженням (руйнівне);
    dvDeny          — не можна, і крапка.

  Двох відповідей мало: «видалити пакет» і «встановити пакет» — обидва
  дозволені, але одне з них незворотне. }

unit vy_drop;

{$mode objfpc}{$H+}{$codepage utf8}

interface

type
  TObjectKind = (okFile, okFolder, okPackage, okProgram, okDevice,
                 okDisk, okTrash);

  TDropVerdict = (dvAllow, dvNeedsConfirm, dvDeny);

{ Рішення про кидок. Ніколи не кидає винятків і не має стану. }
function DropVerdict(Source, Target: TObjectKind): TDropVerdict;

{ Коротке пояснення зрозумілою мовою — для підказки під курсором. }
function DropReason(Source, Target: TObjectKind): string;

{ Назва виду об''єкта — для показу й для тестів. }
function ObjectKindName(K: TObjectKind): string;

implementation

function ObjectKindName(K: TObjectKind): string;
begin
  case K of
    okFile: Result := 'файл';
    okFolder: Result := 'тека';
    okPackage: Result := 'пакет';
    okProgram: Result := 'програма';
    okDevice: Result := 'пристрій';
    okDisk: Result := 'диск';
    okTrash: Result := 'кошик';
  else
    { Невідомий вид не маскуємо порожнім рядком: підказка під курсором
      мусить чесно сказати, що об'єкт невідомий. }
    Result := 'невідомий об''єкт';
  end;
end;

function DropVerdict(Source, Target: TObjectKind): TDropVerdict;
begin
  { Кошик: приймає файли, теки, пакети, програми. Пристрої й диски —
    ніколи: викинути залізо в кошик не має сенсу, і краще, щоб
    інтерфейс цього не дозволяв, ніж пояснював. }
  if Target = okTrash then
  begin
    case Source of
      okFile, okFolder, okPackage, okProgram: Exit(dvNeedsConfirm);
      else Exit(dvDeny);
    end;
  end;

  { Диск приймає пакет (встановити) і файли (покласти). Пристрій на
    диск не кладуть. }
  if Target = okDisk then
  begin
    case Source of
      okPackage, okFile, okFolder: Exit(dvAllow);
      else Exit(dvDeny);
    end;
  end;

  { Програма відкриває файл або теку. Пакет на програму — ні. }
  if Target = okProgram then
  begin
    case Source of
      okFile, okFolder: Exit(dvAllow);
      else Exit(dvDeny);
    end;
  end;

  { Тека приймає файли й теки. }
  if Target = okFolder then
  begin
    case Source of
      okFile, okFolder: Exit(dvAllow);
      else Exit(dvDeny);
    end;
  end;

  { На пристрій не кидають нічого: залізо не приймає вміст. }
  if Target = okDevice then Exit(dvDeny);

  { Файл, пакет, програма як ціль — не приймають нічого. }
  Result := dvDeny;
end;

function DropReason(Source, Target: TObjectKind): string;
begin
  case DropVerdict(Source, Target) of
    dvAllow:
      begin
        if (Target = okDisk) and (Source = okPackage) then
          Result := 'встановити пакет на диск'
        else if (Target = okProgram) and (Source = okFile) then
          Result := 'відкрити файл програмою'
        else
          Result := UTF8String('покласти ') + ObjectKindName(Source) +
            UTF8String(' у ') + ObjectKindName(Target);
      end;
    dvNeedsConfirm:
      Result := UTF8String('видалити ') + ObjectKindName(Source) +
        UTF8String(' — це незворотно');
    dvDeny:
      Result := ObjectKindName(Source) + UTF8String(' не можна покласти на ') +
        ObjectKindName(Target);
  end;
end;

end.
