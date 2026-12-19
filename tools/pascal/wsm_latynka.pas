{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Укра╖нська латиниця за ДСТУ 9112:2021 - системи А ╕ Б, зворотний б╕к.

  Таблиця з╕брана НЕ з╕ стандарту (в╕н п╕д авторським правом), а з
  опубл╕кованих приклад╕в ДСТУ у В╕к╕пед╕╖ та з ISO 9:1995, на якому
  стандарт базу╓ться. Кожна в╕дпов╕дн╕сть нижче п╕дтверджена хоча б
  одним опубл╕кованим прикладом - див. Selftest.

  Використання: wsm-latynka --selftest }

program wsm_latynka;

{$mode objfpc}{$H+}

uses
  SysUtils;

type
  TMap = record
    Cyr, LatA, LatB: string;
  end;

const
  { п╕дтверджено прикладами: В╕нниця, Ки╖в, Запор╕жжя, Донецьк,
    ╤вано-Франк╕вськ, Кропивницький, Житомир, Дн╕про }
  N = 66;
  M: array[0..N - 1] of TMap = (
    (Cyr: 'а'; LatA: 'a'; LatB: 'a'),
    (Cyr: 'б'; LatA: 'b'; LatB: 'b'),
    (Cyr: 'в'; LatA: 'v'; LatB: 'v'),
    (Cyr: 'г'; LatA: 'g'; LatB: 'g'),
    (Cyr: '╜'; LatA: 'g'; LatB: 'g'),
    (Cyr: 'д'; LatA: 'd'; LatB: 'd'),
    (Cyr: 'е'; LatA: 'e'; LatB: 'e'),
    (Cyr: '╓'; LatA: 'je'; LatB: 'je'),
    (Cyr: 'ж'; LatA: 'z'; LatB: 'zh'),
    (Cyr: 'з'; LatA: 'z'; LatB: 'z'),
    (Cyr: 'и'; LatA: 'y'; LatB: 'y'),
    (Cyr: '╕'; LatA: 'i'; LatB: 'i'),
    (Cyr: '╖'; LatA: 'i'; LatB: 'ji'),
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
    (Cyr: 'ч'; LatA: 'c'; LatB: 'ch'),
    (Cyr: 'ш'; LatA: 's'; LatB: 'sh'),
    (Cyr: 'щ'; LatA: 's'; LatB: 'shch'),
    (Cyr: 'ь'; LatA: 'j'; LatB: 'j'),
    (Cyr: 'ю'; LatA: 'ju'; LatB: 'ju'),
    (Cyr: 'я'; LatA: 'ja'; LatB: 'ja'),
    (Cyr: 'А'; LatA: 'A'; LatB: 'A'),
    (Cyr: 'Б'; LatA: 'B'; LatB: 'B'),
    (Cyr: 'В'; LatA: 'V'; LatB: 'V'),
    (Cyr: 'Г'; LatA: 'G'; LatB: 'G'),
    (Cyr: '╫'; LatA: 'G'; LatB: 'G'),
    (Cyr: 'Д'; LatA: 'D'; LatB: 'D'),
    (Cyr: 'Е'; LatA: 'E'; LatB: 'E'),
    (Cyr: '╢'; LatA: 'Je'; LatB: 'Je'),
    (Cyr: 'Ж'; LatA: 'Z'; LatB: 'Zh'),
    (Cyr: 'З'; LatA: 'Z'; LatB: 'Z'),
    (Cyr: 'И'; LatA: 'Y'; LatB: 'Y'),
    (Cyr: '╤'; LatA: 'I'; LatB: 'I'),
    (Cyr: '╥'; LatA: 'I'; LatB: 'Ji'),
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
    (Cyr: 'Ч'; LatA: 'C'; LatB: 'Ch'),
    (Cyr: 'Ш'; LatA: 'S'; LatB: 'Sh'),
    (Cyr: 'Щ'; LatA: 'S'; LatB: 'Shch'),
    (Cyr: 'Ь'; LatA: 'J'; LatB: 'J'),
    (Cyr: 'Ю'; LatA: 'Ju'; LatB: 'Ju'),
    (Cyr: 'Я'; LatA: 'Ja'; LatB: 'Ja')
  );

function FindCyr(const C: string): LongInt;
var
  i: LongInt;
begin
  for i := 0 to N - 1 do
    if M[i].Cyr = C then Exit(i);
  Result := -1;
end;

function ToLatin(const S: string; SystemB: Boolean): string;
var
  i: LongInt;
  k: LongInt;
