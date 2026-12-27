{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Модель "чарівних лінз" - прозорих шарів, які наводять на об'єкт і
  показують його суть без меню й без терміналу.

  Це ЛИШЕ модель: яка лінза до якого об'єкта й що вона показує. Ні
  малювання, ні вводу тут немає - щоб контракт можна було перевірити
  селфтестом, не піднімаючи інтерфейс.

  Головне правило: лінза НЕ ЗМІНЮЄ об'єкт. Вона лише показує. Лінза,
  яка може змінити, - це небезпечна кнопка під виглядом скла.
}
{$mode fpc}{$H-}{$CODEPAGE UTF8}
unit vy_lens;

interface

type
  { Що саме лежить під лінзою. }
  TLensSubject = (
    lsNothing,     { порожнє місце столу }
    lsPackage,     { пакет bazar }
    lsDevice,      { пристрій заліза }
    lsProgram,     { програма }
    lsDocument     { документ }
  );

  { Який шар показувати. }
  TLensKind = (
    lkNone,        { лінза не потрібна }
    lkTrust,       { рівень довіри й причина }
    lkHardware,    { карта заліза }
    lkProgram      { що це за програма й чим вона є }
  );

  { Обмежений рядок для значення лінзи. Окремий тип, бо FPC не
    дозволяє string[63] прямо в параметрі ("cannot contain local type
    definitions"), а тримати в підмножині необмежений string - марно
    витрачати бюджет. }
  TLensValue = string[63];

  TLensInfo = record
    Kind: TLensKind;
    Title: string[31];
    { Що лінза показує. Заповнює ТОЙ, ХТО ЗНАЄ ДАНІ: інтерфейс не
      тягне юніт інструментів і не знає, звідки взято рядок. }
    Value: TLensValue;
    { Чи лінза лише читає. Завжди True - поле є, щоб це було видно
      в структурі, а не тільки в коментарі. }
    ReadOnly: Boolean;
  end;

{ Яка лінза до цього об'єкта. }
function LensFor(Subject: TLensSubject): TLensKind;

{ Повний опис лінзи для об'єкта. }
function LensInfo(Subject: TLensSubject): TLensInfo;

{ Чи лінза щось показує взагалі. }
function LensShows(Subject: TLensSubject): Boolean;

{ Опис лінзи зі значенням від джерела даних.

  Межа навмисна: сюди приходить ГОТОВИЙ рядок, а не тип із
  tools/pascal. Інтерфейс не має залежати від інструментів - інакше
  "ядро й інтерфейс одне ціле" перетворюється на тягар.

  Порожнє значення не стає "все гаразд": лінза лишається без вмісту,
  і це видно. }
function LensWithValue(Subject: TLensSubject;
  const Value: TLensValue): TLensInfo;

implementation

function LensFor(Subject: TLensSubject): TLensKind;
begin
  case Subject of
    lsPackage:  LensFor := lkTrust;
    lsDevice:   LensFor := lkHardware;
    lsProgram:  LensFor := lkProgram;
    { Документ показує себе сам: вміст і є його суть. }
    lsDocument: LensFor := lkNone;
    lsNothing:  LensFor := lkNone;
  else
    { Невідомий об'єкт - не вгадуємо. }
    LensFor := lkNone;
  end;
end;

function LensInfo(Subject: TLensSubject): TLensInfo;
begin
  LensInfo.Kind := LensFor(Subject);
  LensInfo.ReadOnly := True;
  case LensInfo.Kind of
    lkTrust:    LensInfo.Title := 'довіра';
    lkHardware: LensInfo.Title := 'залізо';
    lkProgram:  LensInfo.Title := 'програма';
  else
    LensInfo.Title := '';
  end;
end;

function LensShows(Subject: TLensSubject): Boolean;
begin
  LensShows := LensFor(Subject) <> lkNone;
end;

function LensWithValue(Subject: TLensSubject;
  const Value: TLensValue): TLensInfo;
begin
  LensWithValue := LensInfo(Subject);
  LensWithValue.Value := Value;
end;

end.
