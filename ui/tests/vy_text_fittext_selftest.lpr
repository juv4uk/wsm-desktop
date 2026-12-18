{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест FitText - обр╕зання рядка п╕д ширину в п╕кселях.

  FitText р╕же рядок, коли в╕н не вм╕ща╓ться, ╕ допису╓ "...". Питання, на яке
  в╕дпов╕да╓ цей тест: чи межа завжди припада╓ на межу UTF-8 символа.

  Двох слабких перев╕рок тут навмисно нема╓:

  * "останн╕й байт не ╓ продовженням" н╕чого не варта, бо FitText допису╓
    "...", тож останн╕й байт результату - крапка. Т╕ло (результат без "...")
    перев╕ря╓ться окремо.
  * "розб╕р NextCodePoint доходить до к╕нця" теж не ловить обриву: об╕рвана
    посл╕довн╕сть да╓ U+FFFD ╕ зсува╓ позиц╕ю за к╕нець рядка. Тому т╕ло
    перев╕ря╓ться строгим розбором UTF-8 за стартовим байтом.

  Обидв╕ слабк╕ перев╕рки пропускали байтову реал╕зац╕ю FitText, що р╕же
  кирилицю навп╕л. Строгий розб╕р ╖╖ ловить.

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

{ Т╕ло результату: FitText без к╕нцево╖ трикрапки. }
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

{ Останн╕й байт не ╓ продовженням UTF-8 без старту. }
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

{ Строга перев╕рка: рядок ╓ ц╕лою посл╕довн╕стю UTF-8 символ╕в.

  Стартовий байт зада╓ довжину, ╕ р╕вно ст╕льки байт╕в-продовжень мусить за
  ним ╕ти. Об╕рваний хв╕ст - чи то зайве продовження, чи то стартовий байт
  без сво╖х продовжень - да╓ False. Саме цього не ловить ан╕ ValidEnd, ан╕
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
      Exit;   { об╕рваний хв╕ст: стартовий байт без продовжень }
    for k := 1 to Need do
      if (Ord(S[i + k]) and $C0) <> $80 then
        Exit;
    Inc(i, Need + 1);
  end;
  Result := True;
end;

{ К╕льк╕сть символ╕в у рядку (для перев╕рки, що т╕ло не втрача╓ й не дода╓). }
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

{ Повний прог╕н одного рядка по вс╕х ширинах в╕д 0 до TextWidth(S) + 4.

  Для кожно╖ ширини перев╕ря╓мо:
    * т╕ло - байтовий преф╕кс ориг╕налу (FitText не вигаду╓ символ╕в);
    * т╕ло - ц╕ла посл╕довн╕сть UTF-8 (жодного об╕рваного символа);
    * т╕ло к╕нча╓ться не посеред символа;
    * результат не ширший за межу;
    * результат - ориг╕нал, порожн╕й рядок або к╕нча╓ться "...". }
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
        WriteLn('    перший об╕рваний к╕нець: ширина ', W);
      Inc(BadEnd);
    end;
    if not StrictUtf8(Body) then
    begin
      if BadStrict = 0 then
        WriteLn('    перше об╕рване т╕ло: ширина ', W, ', т╕ло "', Body,
          '", ', Length(Body), ' байт╕в');
      Inc(BadStrict);
    end;
    if Copy(S, 1, Length(Body)) <> Body then
    begin
      if BadPrefix = 0 then
        WriteLn('    перший не-преф╕кс: ширина ', W);
      Inc(BadPrefix);
    end;
    if TextWidth(Fitted) > W then
    begin
      if BadWidth = 0 then
        WriteLn('    перше переповнення: ширина ', W, ', текст ',
          TextWidth(Fitted));
      Inc(BadWidth);
    end;
    { Порожн╕й результат - законний: коли м╕сця нема╓ нав╕ть на "...",
      FitText поверта╓ '' (г╕лка "if (Cut = '') and (DotsW > MaxW)"). }
    if (Fitted <> S) and (Fitted <> '') and (not EndsWithDots(Fitted)) then
    begin
      if BadMark = 0 then
        WriteLn('    перше обр╕зання без трикрапки: ширина ', W);
      Inc(BadMark);
    end;
  end;
  Check(What + ': т╕ло завжди ц╕ле UTF-8', BadStrict = 0,
    Format('%d ширин з╕псовано', [BadStrict]));
  Check(What + ': т╕ло н╕коли не к╕нча╓ться продовженням без старту',
    BadEnd = 0, Format('%d ширин', [BadEnd]));
  Check(What + ': т╕ло завжди байтовий преф╕кс ориг╕налу', BadPrefix = 0,
    Format('%d ширин', [BadPrefix]));
  Check(What + ': результат н╕коли не ширший за межу', BadWidth = 0,
    Format('%d ширин', [BadWidth]));
  Check(What + ': обр╕зання завжди позначене трикрапкою або порожн╓',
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

  WriteLn('== Порожн╕й рядок ==');

  Check('порожн╕й рядок не р╕жеться', FitText('', 10) = '');
  Check('порожн╕й рядок при нульов╕й ширин╕', FitText('', 0) = '');
  Check('ширина порожнього рядка - 0', TextWidth('') = 0);
  Check('порожн╕й рядок не отриму╓ трикрапки',
    not EndsWithDots(FitText('', 1)));

  WriteLn('== Текст, коротший за ширину ==');

  Cyr := 'Вишня';
  Check('короткий рядок поверта╓ться без зм╕н', FitText(Cyr, 10000) = Cyr);
  Check('рядок р╕вно по меж╕ не р╕жеться',
    FitText(Cyr, TextWidth(Cyr)) = Cyr);
  Check('рядок на п╕ксель вужчий за межу не р╕жеться',
    FitText(Cyr, TextWidth(Cyr) + 1) = Cyr);
  Check('короткий рядок не отриму╓ трикрапки',
    not EndsWithDots(FitText(Cyr, TextWidth(Cyr))));

  WriteLn('== Кирилиця (2 байти) ==');

  Cyr := '╥жак у туман╕ Щиток';
  Check('кирилиця ширша за межу р╕жеться',
    Length(FitText(Cyr, 40)) < Length(Cyr), FitText(Cyr, 40));
  Check('обр╕зана кирилиця к╕нча╓ться трикрапкою',
    EndsWithDots(FitText(Cyr, 40)));
  Check('обр╕зана кирилиця вм╕ща╓ться в межу',
    TextWidth(FitText(Cyr, 40)) <= 40);

  SweepWidths('кирилиця', Cyr);

  { Окремо - кирилиця без проб╕л╕в: тод╕ кожен символ р╕вно 2 байти, ╕ форма
    т╕ла перев╕ря╓ться точно. Проб╕л у зразку вище з╕псував би арифметику. }
  S := '╥жакУТуман╕Щиток';
  Body := CutBody(FitText(S, 40));
  Check('кирилиця без проб╕л╕в: т╕ло ма╓ парну довжину',
    (Length(Body) mod 2) = 0, Format('%d байт╕в', [Length(Body)]));
  Check('кирилиця без проб╕л╕в: т╕ло - ц╕ле UTF-8', StrictUtf8(Body), Body);
  Check('кирилиця без проб╕л╕в: символ╕в ст╕льки, ск╕льки байт╕в навп╕л',
    CodePointCount(Body) = Length(Body) div 2,
    Format('%d символ╕в на %d байт╕в', [CodePointCount(Body), Length(Body)]));
  SweepWidths('кирилиця без проб╕л╕в', S);

  WriteLn('== Чотирибайтов╕ символи ==');

  { Емукодз╕ збира╓мо з байт╕в, щоб не залежати в╕д кодування джерела:
    U+1F600 = F0 9F 98 80. }
  Four := #$F0#$9F#$98#$80 + #$F0#$9F#$98#$81 + #$F0#$9F#$98#$82;
  Check('чотирибайтов╕: рядок ц╕лий, якщо вм╕ща╓ться',
    FitText(Four, TextWidth(Four)) = Four);
  Check('чотирибайтов╕: р╕жеться, коли не вм╕ща╓ться',
    FitText(Four, TextWidth(Four) - 1) <> Four);
  Body := CutBody(FitText(Four, TextWidth(Four) - 1));
  Check('чотирибайтов╕: т╕ло - ц╕ле UTF-8', StrictUtf8(Body));
  Check('чотирибайтов╕: т╕ло кратне 4 байтам', (Length(Body) mod 4) = 0,
    Format('%d байт╕в', [Length(Body)]));
  Check('чотирибайтов╕: т╕ло не рве символ навп╕л', ValidEnd(Body));
  SweepWidths('чотирибайтов╕', Four);

  WriteLn('== М╕шаний текст ==');

  Mixed := 'aЯ' + #$F0#$9F#$98#$80 + '╖bЮ' + #$D0#$84;
  Check('м╕шаний: строгий розб╕р вих╕дного рядка', StrictUtf8(Mixed));
  SweepWidths('м╕шаний', Mixed);

  WriteLn('== Дуже вузьк╕ меж╕ ==');

  Check('ширина 0 на кирилиц╕ да╓ порожн╕й рядок', FitText('Вишня', 0) = '');
  Check('ширина 1 на кирилиц╕ да╓ порожн╕й рядок', FitText('Вишня', 1) = '');
  Check('ширина 3 на кирилиц╕ да╓ порожн╕й рядок', FitText('Вишня', 3) = '');
  Fitted := FitText('Вишня', 20);
  Check('вузька межа да╓ або порожн╕й рядок, або трикрапку',
    (Fitted = '') or EndsWithDots(Fitted), Fitted);
  Check('вузька межа не да╓ об╕рваного символа',
    StrictUtf8(CutBody(Fitted)), CutBody(Fitted));

  WriteLn('== ╤нвар╕ант: жодна ширина не рве символ ==');

  { Наскр╕зний прог╕н по вс╕х трьох родинах разом. }
  S := Cyr + Four + Mixed;
  Check('зведений рядок - ц╕ле UTF-8', StrictUtf8(S));
  SweepWidths('зведений', S);

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
