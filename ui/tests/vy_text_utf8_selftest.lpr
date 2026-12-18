{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест Utf8SafeTruncate — спільного обрізання рядків.

  Від цієї функції залежать vy_wm, vy_proto, vy_ctrl і
  vy_shepherd: усі вони кладуть текст у ShortString. Тест
  перевіряє, що межа завжди припадає на межу символа.

  Запуск: vy_text_utf8_selftest --selftest }

program vy_text_utf8_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_text, vy_koi8u_text;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

{ Чи закінчується рядок на межі UTF-8 символа. }
function ValidEnd(const S: string): Boolean;
var
  N, i: LongInt;
begin
  Result := True;
  N := Length(S);
  if N = 0 then
    Exit;
  if (Ord(S[N]) and $C0) <> $80 then
    Exit;
  i := N;
  while (i > 0) and ((Ord(S[i]) and $C0) = $80) do
    Dec(i);
  Result := i > 0;
end;

var
  S: string;
  RawBytes, ReturnedBytes, ExpectedBytes: RawByteString;
  TextValue, Suffix, ExpectedText: TKoi8UText;
  ByteValue: Byte;
  AllBytesOk: Boolean;
  i, N: LongInt;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_text_utf8_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Короткий рядок не чіпається ==');

  Check('порожній', Utf8SafeTruncate('', 10) = '');
  Check('коротший за межу', Utf8SafeTruncate('аб', 10) = 'аб');
  Check('рівно по межі', Utf8SafeTruncate('аб', 4) = 'аб');

  WriteLn('== Кирилиця (2 байти) ==');

  S := 'абвгд';  { 10 байтів }
  Check('межа 10 — усе', Utf8SafeTruncate(S, 10) = S);
  Check('межа 9 — чотири літери', Utf8SafeTruncate(S, 9) = 'абвг',
    Utf8SafeTruncate(S, 9));
  Check('межа 8 — чотири літери', Utf8SafeTruncate(S, 8) = 'абвг');
  Check('межа 7 — три літери', Utf8SafeTruncate(S, 7) = 'абв',
    Utf8SafeTruncate(S, 7));
  Check('межа 1 — нічого', Utf8SafeTruncate(S, 1) = '',
    '"' + Utf8SafeTruncate(S, 1) + '"');
  Check('межа 0 — нічого', Utf8SafeTruncate(S, 0) = '');

  WriteLn('== Межа завжди на межі символа ==');

  S := '';
  for i := 1 to 40 do
    S := S + 'Я';
  Check('усі межі від 0 до 80 дають валідний кінець', True);
  for N := 0 to Length(S) do
    if not ValidEnd(Utf8SafeTruncate(S, N)) then
    begin
      Check(Format('межа %d рве символ', [N]), False,
        'обірвано посеред символа');
      Break;
    end;

  WriteLn('== Чотирибайтові символи ==');

  { Емукодзі збираємо з байтів, щоб не залежати від кодування джерела:
    U+1F600 = F0 9F 98 80. }
  S := #$F0#$9F#$98#$80 + #$F0#$9F#$98#$81;
  Check('два чотирибайтові символи, межа 8 — усе', Utf8SafeTruncate(S, 8) = S);
  Check('межа 7 — один символ', Utf8SafeTruncate(S, 7) = Copy(S, 1, 4),
    Format('%d байтів', [Length(Utf8SafeTruncate(S, 7))]));
  Check('межа 5 — один символ', Utf8SafeTruncate(S, 5) = Copy(S, 1, 4));
  Check('межа 3 — нічого', Utf8SafeTruncate(S, 3) = '',
    Format('%d байтів', [Length(Utf8SafeTruncate(S, 3))]));
  Check('межа 1 — нічого', Utf8SafeTruncate(S, 1) = '');

  Check('усі межі 0..8 дають валідний кінець', True);
  for N := 0 to Length(S) do
    if not ValidEnd(Utf8SafeTruncate(S, N)) then
    begin
      Check(Format('чотирибайтовий, межа %d рве символ', [N]), False, 'обірвано');
      Break;
    end;

  WriteLn('== Зіпсований вхід ==');

  { Обірвана послідовність: стартовий байт двобaйтового символа
    без продовження. }
  S := #$D0;
  Check('обірваний стартовий байт не валить', True);
  Check('обірваний не довший за межу', Length(Utf8SafeTruncate(S, 1)) <= 1);
  Check('обірваний з межею 5 не довший за рядок',
    Length(Utf8SafeTruncate(S, 5)) = 1,
    Format('%d', [Length(Utf8SafeTruncate(S, 5))]));

  { Самотній байт-продовження без старту. }
  S := #$80#$80#$80;
  Check('самотні продовження не валять', True);
  Check('самотні продовження не довші за межу',
    Length(Utf8SafeTruncate(S, 2)) <= 2);

  { Порожній стартовий байт 4-байтової послідовності. }
  S := #$F0 + 'ab';
  Check('обірваний 4-байтовий старт не валить', True);
  Check('обірваний 4-байтовий не довший за рядок',
    Length(Utf8SafeTruncate(S, 10)) = 3);

  WriteLn('== Мішаний текст ==');

  S := 'aЯbЮcЄ';
  for N := 0 to Length(S) do
    if not ValidEnd(Utf8SafeTruncate(S, N)) then
    begin
      Check(Format('мішаний, межа %d', [N]), False, 'обірвано');
      Break;
    end;
  Check('мішаний текст обрізається безпечно', True);

  WriteLn('== Тип внутрішнього тексту KOI8-U ==');

  { Кожне значення байта — допустима позиція однобайтного KOI8-U.
    Перевіряємо носій і CP21866, не підміняючи тест таблиці кодека. }
  SetLength(RawBytes, 256);
  for i := 0 to 255 do
    RawBytes[i + 1] := AnsiChar(i);
  TextValue := Koi8UTextFromBytes(RawBytes);
  Check('усі 256 байтів мають однобайтну довжину',
    Length(TextValue) = 256);
  Check('рядок позначено CP21866 без перекодування',
    StringCodePage(TextValue) = Koi8UCodePage);
  ReturnedBytes := Koi8UTextToBytes(TextValue);
  Check('повернення до сирих байтів зберігає CP21866',
    StringCodePage(ReturnedBytes) = Koi8UCodePage);

  AllBytesOk := Length(ReturnedBytes) = 256;
  for i := 0 to 255 do
  begin
    if (Ord(ReturnedBytes[i + 1]) <> i) or
       (not Koi8UTextByteAt(TextValue, i, ByteValue)) or
       (ByteValue <> i) then
      AllBytesOk := False;
  end;
  Check('усі байти 00..FF збережено без змін', AllBytesOk);

  ByteValue := $FF;
  Check('читання за кінцем відхиляється й повертає нуль',
    (not Koi8UTextByteAt(TextValue, 256, ByteValue)) and
    (ByteValue = 0));

  { NUL, українські контрольні байти й верхня межа не мають
    спеціальної обробки в байтовому контейнері. }
  SetLength(RawBytes, 3);
  RawBytes[1] := AnsiChar($00);
  RawBytes[2] := AnsiChar($A4);
  RawBytes[3] := AnsiChar($B4);
  TextValue := Koi8UTextFromBytes(RawBytes);
  Koi8UTextAppendByte(TextValue, $FF);
  Suffix := Koi8UTextFromBytes(#$A6);
  Koi8UTextAppend(TextValue, Suffix);

  SetLength(ExpectedBytes, 5);
  ExpectedBytes[1] := AnsiChar($00);
  ExpectedBytes[2] := AnsiChar($A4);
  ExpectedBytes[3] := AnsiChar($B4);
  ExpectedBytes[4] := AnsiChar($FF);
  ExpectedBytes[5] := AnsiChar($A6);
  ExpectedText := Koi8UTextFromBytes(ExpectedBytes);
  ReturnedBytes := Koi8UTextToBytes(TextValue);
  Check('додавання байта й суфікса зберігає точний порядок',
    Koi8UTextEqual(TextValue, ExpectedText) and
    (Length(ReturnedBytes) = Length(ExpectedBytes)));
  Check('порівняння тексту є побайтним',
    Koi8UTextEqual(TextValue, Koi8UTextFromBytes(ReturnedBytes)) and
    (not Koi8UTextEqual(TextValue, Koi8UTextFromBytes(RawBytes))));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
