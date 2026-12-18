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
        WriteLn('    '#$D0#$C5#$D2#$DB#$C9#$CA' '#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C9#$CA' '#$CB#$A6#$CE#$C5#$C3#$D8': '#$DB#$C9#$D2#$C9#$CE#$C1' ', W);
      Inc(BadEnd);
    end;
    if not StrictUtf8(Body) then
    begin
      if BadStrict = 0 then
        WriteLn('    '#$D0#$C5#$D2#$DB#$C5' '#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C5' '#$D4#$A6#$CC#$CF': '#$DB#$C9#$D2#$C9#$CE#$C1' ', W, ', '#$D4#$A6#$CC#$CF' "', Body,
          '", ', Length(Body), ' '#$C2#$C1#$CA#$D4#$A6#$D7'');
      Inc(BadStrict);
    end;
    if Copy(S, 1, Length(Body)) <> Body then
    begin
      if BadPrefix = 0 then
        WriteLn('    '#$D0#$C5#$D2#$DB#$C9#$CA' '#$CE#$C5'-'#$D0#$D2#$C5#$C6#$A6#$CB#$D3': '#$DB#$C9#$D2#$C9#$CE#$C1' ', W);
      Inc(BadPrefix);
    end;
    if TextWidth(Fitted) > W then
    begin
      if BadWidth = 0 then
        WriteLn('    '#$D0#$C5#$D2#$DB#$C5' '#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1': '#$DB#$C9#$D2#$C9#$CE#$C1' ', W, ', '#$D4#$C5#$CB#$D3#$D4' ',
          TextWidth(Fitted));
      Inc(BadWidth);
    end;
    { Порожн╕й результат - законний: коли м╕сця нема╓ нав╕ть на "...",
      FitText поверта╓ '' (г╕лка "if (Cut = '') and (DotsW > MaxW)"). }
    if (Fitted <> S) and (Fitted <> '') and (not EndsWithDots(Fitted)) then
    begin
      if BadMark = 0 then
        WriteLn('    '#$D0#$C5#$D2#$DB#$C5' '#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CE#$D1' '#$C2#$C5#$DA' '#$D4#$D2#$C9#$CB#$D2#$C1#$D0#$CB#$C9': '#$DB#$C9#$D2#$C9#$CE#$C1' ', W);
      Inc(BadMark);
    end;
  end;
  Check(What + ': '#$D4#$A6#$CC#$CF' '#$DA#$C1#$D7#$D6#$C4#$C9' '#$C3#$A6#$CC#$C5' UTF-8', BadStrict = 0,
    Format('%d '#$DB#$C9#$D2#$C9#$CE' '#$DA#$A6#$D0#$D3#$CF#$D7#$C1#$CE#$CF'', [BadStrict]));
  Check(What + ': '#$D4#$A6#$CC#$CF' '#$CE#$A6#$CB#$CF#$CC#$C9' '#$CE#$C5' '#$CB#$A6#$CE#$DE#$C1#$A4#$D4#$D8#$D3#$D1' '#$D0#$D2#$CF#$C4#$CF#$D7#$D6#$C5#$CE#$CE#$D1#$CD' '#$C2#$C5#$DA' '#$D3#$D4#$C1#$D2#$D4#$D5'',
    BadEnd = 0, Format('%d '#$DB#$C9#$D2#$C9#$CE'', [BadEnd]));
  Check(What + ': '#$D4#$A6#$CC#$CF' '#$DA#$C1#$D7#$D6#$C4#$C9' '#$C2#$C1#$CA#$D4#$CF#$D7#$C9#$CA' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3' '#$CF#$D2#$C9#$C7#$A6#$CE#$C1#$CC#$D5'', BadPrefix = 0,
    Format('%d '#$DB#$C9#$D2#$C9#$CE'', [BadPrefix]));
  Check(What + ': '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$CE#$A6#$CB#$CF#$CC#$C9' '#$CE#$C5' '#$DB#$C9#$D2#$DB#$C9#$CA' '#$DA#$C1' '#$CD#$C5#$D6#$D5'', BadWidth = 0,
    Format('%d '#$DB#$C9#$D2#$C9#$CE'', [BadWidth]));
  Check(What + ': '#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CE#$D1' '#$DA#$C1#$D7#$D6#$C4#$C9' '#$D0#$CF#$DA#$CE#$C1#$DE#$C5#$CE#$C5' '#$D4#$D2#$C9#$CB#$D2#$C1#$D0#$CB#$CF#$C0' '#$C1#$C2#$CF' '#$D0#$CF#$D2#$CF#$D6#$CE#$A4'',
    BadMark = 0, Format('%d '#$DB#$C9#$D2#$C9#$CE'', [BadMark]));
end;

var
  Cyr, Four, Mixed, S, Fitted, Body: string;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_text_fittext_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== '#$F0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' ==');

  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$D2#$A6#$D6#$C5#$D4#$D8#$D3#$D1'', FitText('', 10) = '');
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D0#$D2#$C9' '#$CE#$D5#$CC#$D8#$CF#$D7#$A6#$CA' '#$DB#$C9#$D2#$C9#$CE#$A6'', FitText('', 0) = '');
  Check(#$DB#$C9#$D2#$C9#$CE#$C1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$C7#$CF' '#$D2#$D1#$C4#$CB#$C1' - 0', TextWidth('') = 0);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$CF#$D4#$D2#$C9#$CD#$D5#$A4' '#$D4#$D2#$C9#$CB#$D2#$C1#$D0#$CB#$C9'',
    not EndsWithDots(FitText('', 1)));

  WriteLn('== '#$F4#$C5#$CB#$D3#$D4', '#$CB#$CF#$D2#$CF#$D4#$DB#$C9#$CA' '#$DA#$C1' '#$DB#$C9#$D2#$C9#$CE#$D5' ==');

  Cyr := #$F7#$C9#$DB#$CE#$D1'';
  Check(#$CB#$CF#$D2#$CF#$D4#$CB#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$DA#$CD#$A6#$CE'', FitText(Cyr, 10000) = Cyr);
  Check(#$D2#$D1#$C4#$CF#$CB' '#$D2#$A6#$D7#$CE#$CF' '#$D0#$CF' '#$CD#$C5#$D6#$A6' '#$CE#$C5' '#$D2#$A6#$D6#$C5#$D4#$D8#$D3#$D1'',
    FitText(Cyr, TextWidth(Cyr)) = Cyr);
  Check(#$D2#$D1#$C4#$CF#$CB' '#$CE#$C1' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$D7#$D5#$D6#$DE#$C9#$CA' '#$DA#$C1' '#$CD#$C5#$D6#$D5' '#$CE#$C5' '#$D2#$A6#$D6#$C5#$D4#$D8#$D3#$D1'',
    FitText(Cyr, TextWidth(Cyr) + 1) = Cyr);
  Check(#$CB#$CF#$D2#$CF#$D4#$CB#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$CF#$D4#$D2#$C9#$CD#$D5#$A4' '#$D4#$D2#$C9#$CB#$D2#$C1#$D0#$CB#$C9'',
    not EndsWithDots(FitText(Cyr, TextWidth(Cyr))));

  WriteLn('== '#$EB#$C9#$D2#$C9#$CC#$C9#$C3#$D1' (2 '#$C2#$C1#$CA#$D4#$C9') ==');

  Cyr := #$B7#$D6#$C1#$CB' '#$D5' '#$D4#$D5#$CD#$C1#$CE#$A6' '#$FD#$C9#$D4#$CF#$CB'';
  Check(#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1' '#$DB#$C9#$D2#$DB#$C1' '#$DA#$C1' '#$CD#$C5#$D6#$D5' '#$D2#$A6#$D6#$C5#$D4#$D8#$D3#$D1'',
    Length(FitText(Cyr, 40)) < Length(Cyr), FitText(Cyr, 40));
  Check(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$C1' '#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1' '#$CB#$A6#$CE#$DE#$C1#$A4#$D4#$D8#$D3#$D1' '#$D4#$D2#$C9#$CB#$D2#$C1#$D0#$CB#$CF#$C0'',
    EndsWithDots(FitText(Cyr, 40)));
  Check(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$C1' '#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1' '#$D7#$CD#$A6#$DD#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$CD#$C5#$D6#$D5'',
    TextWidth(FitText(Cyr, 40)) <= 40);

  SweepWidths(#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1'', Cyr);

  { Окремо - кирилиця без проб╕л╕в: тод╕ кожен символ р╕вно 2 байти, ╕ форма
    т╕ла перев╕ря╓ться точно. Проб╕л у зразку вище з╕псував би арифметику. }
  S := #$B7#$D6#$C1#$CB#$F5#$F4#$D5#$CD#$C1#$CE#$A6#$FD#$C9#$D4#$CF#$CB'';
  Body := CutBody(FitText(S, 40));
  Check(#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1' '#$C2#$C5#$DA' '#$D0#$D2#$CF#$C2#$A6#$CC#$A6#$D7': '#$D4#$A6#$CC#$CF' '#$CD#$C1#$A4' '#$D0#$C1#$D2#$CE#$D5' '#$C4#$CF#$D7#$D6#$C9#$CE#$D5'',
    (Length(Body) mod 2) = 0, Format('%d '#$C2#$C1#$CA#$D4#$A6#$D7'', [Length(Body)]));
  Check(#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1' '#$C2#$C5#$DA' '#$D0#$D2#$CF#$C2#$A6#$CC#$A6#$D7': '#$D4#$A6#$CC#$CF' - '#$C3#$A6#$CC#$C5' UTF-8', StrictUtf8(Body), Body);
  Check(#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1' '#$C2#$C5#$DA' '#$D0#$D2#$CF#$C2#$A6#$CC#$A6#$D7': '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7' '#$D3#$D4#$A6#$CC#$D8#$CB#$C9', '#$D3#$CB#$A6#$CC#$D8#$CB#$C9' '#$C2#$C1#$CA#$D4#$A6#$D7' '#$CE#$C1#$D7#$D0#$A6#$CC'',
    CodePointCount(Body) = Length(Body) div 2,
    Format('%d '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7' '#$CE#$C1' %d '#$C2#$C1#$CA#$D4#$A6#$D7'', [CodePointCount(Body), Length(Body)]));
  SweepWidths(#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1' '#$C2#$C5#$DA' '#$D0#$D2#$CF#$C2#$A6#$CC#$A6#$D7'', S);

  WriteLn('== '#$FE#$CF#$D4#$C9#$D2#$C9#$C2#$C1#$CA#$D4#$CF#$D7#$A6' '#$D3#$C9#$CD#$D7#$CF#$CC#$C9' ==');

  { Емукодз╕ збира╓мо з байт╕в, щоб не залежати в╕д кодування джерела:
    U+1F600 = F0 9F 98 80. }
  Four := #$F0#$9F#$98#$80 + #$F0#$9F#$98#$81 + #$F0#$9F#$98#$82;
  Check(#$DE#$CF#$D4#$C9#$D2#$C9#$C2#$C1#$CA#$D4#$CF#$D7#$A6': '#$D2#$D1#$C4#$CF#$CB' '#$C3#$A6#$CC#$C9#$CA', '#$D1#$CB#$DD#$CF' '#$D7#$CD#$A6#$DD#$C1#$A4#$D4#$D8#$D3#$D1'',
    FitText(Four, TextWidth(Four)) = Four);
  Check(#$DE#$CF#$D4#$C9#$D2#$C9#$C2#$C1#$CA#$D4#$CF#$D7#$A6': '#$D2#$A6#$D6#$C5#$D4#$D8#$D3#$D1', '#$CB#$CF#$CC#$C9' '#$CE#$C5' '#$D7#$CD#$A6#$DD#$C1#$A4#$D4#$D8#$D3#$D1'',
    FitText(Four, TextWidth(Four) - 1) <> Four);
  Body := CutBody(FitText(Four, TextWidth(Four) - 1));
  Check(#$DE#$CF#$D4#$C9#$D2#$C9#$C2#$C1#$CA#$D4#$CF#$D7#$A6': '#$D4#$A6#$CC#$CF' - '#$C3#$A6#$CC#$C5' UTF-8', StrictUtf8(Body));
  Check(#$DE#$CF#$D4#$C9#$D2#$C9#$C2#$C1#$CA#$D4#$CF#$D7#$A6': '#$D4#$A6#$CC#$CF' '#$CB#$D2#$C1#$D4#$CE#$C5' 4 '#$C2#$C1#$CA#$D4#$C1#$CD'', (Length(Body) mod 4) = 0,
    Format('%d '#$C2#$C1#$CA#$D4#$A6#$D7'', [Length(Body)]));
  Check(#$DE#$CF#$D4#$C9#$D2#$C9#$C2#$C1#$CA#$D4#$CF#$D7#$A6': '#$D4#$A6#$CC#$CF' '#$CE#$C5' '#$D2#$D7#$C5' '#$D3#$C9#$CD#$D7#$CF#$CC' '#$CE#$C1#$D7#$D0#$A6#$CC'', ValidEnd(Body));
  SweepWidths(#$DE#$CF#$D4#$C9#$D2#$C9#$C2#$C1#$CA#$D4#$CF#$D7#$A6'', Four);

  WriteLn('== '#$ED#$A6#$DB#$C1#$CE#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4' ==');

  Mixed := 'a'#$F1'' + #$F0#$9F#$98#$80 + #$A7'b'#$E0'' + #$D0#$84;
  Check(#$CD#$A6#$DB#$C1#$CE#$C9#$CA': '#$D3#$D4#$D2#$CF#$C7#$C9#$CA' '#$D2#$CF#$DA#$C2#$A6#$D2' '#$D7#$C9#$C8#$A6#$C4#$CE#$CF#$C7#$CF' '#$D2#$D1#$C4#$CB#$C1'', StrictUtf8(Mixed));
  SweepWidths(#$CD#$A6#$DB#$C1#$CE#$C9#$CA'', Mixed);

  WriteLn('== '#$E4#$D5#$D6#$C5' '#$D7#$D5#$DA#$D8#$CB#$A6' '#$CD#$C5#$D6#$A6' ==');

  Check(#$DB#$C9#$D2#$C9#$CE#$C1' 0 '#$CE#$C1' '#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$A6' '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'', FitText(#$F7#$C9#$DB#$CE#$D1'', 0) = '');
  Check(#$DB#$C9#$D2#$C9#$CE#$C1' 1 '#$CE#$C1' '#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$A6' '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'', FitText(#$F7#$C9#$DB#$CE#$D1'', 1) = '');
  Check(#$DB#$C9#$D2#$C9#$CE#$C1' 3 '#$CE#$C1' '#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$A6' '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'', FitText(#$F7#$C9#$DB#$CE#$D1'', 3) = '');
  Fitted := FitText(#$F7#$C9#$DB#$CE#$D1'', 20);
  Check(#$D7#$D5#$DA#$D8#$CB#$C1' '#$CD#$C5#$D6#$C1' '#$C4#$C1#$A4' '#$C1#$C2#$CF' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB', '#$C1#$C2#$CF' '#$D4#$D2#$C9#$CB#$D2#$C1#$D0#$CB#$D5'',
    (Fitted = '') or EndsWithDots(Fitted), Fitted);
  Check(#$D7#$D5#$DA#$D8#$CB#$C1' '#$CD#$C5#$D6#$C1' '#$CE#$C5' '#$C4#$C1#$A4' '#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$CF#$C7#$CF' '#$D3#$C9#$CD#$D7#$CF#$CC#$C1'',
    StrictUtf8(CutBody(Fitted)), CutBody(Fitted));

  WriteLn('== '#$B6#$CE#$D7#$C1#$D2#$A6#$C1#$CE#$D4': '#$D6#$CF#$C4#$CE#$C1' '#$DB#$C9#$D2#$C9#$CE#$C1' '#$CE#$C5' '#$D2#$D7#$C5' '#$D3#$C9#$CD#$D7#$CF#$CC' ==');

  { Наскр╕зний прог╕н по вс╕х трьох родинах разом. }
  S := Cyr + Four + Mixed;
  Check(#$DA#$D7#$C5#$C4#$C5#$CE#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' - '#$C3#$A6#$CC#$C5' UTF-8', StrictUtf8(S));
  SweepWidths(#$DA#$D7#$C5#$C4#$C5#$CE#$C9#$CA'', S);

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
