{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Що можна кинути на що.

  Пряма маніпуляція без прихованої магії: якщо кидок неможливий -
  інтерфейс не дає його зробити взагалі, а не повідомляє про помилку
  після. Тому рішення ухвалюється ДО дії, чистою функцією над двома
  видами об'єктів.

  Три відповіді, не дві:
    dvAllow         - можна, без питань;
    dvNeedsConfirm  - можна, але з явним підтвердженням (руйнівне);
    dvDeny          - не можна, і крапка.

  Двох відповідей мало: "видалити пакет" і "встановити пакет" - обидва
  дозволені, але одне з них незворотне. }

unit vy_drop;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

type
  TObjectKind = (okFile, okFolder, okPackage, okProgram, okDevice,
                 okDisk, okTrash);

  TDropVerdict = (dvAllow, dvNeedsConfirm, dvDeny);

{ Рішення про кидок. Ніколи не кидає винятків і не має стану. }
function DropVerdict(Source, Target: TObjectKind): TDropVerdict;

{ Коротке пояснення зрозумілою мовою - для підказки під курсором.
  Літерали явно AnsiString: їхні байти вже UTF-8, і конкатенація лишається
  у типі рядка цього модуля без неявного UnicodeString-переходу. }
function DropReason(Source, Target: TObjectKind): string;

{ Рішення з урахуванням обставин: ідея з Lisa - ціль підсвічується лише
  тоді, коли кидок справді можливий, а не лише коли він можливий за видами.
  Перевірки йдуть від найважливішої: спершу "чому ні", і лише тоді вид. }
type
  TDropWhy = (
    dwOk,              { причин відмовляти нема }
    dwKindDenied,      { цей вид на цей вид не кладуть }
    dwIntoSelf,        { тека сама в себе чи у свого нащадка: петля }
    dwDiskWithOthers,  { диск разом із чимось іншим }
    dwTargetBusy,      { ціль зараз копіюється або переноситься }
    dwNoSpace          { на цілі бракує місця }
  );

  TDropContext = record
    SourceCount: LongInt;      { скільки предметів кидають разом }
    HasDisk: Boolean;          { серед них є диск }
    IntoSelfOrDescendant: Boolean;
    TargetBusy: Boolean;
    NeededBlocks: Int64;       { скільки місця потрібно; 0 якщо невідомо }
    FreeBlocks: Int64;         { скільки вільно; береться до уваги лише при Needed > 0 }
  end;

{ Контекст для одного предмета: усе нейтральне. }
procedure DropContextInit(var Context: TDropContext);

{ Чому кидок неможливий (dwOk - можливий). }
function DropWhy(Source, Target: TObjectKind;
  const Context: TDropContext): TDropWhy;

{ Підсумкове рішення: те, що й DropVerdict, але dvDeny при будь-якій причині. }
function DropVerdictIn(Source, Target: TObjectKind;
  const Context: TDropContext): TDropVerdict;

{ Назва виду об'єкта - для показу й для тестів. }
function ObjectKindName(K: TObjectKind): string;

implementation

function ObjectKindName(K: TObjectKind): string;
var
  KindOrdinal: LongInt;
begin
  { FPC 3.3.1 аналізує повноту enum-case і позначає його else як
    недосяжний. Перемикаємося за ordinal цілого типу, щоб зберегти
    резервну відповідь і для пошкодженого значення enum. }
  KindOrdinal := Ord(K);
  case KindOrdinal of
    Ord(okFile): ObjectKindName := AnsiString('файл');
    Ord(okFolder): ObjectKindName := AnsiString('тека');
    Ord(okPackage): ObjectKindName := AnsiString('пакет');
    Ord(okProgram): ObjectKindName := AnsiString('програма');
    Ord(okDevice): ObjectKindName := AnsiString('пристрій');
    Ord(okDisk): ObjectKindName := AnsiString('диск');
    Ord(okTrash): ObjectKindName := AnsiString('кошик');
  else
    { Невідомий вид не маскуємо порожнім рядком: підказка під курсором
      мусить чесно сказати, що об'єкт невідомий. }
    ObjectKindName := AnsiString('невідомий об''єкт');
  end;
end;

function DropVerdict(Source, Target: TObjectKind): TDropVerdict;
begin
  { Кошик: приймає файли, теки, пакети, програми. Пристрої й диски -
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

  { Програма відкриває файл або теку. Пакет на програму - ні. }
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

  { Файл, пакет, програма як ціль - не приймають нічого. }
  DropVerdict := dvDeny;
end;

procedure DropContextInit(var Context: TDropContext);
begin
  Context.SourceCount := 1;
  Context.HasDisk := False;
  Context.IntoSelfOrDescendant := False;
  Context.TargetBusy := False;
  Context.NeededBlocks := 0;
  Context.FreeBlocks := 0;
end;

function DropWhy(Source, Target: TObjectKind;
  const Context: TDropContext): TDropWhy;
begin
  if DropVerdict(Source, Target) = dvDeny then
    Exit(dwKindDenied);
  if Context.IntoSelfOrDescendant then
    Exit(dwIntoSelf);
  if (Context.SourceCount > 1) and (Context.HasDisk or (Source = okDisk)) then
    Exit(dwDiskWithOthers);
  if Context.TargetBusy then
    Exit(dwTargetBusy);
  { У кошик "місце" не потрібне: це відкладене видалення. }
  if (Target <> okTrash) and (Context.NeededBlocks > 0) and
     (Context.NeededBlocks > Context.FreeBlocks) then
    Exit(dwNoSpace);
  DropWhy := dwOk;
end;

function DropVerdictIn(Source, Target: TObjectKind;
  const Context: TDropContext): TDropVerdict;
begin
  if DropWhy(Source, Target, Context) <> dwOk then
    Exit(dvDeny);
  DropVerdictIn := DropVerdict(Source, Target);
end;

function DropReason(Source, Target: TObjectKind): string;
begin
  case DropVerdict(Source, Target) of
    dvAllow:
      begin
        if (Target = okDisk) and (Source = okPackage) then
          DropReason := AnsiString('встановити пакет на диск')
        else if (Target = okProgram) and (Source = okFile) then
          DropReason := AnsiString('відкрити файл програмою')
        else
          DropReason := AnsiString('покласти ') + ObjectKindName(Source) +
            AnsiString(' у ') + ObjectKindName(Target);
      end;
    dvNeedsConfirm:
      DropReason := AnsiString('видалити ') + ObjectKindName(Source) +
        AnsiString(' - це незворотно');
    dvDeny:
      DropReason := ObjectKindName(Source) + AnsiString(' не можна покласти на ') +
        ObjectKindName(Target);
  end;
end;

end.
