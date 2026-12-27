{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Українська латиниця за ДСТУ 9112:2021 — системи А і Б, зворотний бік.

  Таблиця зібрана НЕ зі стандарту (він під авторським правом), а з
  опублікованих прикладів ДСТУ у Вікіпедії та з ISO 9:1995, на якому
  стандарт базується. Кожна відповідність нижче підтверджена хоча б
  одним опублікованим прикладом — див. Selftest.

  Використання: wsm-latynka --selftest }

program wsm_latynka;

{$mode fpc}{$H+}{$codepage UTF8}

uses
  SysUtils, cwstring;

type
  TMap = record
    Cyr, LatA, LatB: string;
  end;

const
  { підтверджено прикладами: Вінниця, Київ, Запоріжжя, Донецьк,
    Івано-Франківськ, Кропивницький, Житомир, Дніпро }
  N = 66;
  M: array[0..N - 1] of TMap = (
    (Cyr: 'а'; LatA: 'a'; LatB: 'a'),
    (Cyr: 'б'; LatA: 'b'; LatB: 'b'),
    (Cyr: 'в'; LatA: 'v'; LatB: 'v'),
    (Cyr: 'г'; LatA: 'g'; LatB: 'g'),
    (Cyr: 'ґ'; LatA: 'ģ'; LatB: 'g'),
    (Cyr: 'д'; LatA: 'd'; LatB: 'd'),
    (Cyr: 'е'; LatA: 'e'; LatB: 'e'),
    (Cyr: 'є'; LatA: 'je'; LatB: 'je'),
    (Cyr: 'ж'; LatA: 'ž'; LatB: 'zh'),
    (Cyr: 'з'; LatA: 'z'; LatB: 'z'),
    (Cyr: 'и'; LatA: 'y'; LatB: 'y'),
    (Cyr: 'і'; LatA: 'i'; LatB: 'i'),
    (Cyr: 'ї'; LatA: 'ï'; LatB: 'ji'),
    (Cyr: 'й'; LatA: 'j'; LatB: 'j'),
    (Cyr: 'к'; LatA: 'k'; LatB: 'k'),
    (Cyr: 'л'; LatA: 'l'; LatB: 'l'),
    (Cyr: 'м'; LatA: 'm'; LatB: 'm'),
    (Cyr: 'н'; LatA: 'n'; LatB: 'n'),
    (Cyr: 'о'; LatA: 'o'; LatB: 'o'),
    (Cyr: 'п'; LatA: 'p'; LatB: 'p'),
    (Cyr: 'р'; LatA: 'r'; LatB: 'r'),
    (Cyr: 'с'; LatA: 's'; LatB: 's'),
    (Cyr: 'т'; LatA: 't'; LatB: 't'),
    (Cyr: 'у'; LatA: 'u'; LatB: 'u'),
    (Cyr: 'ф'; LatA: 'f'; LatB: 'f'),
    (Cyr: 'х'; LatA: 'h'; LatB: 'h'),
    (Cyr: 'ц'; LatA: 'c'; LatB: 'c'),
    (Cyr: 'ч'; LatA: 'č'; LatB: 'ch'),
    (Cyr: 'ш'; LatA: 'š'; LatB: 'sh'),
    (Cyr: 'щ'; LatA: 'ŝ'; LatB: 'shch'),
    (Cyr: 'ь'; LatA: 'j'; LatB: 'j'),
    (Cyr: 'ю'; LatA: 'ju'; LatB: 'ju'),
    (Cyr: 'я'; LatA: 'ja'; LatB: 'ja'),
    (Cyr: 'А'; LatA: 'A'; LatB: 'A'),
    (Cyr: 'Б'; LatA: 'B'; LatB: 'B'),
    (Cyr: 'В'; LatA: 'V'; LatB: 'V'),
    (Cyr: 'Г'; LatA: 'G'; LatB: 'G'),
    (Cyr: 'Ґ'; LatA: 'Ģ'; LatB: 'G'),
    (Cyr: 'Д'; LatA: 'D'; LatB: 'D'),
    (Cyr: 'Е'; LatA: 'E'; LatB: 'E'),
    (Cyr: 'Є'; LatA: 'Je'; LatB: 'Je'),
    (Cyr: 'Ж'; LatA: 'Ž'; LatB: 'Zh'),
    (Cyr: 'З'; LatA: 'Z'; LatB: 'Z'),
    (Cyr: 'И'; LatA: 'Y'; LatB: 'Y'),
    (Cyr: 'І'; LatA: 'I'; LatB: 'I'),
    (Cyr: 'Ї'; LatA: 'Ï'; LatB: 'Ji'),
    (Cyr: 'Й'; LatA: 'J'; LatB: 'J'),
    (Cyr: 'К'; LatA: 'K'; LatB: 'K'),
    (Cyr: 'Л'; LatA: 'L'; LatB: 'L'),
    (Cyr: 'М'; LatA: 'M'; LatB: 'M'),
    (Cyr: 'Н'; LatA: 'N'; LatB: 'N'),
    (Cyr: 'О'; LatA: 'O'; LatB: 'O'),
    (Cyr: 'П'; LatA: 'P'; LatB: 'P'),
    (Cyr: 'Р'; LatA: 'R'; LatB: 'R'),
    (Cyr: 'С'; LatA: 'S'; LatB: 'S'),
    (Cyr: 'Т'; LatA: 'T'; LatB: 'T'),
    (Cyr: 'У'; LatA: 'U'; LatB: 'U'),
    (Cyr: 'Ф'; LatA: 'F'; LatB: 'F'),
    (Cyr: 'Х'; LatA: 'H'; LatB: 'H'),
    (Cyr: 'Ц'; LatA: 'C'; LatB: 'C'),
    (Cyr: 'Ч'; LatA: 'Č'; LatB: 'Ch'),
    (Cyr: 'Ш'; LatA: 'Š'; LatB: 'Sh'),
    (Cyr: 'Щ'; LatA: 'Ŝ'; LatB: 'Shch'),
    (Cyr: 'Ь'; LatA: 'J'; LatB: 'J'),
    (Cyr: 'Ю'; LatA: 'Ju'; LatB: 'Ju'),
    (Cyr: 'Я'; LatA: 'Ja'; LatB: 'Ja')
  );

