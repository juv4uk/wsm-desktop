{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Модель «чарівних лінз» — прозорих шарів, які наводять на об'єкт і
  показують його суть без меню й без терміналу.

  Це ЛИШЕ модель: яка лінза до якого об'єкта й що вона показує. Ні
  малювання, ні вводу тут немає — щоб контракт можна було перевірити
  селфтестом, не піднімаючи інтерфейс.

  Головне правило: лінза НЕ ЗМІНЮЄ об'єкт. Вона лише показує. Лінза,
  яка може змінити, — це небезпечна кнопка під виглядом скла.
}
unit vy_lens;

{$mode objfpc}{$H-}

interface

const
  { Кількість байтів, не символів UTF-8. Довше значення відхиляємо,
    щоб shortstring не обрізав його посеред символу. }
  LensValueMax = 63;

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

  { Стан значення, переданого джерелом даних. }
  TLensValueState = (
    lvsAbsent,     { джерело не передало значення }
    lvsPresent,    { повне значення прийнято }
    lvsTooLong     { значення відхилено, обрізання не виконувалось }
  );

  TLensInfo = record
    Kind: TLensKind;
    Title: ShortString;
    { Що лінза показує. Заповнює ТОЙ, ХТО ЗНАЄ ДАНІ: інтерфейс не
      тягне юніт інструментів і не знає, звідки взято рядок. }
    Value: ShortString;
    ValueState: TLensValueState;
    { Чи лінза лише читає. Завжди True — поле є, щоб це було видно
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
  Порожній рядок має стан lvsAbsent. Значення понад LensValueMax
  байтів має стан lvsTooLong і не копіюється до shortstring. }
function LensWithValue(Subject: TLensSubject;
  const Value: ShortString): TLensInfo;

implementation

function LensFor(Subject: TLensSubject): TLensKind;
begin
  case Subject of
    lsPackage:  Result := lkTrust;
    lsDevice:   Result := lkHardware;
    lsProgram:  Result := lkProgram;
    { Документ показує себе сам: вміст і є його суть. }
    lsDocument: Result := lkNone;
    lsNothing:  Result := lkNone;
  else
    { Невідомий об'єкт — не вгадуємо. }
    Result := lkNone;
  end;
end;

function LensInfo(Subject: TLensSubject): TLensInfo;
begin
  Result.Kind := LensFor(Subject);
  Result.Title := '';
  Result.Value := '';
  Result.ValueState := lvsAbsent;
  Result.ReadOnly := True;
  case Result.Kind of
    lkTrust:    Result.Title := 'довіра';
    lkHardware: Result.Title := 'залізо';
    lkProgram:  Result.Title := 'програма';
  else
    Result.Title := '';
  end;
end;

function LensShows(Subject: TLensSubject): Boolean;
begin
  Result := LensFor(Subject) <> lkNone;
end;

function LensWithValue(Subject: TLensSubject;
  const Value: ShortString): TLensInfo;
begin
  Result := LensInfo(Subject);
  if Value = '' then
    Exit;
  if Length(Value) > LensValueMax then
  begin
    Result.ValueState := lvsTooLong;
    Exit;
  end;
  Result.Value := Value;
  Result.ValueState := lvsPresent;
end;

end.
