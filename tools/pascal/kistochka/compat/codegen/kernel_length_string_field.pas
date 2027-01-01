{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `Length` поля запису-рядка: `Length(R.Name)` для `ShortString`, `Length(R.Tag)`
  для AnsiString і `Length(P^.Name)` через розіменований вказівник.

  Стіна була в kernel/wsm_ahci.pas:679: `Length(D.Model)`, де `D.Model:
  string[40]`. Доти `Length` знав лише ім'я змінної (`akIdentifier`) і
  елемент масиву (`akIndexExpression`), а поле запису йшло в загальну гілку
  `Expression`, яка на полі-рядку відмовляла `ceTypeMismatch`. Динамічний
  масив у записі закритий окремо (фікстура `kernel_dynarray_field_bounds`),
  а рядкові поля лишалися стіною.

  Що перевіряється:

  - `Length` поля `ShortString` (`string[40]`): непорожнє й порожнє;
  - `Length` поля AnsiString: порожній (nil) і записаний рядок;
  - `Length` поля в `const`-параметрі;
  - `Length` через `P^.Name` і `P^.Tag`.

  Порівнюється весь stdout побайтово й код виходу: FPC і Кісточка мусять дати
  те саме. }
program kernel_length_string_field;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

type
  TCard = record
    Name: string[40];
    Tag: string;
  end;
  PCard = ^TCard;

function NameLen(const R: TCard): LongInt;
begin
  Result := Length(R.Name);
end;

function TagLen(const R: TCard): LongInt;
begin
  Result := Length(R.Tag);
end;

var
  C: TCard;
  P: PCard;

begin
  C.Name := 'kistochka';
  C.Tag := '';
  P := @C;

  if Length(C.Name) <> 9 then Halt(1);
  if NameLen(C) <> 9 then Halt(2);
  if Length(P^.Name) <> 9 then Halt(3);
  if Length(C.Tag) <> 0 then Halt(4);
  if TagLen(C) <> 0 then Halt(5);
  if Length(P^.Tag) <> 0 then Halt(6);

  C.Name := '';
  C.Tag := 'vyshnia';
  if Length(C.Name) <> 0 then Halt(7);
  if Length(C.Tag) <> 7 then Halt(8);
  if TagLen(C) <> 7 then Halt(9);
  if Length(P^.Tag) <> 7 then Halt(10);

  WriteLn(Length(C.Name), ' ', Length(C.Tag), ' ', NameLen(C), ' ', TagLen(C));
  Halt(11);
end.