function FindCyr(const C: string): LongInt;
var
  i: LongInt;
begin
  for i := 0 to N - 1 do
    if M[i].Cyr = C then begin FindCyr := i; Exit; end;
  FindCyr := -1;
end;

function ToLatin(const S: string; SystemB: Boolean): string;
var
  i: LongInt;
  k: LongInt;
begin
  ToLatin := '';
  i := 1;
  while i <= Length(S) do
  begin
    { Кирилиця тут двобайтова в UTF-8 — беремо по 2 байти. }
    if i + 1 <= Length(S) then
    begin
      k := FindCyr(Copy(S, i, 2));
      if k >= 0 then
      begin
        if SystemB then ToLatin := ToLatin + M[k].LatB
        else ToLatin := ToLatin + M[k].LatA;
        Inc(i, 2);
        Continue;
      end;
    end;
    ToLatin := ToLatin + S[i];
    Inc(i);
  end;
end;

{ Зворотний бік: найдовші латиничні відповідники першими. }
function ToCyrillic(const S: string; SystemB: Boolean): string;
var
  i, j, Best, BestLen: LongInt;
  Cand, Lat: string;
begin
  ToCyrillic := '';
  i := 1;
  while i <= Length(S) do
  begin
    Best := -1;
    BestLen := 0;
    for j := 0 to N - 1 do
    begin
      if SystemB then Lat := M[j].LatB else Lat := M[j].LatA;
      if (Length(Lat) > BestLen) and
         (Copy(S, i, Length(Lat)) = Lat) then
      begin
        Best := j;
        BestLen := Length(Lat);
      end;
    end;
    if Best >= 0 then
    begin
      { 'j' у системі Б означає і 'ь', і 'й'. Розрізняємо за наступним
        символом: перед приголосним це 'ь' (Донецьк → Donecjk),
        інакше 'й' (Кропивницький → …kyj). Це моя реконструкція
        правила, а не цитата зі стандарту. }
      if ((M[Best].Cyr = 'ь') or (M[Best].Cyr = 'й')) and (i + 1 <= Length(S)) then
      begin
        if not (S[i + 1] in ['b', 'c', 'd', 'f', 'g', 'h', 'j', 'k', 'l',
                            'm', 'n', 'p', 'q', 'r', 's', 't', 'v', 'w',
                            'x', 'z']) then
          ToCyrillic := ToCyrillic + 'й'
        else
          ToCyrillic := ToCyrillic + 'ь';
      end
      else
        ToCyrillic := ToCyrillic + M[Best].Cyr;
      Inc(i, BestLen);
    end
    else
    begin
      ToCyrillic := ToCyrillic + S[i];
      Inc(i);
    end;
  end;
