{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперевірка розбирача шрифту vy_fontparse.

  Навіщо. У #1535 я прибрав із цього модуля EFontError: помилка тепер
  приходить кодом у out Error, а не винятком. Ніхто не ловив той
  виняток — тобто помилковий шрифт валив викликача. Але після заміни
  в модуля не лишилось ЖОДНОГО прямого тесту: fontgen_selftest
  перевіряє інструмент, а не розбирач.

  Що тут закріплено:

    - справжній блок літери розбирається;
    - коментарі й порожні рядки ігноруються;
    - псевдонім `U+0041 A = U+0410` додає альтернативний код пошуку до тієї самої bitmap;
    - кожна помилка дає свій код, а не виняток:
        код двічі, немає рядків, рядки різної довжини,
        ширина за межею, вихід за клітинку;
    - порожній текст — не помилка, а порожній результат;
    - FontFind знаходить і не знаходить.
}

program vy_fontparse_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  { cwstring: без нього літерали стають UnicodeString, а модуль працює
    з AnsiString — порівняння хибне, хоч байти ті самі. }
  {$ifdef unix}cwstring,{$endif}
  vy_os_types, vy_os, vy_fontparse;

var
  Failures: LongInt;

procedure Check(Ok: Boolean; const What: string);
begin
  if not Ok then
  begin
    WriteLn('FAIL: ', What);
    Inc(Failures);
  end;
end;

{ Помилка мусить БУТИ — і мусить містити підрядок, щоб було видно, що
  саме зламалось, а не просто «щось не так». }
procedure CheckErr(const Text, Needle, What: string);
var
  G: TGlyphs;
  E: string;
begin
  G := FontParse(Text, E);
  Check(E <> '', What + ' — помилка є');
  Check(Pos(Needle, E) > 0, What + ' — у тексті помилки є «' + Needle + '», а є «' + E + '»');
  Check(Length(G) = 0, What + ' — літер не повернуто');
end;

var
  G: TGlyphs;
  E: string;
  Idx, AliasIndex, BaseIndex: LongInt;
begin
  Failures := 0;

  { 1. Справжній блок: 8 рядків по 5. }
  G := FontParse(
    'U+0410 А y=0'#10 +
    '.###.'#10 +
    '#...#'#10 +
    '#...#'#10 +
    '#####'#10 +
    '#...#'#10 +
    '#...#'#10 +
    '#...#'#10 +
    '.###.'#10, E);
  Check(E = '', 'справжній блок: без помилки, а є «' + E + '»');
  Check(Length(G) = 1, 'справжній блок: одна літера');
  if Length(G) = 1 then
  begin
    Check(G[0].Code = $0410, 'справжній блок: код U+0410');
    Check(G[0].Width = 5, 'справжній блок: ширина 5');
    Check(G[0].Data[0] = %01110000, 'справжній блок: перший рядок .###.');
    Check(G[0].Data[3] = %11111000, 'справжній блок: четвертий рядок #####');
  end;

  { 2. Коментарі й порожні рядки не заважають. }
  G := FontParse(
    '# заголовок файла'#10 +
    ''#10 +
    'U+0041 A y=0'#10 +
    '.#.'#10 +
    '###'#10 +
    '.#.'#10, E);
  Check(E = '', 'коментарі: без помилки');
  Check(Length(G) = 1, 'коментарі: одна літера');
  Check((Length(G) = 1) and (G[0].Code = $0041), 'коментарі: код U+0041');

  { 3. Псевдонім дає альтернативний код пошуку тієї самої bitmap. }
  G := FontParse(
    'U+0041 A = U+0410'#10 +
    'U+0410 А y=0'#10 +
    '.#.'#10 +
    '###'#10 +
    '.#.'#10, E);
  Check(E = '', 'псевдонім: без помилки, а є «' + E + '»');
  AliasIndex := FontFind(G, $0041);
  BaseIndex := FontFind(G, $0410);
  Check(Length(G) = 2, 'псевдонім: два коди пошуку для однієї bitmap');
  Check(AliasIndex >= 0, 'псевдонім: U+0041 доступний для пошуку');
  Check(BaseIndex >= 0, 'псевдонім: базовий U+0410 доступний для пошуку');
  if (AliasIndex >= 0) and (BaseIndex >= 0) then
  begin
    Check(G[AliasIndex].Width = G[BaseIndex].Width,
      'псевдонім: ширина bitmap не змінюється');
    for Idx := 0 to FontCell - 1 do
      Check(G[AliasIndex].Data[Idx] = G[BaseIndex].Data[Idx],
        'псевдонім: рядок bitmap ' + OsIntToStr(Idx) + ' тотожний');
  end;
  { 4. Порожній текст — не помилка. }
  G := FontParse('', E);
  Check(E = '', 'порожній текст: без помилки');
  Check(Length(G) = 0, 'порожній текст: літер немає');

  { 5. Код двічі. }
  CheckErr(
    'U+0041 A'#10'.#.'#10 +
    'U+0041 A'#10'.#.'#10,
    'задано двічі', 'код двічі');

  { 6. Немає рядків. }
  CheckErr('U+0041 A'#10, 'немає рядків', 'без рядків');

  { 7. Рядки різної довжини. }
  CheckErr(
    'U+0041 A'#10'.#.'#10'####'#10,
    'різної довжини', 'рядки різної довжини');

  { 8. Ширина за межею FontMaxW = 8. }
  CheckErr(
    'U+0041 A'#10 +
    '.........'#10 +
    '.........'#10,
    'ширина', 'ширина 9');

  { 9. Вихід за клітинку: FontCell = 9, 8 рядків із y=2 дають 10. }
  CheckErr(
    'U+0041 A y=2'#10 +
    '.#.'#10'.#.'#10'.#.'#10'.#.'#10 +
    '.#.'#10'.#.'#10'.#.'#10'.#.'#10,
    'виходить за', 'вихід за клітинку');

  { 10. Не заголовок літери. }
  CheckErr('це не заголовок'#10, 'не заголовок', 'сміття замість заголовка');

  { 11. FontFind. }
  G := FontParse(
    'U+0041 A'#10'.#.'#10'###'#10 +
    'U+0042 B'#10'###'#10'.#.'#10, E);
  Check(E = '', 'FontFind: розбір без помилки');
  Check(FontFind(G, $0041) = 0, 'FontFind знаходить першу');
  Check(FontFind(G, $0042) = 1, 'FontFind знаходить другу');
  Check(FontFind(G, $0043) = -1, 'FontFind не знаходить відсутню');
  Check(FontFind(G, 0) = -1, 'FontFind на нулі дає -1');

  if Failures = 0 then
    WriteLn('PASS: розбирач шрифту — контракт виконано')
  else
  begin
    WriteLn('vy_fontparse selftest: ', Failures, ' збоїв');
    Halt(1);
  end;
end.