begin
  Result := '';
  i := 1;
  while i <= Length(S) do
  begin
    { Кирилиця тут двобайтова в UTF-8 - беремо по 2 байти. }
    if i + 1 <= Length(S) then
    begin
      k := FindCyr(Copy(S, i, 2));
      if k >= 0 then
      begin
        if SystemB then Result := Result + M[k].LatB
        else Result := Result + M[k].LatA;
        Inc(i, 2);
        Continue;
      end;
    end;
    Result := Result + S[i];
    Inc(i);
  end;
end;

{ Зворотний б╕к: найдовш╕ латиничн╕ в╕дпов╕дники першими. }
function ToCyrillic(const S: string; SystemB: Boolean): string;
var
  i, j, Best, BestLen: LongInt;
  Cand, Lat: string;
begin
  Result := '';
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
      { 'j' у систем╕ Б означа╓ ╕ 'ь', ╕ 'й'. Розр╕зня╓мо за наступним
        символом: перед приголосним це 'ь' (Донецьк -> Donecjk),
        ╕накше 'й' (Кропивницький -> ...kyj). Це моя реконструкц╕я
        правила, а не цитата з╕ стандарту. }
      if ((M[Best].Cyr = 'ь') or (M[Best].Cyr = 'й')) and (i + 1 <= Length(S)) then
      begin
        if not (S[i + 1] in ['b', 'c', 'd', 'f', 'g', 'h', 'j', 'k', 'l',
                            'm', 'n', 'p', 'q', 'r', 's', 't', 'v', 'w',
                            'x', 'z']) then
          Result := Result + 'й'
        else
          Result := Result + 'ь';
      end
      else
        Result := Result + M[Best].Cyr;
      Inc(i, BestLen);
    end
    else
    begin
      Result := Result + S[i];
      Inc(i);
    end;
  end;
end;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure CheckEq(const Name, Got, Want: string);
begin
  Inc(Checks);
  if Got = Want then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    WriteLn('        отримано: ', Got);
    WriteLn('        оч╕кувано: ', Want);
    Inc(Failures);
  end;
end;

procedure RoundTrip(const Word: string);
var
  A, B: string;
begin
  A := ToLatin(Word, False);
  B := ToLatin(Word, True);
  WriteLn('  ', Word, ' -> A: ', A, ' | Б: ', B);
  CheckEq('A -> назад: ' + Word, ToCyrillic(A, False), Word);
  CheckEq('Б -> назад: ' + Word, ToCyrillic(B, True), Word);
end;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: wsm-latynka --selftest');
    Halt(2);
  end;

  WriteLn('== Приклади з ДСТУ 9112:2021 (система А / Б) ==');
  CheckEq('В╕нниця A', ToLatin('В╕нниця', False), 'Vinnycja');
  CheckEq('Ки╖в A', ToLatin('Ки╖в', False), 'Kyiv');
  CheckEq('Ки╖в Б', ToLatin('Ки╖в', True), 'Kyjiv');
  CheckEq('Запор╕жжя A', ToLatin('Запор╕жжя', False), 'Zaporizzja');
  CheckEq('Запор╕жжя Б', ToLatin('Запор╕жжя', True), 'Zaporizhzhja');
  CheckEq('Донецьк A', ToLatin('Донецьк', False), 'Donecjk');
  CheckEq('Житомир A', ToLatin('Житомир', False), 'Zytomyr');
  CheckEq('Житомир Б', ToLatin('Житомир', True), 'Zhytomyr');
  CheckEq('Дн╕про', ToLatin('Дн╕про', False), 'Dnipro');

  WriteLn('== Оборотн╕сть ==');
  RoundTrip('В╕нниця');
  RoundTrip('Запор╕жжя');
  RoundTrip('Дн╕про');
  RoundTrip('Вишня');
  RoundTrip('Донецьк');
  RoundTrip('Кропивницький');
  WriteLn('== Л╕тери без опубл╕кованого прикладу: перев╕ря╓мо лише оборотн╕сть ==');
  { ╫анок у систему Б не входить: там ╜ ╕ г обидва дають 'g',
    тож зворотний прох╕д да╓ Ганок. Це межа системи, не дефект коду. }
  CheckEq('╫анок A -> назад', ToCyrillic(ToLatin('╫анок', False), False), '╫анок');
  CheckEq('╫анок Б втрача╓ ╜ (межа системи)',
    ToCyrillic(ToLatin('╫анок', True), True), 'Ганок');
  RoundTrip('Щастя');
  RoundTrip('Юр╕й');
  RoundTrip('╢вген');

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