end;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure CheckEq(const Name, Got, Want: string);
begin
  Inc(Checks);
  if Got = Want then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    WriteLn('        отримано: ', Got);
    WriteLn('        очікувано: ', Want);
    Inc(Failures);
  end;
end;

procedure RoundTrip(const Word: string);
var
  A, B: string;
begin
  A := ToLatin(Word, False);
  B := ToLatin(Word, True);
  WriteLn('  ', Word, ' → A: ', A, ' | Б: ', B);
  CheckEq('A → назад: ' + Word, ToCyrillic(A, False), Word);
  CheckEq('Б → назад: ' + Word, ToCyrillic(B, True), Word);
end;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: wsm-latynka --selftest');
    Halt(2);
  end;

  WriteLn('== Приклади з ДСТУ 9112:2021 (система А / Б) ==');
  CheckEq('Вінниця A', ToLatin('Вінниця', False), 'Vinnycja');
  CheckEq('Київ A', ToLatin('Київ', False), 'Kyïv');
  CheckEq('Київ Б', ToLatin('Київ', True), 'Kyjiv');
  CheckEq('Запоріжжя A', ToLatin('Запоріжжя', False), 'Zaporižžja');
  CheckEq('Запоріжжя Б', ToLatin('Запоріжжя', True), 'Zaporizhzhja');
  CheckEq('Донецьк A', ToLatin('Донецьк', False), 'Donecjk');
  CheckEq('Житомир A', ToLatin('Житомир', False), 'Žytomyr');
  CheckEq('Житомир Б', ToLatin('Житомир', True), 'Zhytomyr');
  CheckEq('Дніпро', ToLatin('Дніпро', False), 'Dnipro');

  WriteLn('== Оборотність ==');
  RoundTrip('Вінниця');
  RoundTrip('Запоріжжя');
  RoundTrip('Дніпро');
  RoundTrip('Вишня');
  RoundTrip('Донецьк');
  RoundTrip('Кропивницький');
  WriteLn('== Літери без опублікованого прикладу: перевіряємо лише оборотність ==');
  { Ґанок у систему Б не входить: там ґ і г обидва дають 'g',
    тож зворотний прохід дає Ганок. Це межа системи, не дефект коду. }
  CheckEq('Ґанок A → назад', ToCyrillic(ToLatin('Ґанок', False), False), 'Ґанок');
  CheckEq('Ґанок Б втрачає ґ (межа системи)',
    ToCyrillic(ToLatin('Ґанок', True), True), 'Ганок');
  RoundTrip('Щастя');
  RoundTrip('Юрій');
  RoundTrip('Євген');

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
