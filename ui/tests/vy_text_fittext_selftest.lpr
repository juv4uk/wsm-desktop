{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест FitText - обрізання рядка під ширину в пікселях.

  FitText ріже рядок, коли він не вміщається, і дописує "...". Питання, на яке
  відповідає цей тест: чи межа завжди припадає на межу UTF-8 символа.

  Двох слабких перевірок тут навмисно немає:

  * "останній байт не є продовженням" нічого не варта, бо FitText дописує
    "...", тож останній байт результату - крапка. Тіло (результат без "...")
    перевіряється окремо.
  * "розбір NextCodePoint доходить до кінця" теж не ловить обриву: обірвана
    послідовність дає U+FFFD і зсуває позицію за кінець рядка. Тому тіло
    перевіряється строгим розбором UTF-8 за стартовим байтом.

  Обидві слабкі перевірки пропускали байтову реалізацію FitText, що ріже
  кирилицю навпіл. Строгий розбір її ловить.

  Запуск: vy_text_fittext_selftest --selftest }

program vy_text_fittext_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_text;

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

{ Тіло результату: FitText без кінцевої трикрапки. }
function CutBody(const Fitted: string): string;
begin
  Result := Fitted;
  if (Length(Result) >= 3) and (Copy(Result, Length(Result) - 2, 3) = '...') then
    Result := Copy(Result, 1, Length(Result) - 3);
end;

function EndsWithDots(const S: string): Boolean;
begin
  Result := (Length(S) >= 3) and (Copy(S, Length(S) - 2, 3) = '...');
end;

{ Строга перевірка: рядок є цілою послідовністю UTF-8 символів.

  Стартовий байт задає довжину, і рівно стільки байтів-продовжень мусить за
  ним іти. Обірваний хвіст - чи то зайве продовження, чи то стартовий байт
  без своїх продовжень - дає False. Саме цього не ловить ані ValidEnd, ані
  NextCodePoint. }
function StrictUtf8(const S: string): Boolean;
var
  i, k, Need, B, Cp, Minimum: LongInt;
begin
  Result := False;
  i := 1;
  while i <= Length(S) do
  begin
    B := Ord(S[i]);
    if B < $80 then
    begin
      Need := 0; Cp := B; Minimum := 0;
    end
    else if (B >= $C2) and (B <= $DF) then
    begin
      Need := 1; Cp := B and $1F; Minimum := $80;
    end
    else if (B >= $E0) and (B <= $EF) then
    begin
      Need := 2; Cp := B and $0F; Minimum := $800;
    end
    else if (B >= $F0) and (B <= $F4) then
    begin
      Need := 3; Cp := B and $07; Minimum := $10000;
    end
    else
      Exit;   { продовження без старту або недозволений стартовий байт }
    if i + Need > Length(S) then
      Exit;   { обірваний хвіст: стартовий байт без продовжень }
    for k := 1 to Need do
    begin
      B := Ord(S[i + k]);
      if (B and $C0) <> $80 then
        Exit;
      Cp := (Cp shl 6) or (B and $3F);
    end;
    if (Cp < Minimum) or (Cp > $10FFFF) or
       ((Cp >= $D800) and (Cp <= $DFFF)) then
      Exit;
    Inc(i, Need + 1);
  end;
  Result := True;
end;

{ Кількість символів у рядку (для перевірки, що тіло не втрачає й не додає). }
function CodePointCount(const S: string): LongInt;
var
  Pos: LongInt;
begin
  Result := 0;
  Pos := 1;
  while Pos <= Length(S) do
  begin
    NextCodePoint(S, Pos);
    Inc(Result);
  end;
end;

{ Повний прогін одного рядка по всіх ширинах від 0 до TextWidth(S) + 4.

  Для кожної ширини перевіряємо:
    * тіло - байтовий префікс оригіналу (FitText не вигадує символів);
    * тіло - ціла послідовність UTF-8 (жодного обірваного символа);
    * тіло кінчається не посеред символа;
    * результат не ширший за межу;
    * результат - оригінал, порожній рядок або кінчається "...". }
procedure SweepWidths(const What, S: string);
var
  W, Limit, BadStrict, BadPrefix, BadWidth, BadMark: LongInt;
  Fitted, Body: string;
begin
  Limit := TextWidth(S) + 4;
  BadStrict := 0; BadPrefix := 0; BadWidth := 0; BadMark := 0;
  for W := 0 to Limit do
  begin
    Fitted := FitText(S, W);
    Body := CutBody(Fitted);
    if not StrictUtf8(Body) then
      Inc(BadStrict);
    if Copy(S, 1, Length(Body)) <> Body then
    begin
      if BadPrefix = 0 then
        WriteLn('    перший не-префікс: ширина ', W);
      Inc(BadPrefix);
    end;
    if TextWidth(Fitted) > W then
    begin
      if BadWidth = 0 then
        WriteLn('    перше переповнення: ширина ', W, ', текст ',
          TextWidth(Fitted));
      Inc(BadWidth);
    end;
    { Порожній результат - законний: коли місця немає навіть на "...",
      FitText повертає '' (гілка "if (Cut = '') and (DotsW > MaxW)"). }
    if (Fitted <> S) and (Fitted <> '') and (not EndsWithDots(Fitted)) then
    begin
      if BadMark = 0 then
        WriteLn('    перше обрізання без трикрапки: ширина ', W);
      Inc(BadMark);
    end;
  end;
  Check(What + ': тіло завжди коректний UTF-8 префікс', BadStrict = 0,
    Format('%d ширин', [BadStrict]));
  Check(What + ': тіло завжди байтовий префікс оригіналу', BadPrefix = 0,
    Format('%d ширин', [BadPrefix]));
  Check(What + ': результат ніколи не ширший за межу', BadWidth = 0,
    Format('%d ширин', [BadWidth]));
  Check(What + ': обрізання завжди позначене трикрапкою або порожнє',
    BadMark = 0, Format('%d ширин', [BadMark]));
