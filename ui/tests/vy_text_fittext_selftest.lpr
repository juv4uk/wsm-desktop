{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест FitText — обрізання рядка під ширину в пікселях.

  FitText ріже рядок, коли він не вміщається, і дописує «...». Питання, на яке
  відповідає цей тест: чи межа завжди припадає на межу UTF-8 символа.

  Двох слабких перевірок тут навмисно немає:

  * «останній байт не є продовженням» нічого не варта, бо FitText дописує
    «...», тож останній байт результату — крапка. Тіло (результат без «...»)
    перевіряється окремо.
  * «розбір NextCodePoint доходить до кінця» теж не ловить обриву: обірвана
    послідовність дає U+FFFD і зсуває позицію за кінець рядка. Тому тіло
    перевіряється строгим розбором UTF-8 за стартовим байтом.

  Обидві слабкі перевірки пропускали байтову реалізацію FitText, що ріже
  кирилицю навпіл. Строгий розбір її ловить.

  Запуск: vy_text_fittext_selftest --selftest }

program vy_text_fittext_selftest;

{$mode objfpc}{$H+}

uses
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

{ Останній байт не є продовженням UTF-8 без старту. }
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

{ Строга перевірка: рядок є цілою послідовністю UTF-8 символів.

  Стартовий байт задає довжину, і рівно стільки байтів-продовжень мусить за
  ним іти. Обірваний хвіст — чи то зайве продовження, чи то стартовий байт
  без своїх продовжень — дає False. Саме цього не ловить ані ValidEnd, ані
  NextCodePoint. }
function StrictUtf8(const S: string): Boolean;
var
  i, k, Need: LongInt;
  B: Byte;
begin
  Result := False;
  i := 1;
  while i <= Length(S) do
  begin
    B := Ord(S[i]);
    if B < $80 then
      Need := 0
    else if (B >= $C2) and (B <= $DF) then
      Need := 1
    else if (B >= $E0) and (B <= $EF) then
      Need := 2
    else if (B >= $F0) and (B <= $F4) then
      Need := 3
    else
      Exit;   { продовження без старту або недозволений стартовий байт }
    if i + Need > Length(S) then
      Exit;   { обірваний хвіст: стартовий байт без продовжень }
    for k := 1 to Need do
      if (Ord(S[i + k]) and $C0) <> $80 then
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
    * тіло — байтовий префікс оригіналу (FitText не вигадує символів);
    * тіло — ціла послідовність UTF-8 (жодного обірваного символа);
    * тіло кінчається не посеред символа;
    * результат не ширший за межу;
    * результат — оригінал, порожній рядок або кінчається «...». }
procedure SweepWidths(const What, S: string);
var
  W, Limit, BadEnd, BadStrict, BadPrefix, BadWidth, BadMark: LongInt;
  Fitted, Body: string;
begin
  Limit := TextWidth(S) + 4;
  BadEnd := 0; BadStrict := 0; BadPrefix := 0; BadWidth := 0; BadMark := 0;
  for W := 0 to Limit do
  begin
    Fitted := FitText(S, W);
    Body := CutBody(Fitted);
    if not ValidEnd(Body) then
    begin
      if BadEnd = 0 then
        WriteLn('    перший обірваний кінець: ширина ', W);
      Inc(BadEnd);
    end;
    if not StrictUtf8(Body) then
    begin
      if BadStrict = 0 then
        WriteLn('    перше обірване тіло: ширина ', W, ', тіло «', Body,
          '», ', Length(Body), ' байтів');
      Inc(BadStrict);
    end;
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
    { Порожній результат — законний: коли місця немає навіть на «...»,
      FitText повертає '' (гілка «if (Cut = '') and (DotsW > MaxW)»). }
    if (Fitted <> S) and (Fitted <> '') and (not EndsWithDots(Fitted)) then
    begin
      if BadMark = 0 then
        WriteLn('    перше обрізання без трикрапки: ширина ', W);
      Inc(BadMark);
    end;
  end;
  Check(What + ': тіло завжди ціле UTF-8', BadStrict = 0,
    Format('%d ширин зіпсовано', [BadStrict]));
  Check(What + ': тіло ніколи не кінчається продовженням без старту',
    BadEnd = 0, Format('%d ширин', [BadEnd]));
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
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_text_fittext_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Порожній рядок ==');

  Check('порожній рядок не ріжеться', FitText('', 10) = '');
  Check('порожній рядок при нульовій ширині', FitText('', 0) = '');
  Check('ширина порожнього рядка — 0', TextWidth('') = 0);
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

  { Окремо — кирилиця без пробілів: тоді кожен символ рівно 2 байти, і форма
    тіла перевіряється точно. Пробіл у зразку вище зіпсував би арифметику. }
  S := 'ЇжакУТуманіЩиток';
  Body := CutBody(FitText(S, 40));
  Check('кирилиця без пробілів: тіло має парну довжину',
    (Length(Body) mod 2) = 0, Format('%d байтів', [Length(Body)]));
  Check('кирилиця без пробілів: тіло — ціле UTF-8', StrictUtf8(Body), Body);
  Check('кирилиця без пробілів: символів стільки, скільки байтів навпіл',
    CodePointCount(Body) = Length(Body) div 2,
    Format('%d символів на %d байтів', [CodePointCount(Body), Length(Body)]));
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
  Check('чотирибайтові: тіло — ціле UTF-8', StrictUtf8(Body));
  Check('чотирибайтові: тіло кратне 4 байтам', (Length(Body) mod 4) = 0,
    Format('%d байтів', [Length(Body)]));
  Check('чотирибайтові: тіло не рве символ навпіл', ValidEnd(Body));
  SweepWidths('чотирибайтові', Four);

  WriteLn('== Мішаний текст ==');

  Mixed := 'aЯ' + #$F0#$9F#$98#$80 + 'їbЮ' + #$D0#$84;
  Check('мішаний: строгий розбір вихідного рядка', StrictUtf8(Mixed));
  SweepWidths('мішаний', Mixed);

  WriteLn('== Дуже вузькі межі ==');

  Check('ширина 0 на кирилиці дає порожній рядок', FitText('Вишня', 0) = '');
  Check('ширина 1 на кирилиці дає порожній рядок', FitText('Вишня', 1) = '');
  Check('ширина 3 на кирилиці дає порожній рядок', FitText('Вишня', 3) = '');
  Fitted := FitText('Вишня', 20);
  Check('вузька межа дає або порожній рядок, або трикрапку',
    (Fitted = '') or EndsWithDots(Fitted), Fitted);
  Check('вузька межа не дає обірваного символа',
    StrictUtf8(CutBody(Fitted)), CutBody(Fitted));

  WriteLn('== Інваріант: жодна ширина не рве символ ==');

  { Наскрізний прогін по всіх трьох родинах разом. }
  S := Cyr + Four + Mixed;
  Check('зведений рядок — ціле UTF-8', StrictUtf8(S));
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