end;

var
  Cyr, Four, Mixed, S, Fitted, Body: string;

begin
  DefaultSystemCodePage := 65001;
  SetMultiByteConversionCodePage(65001);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_text_fittext_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Порожній рядок ==');

  Check('порожній рядок не ріжеться', FitText('', 10) = '');
  Check('порожній рядок при нульовій ширині', FitText('', 0) = '');
  Check('ширина порожнього рядка - 0', TextWidth('') = 0);
  Check('порожній рядок не отримує трикрапки',
    not EndsWithDots(FitText('', 1)));

  WriteLn('== Текст, коротший за ширину ==');

  Cyr := 'Вишня';
  Check('короткий рядок повертається без змін', FitText(Cyr, 10000) = Cyr);
  Check('рядок рівно по межі не ріжеться',
    FitText(Cyr, TextWidth(Cyr)) = Cyr);
  Check('рядок на піксель вужчий за межу не ріжеться',
    FitText(Cyr, TextWidth(Cyr) + 1) = Cyr);
  Check('короткий рядок не отримує трикрапки',
    not EndsWithDots(FitText(Cyr, TextWidth(Cyr))));

  WriteLn('== Кирилиця (2 байти) ==');

  Cyr := 'Їжак у тумані Щиток';
  Check('кирилиця ширша за межу ріжеться',
    Length(FitText(Cyr, 40)) < Length(Cyr), FitText(Cyr, 40));
  Check('обрізана кирилиця кінчається трикрапкою',
    EndsWithDots(FitText(Cyr, 40)));
  Check('обрізана кирилиця вміщається в межу',
    TextWidth(FitText(Cyr, 40)) <= 40);

  SweepWidths('кирилиця', Cyr);

  { Окремо - кирилиця без пробілів: кожна літера займає два UTF-8 байти. }
  S := 'ЇжакУТуманіЩиток';
  Body := CutBody(FitText(S, 40));
  Check('кирилиця без пробілів: два байти на кодову точку',
    CodePointCount(Body) * 2 = Length(Body),
    Format('%d символів на %d байтів', [CodePointCount(Body), Length(Body)]));
  Check('кирилиця без пробілів: тіло - префікс оригіналу',
    Copy(S, 1, Length(Body)) = Body, Body);
  SweepWidths('кирилиця без пробілів', S);

  WriteLn('== Чотирибайтові символи ==');

  { Емукодзі збираємо з байтів, щоб не залежати від кодування джерела:
    U+1F600 = F0 9F 98 80. }
  Four := #$F0#$9F#$98#$80 + #$F0#$9F#$98#$81 + #$F0#$9F#$98#$82;
  Check('чотирибайтові: рядок цілий, якщо вміщається',
    FitText(Four, TextWidth(Four)) = Four);
  Check('чотирибайтові: ріжеться, коли не вміщається',
    FitText(Four, TextWidth(Four) - 1) <> Four);
  Body := CutBody(FitText(Four, TextWidth(Four) - 1));
  Check('чотирибайтові символи: тіло - цілий UTF-8 префікс',
    StrictUtf8(Body) and (Copy(Four, 1, Length(Body)) = Body), Body);
  SweepWidths('багатобайтові байти', Four);

  WriteLn('== Мішаний текст ==');

  Mixed := 'aЯ' + #$F0#$9F#$98#$80 + 'їbЮ' + #$D0#$84;
  Check('мішаний: рядок не порожній', Length(Mixed) > 0);
  SweepWidths('мішаний', Mixed);

  WriteLn('== Дуже вузькі межі ==');

  Check('ширина 0 на кирилиці дає порожній рядок', FitText('Вишня', 0) = '');
  Check('ширина 1 на кирилиці дає порожній рядок', FitText('Вишня', 1) = '');
  Check('ширина 3 на кирилиці дає порожній рядок', FitText('Вишня', 3) = '');
  S := 'Вишня';
  Fitted := FitText(S, 20);
  Check('вузька межа дає або порожній рядок, або трикрапку',
    (Fitted = '') or EndsWithDots(Fitted), Fitted);
  Check('вузька межа дає префікс оригіналу',
    Copy(S, 1, Length(CutBody(Fitted))) = CutBody(Fitted),
    'prefix="' + Copy(S, 1, Length(CutBody(Fitted))) +
    '", body="' + CutBody(Fitted) + '", bytes=' +
    IntToStr(Length(CutBody(Fitted))));

  WriteLn('== Інваріант: жодна ширина не рве символ ==');

  { Наскрізний прогін по всіх трьох родинах разом. }
  S := Cyr + Four + Mixed;
  Check('зведений рядок не порожній', Length(S) > 0);
  SweepWidths('зведений', S);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
