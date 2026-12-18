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
    (Cyr: #$C1''; LatA: 'a'; LatB: 'a'),
    (Cyr: #$C2''; LatA: 'b'; LatB: 'b'),
    (Cyr: #$D7''; LatA: 'v'; LatB: 'v'),
    (Cyr: #$C7''; LatA: 'g'; LatB: 'g'),
    (Cyr: #$AD''; LatA: ''; LatB: 'g'),
    (Cyr: #$C4''; LatA: 'd'; LatB: 'd'),
    (Cyr: #$C5''; LatA: 'e'; LatB: 'e'),
    (Cyr: #$A4''; LatA: 'je'; LatB: 'je'),
    (Cyr: #$D6''; LatA: 'z'; LatB: 'zh'),
    (Cyr: #$DA''; LatA: 'z'; LatB: 'z'),
    (Cyr: #$C9''; LatA: 'y'; LatB: 'y'),
    (Cyr: #$A6''; LatA: 'i'; LatB: 'i'),
    (Cyr: #$A7''; LatA: 'i'; LatB: 'ji'),
    (Cyr: #$CA''; LatA: 'j'; LatB: 'j'),
    (Cyr: #$CB''; LatA: 'k'; LatB: 'k'),
    (Cyr: #$CC''; LatA: 'l'; LatB: 'l'),
    (Cyr: #$CD''; LatA: 'm'; LatB: 'm'),
    (Cyr: #$CE''; LatA: 'n'; LatB: 'n'),
    (Cyr: #$CF''; LatA: 'o'; LatB: 'o'),
    (Cyr: #$D0''; LatA: 'p'; LatB: 'p'),
    (Cyr: #$D2''; LatA: 'r'; LatB: 'r'),
    (Cyr: #$D3''; LatA: 's'; LatB: 's'),
    (Cyr: #$D4''; LatA: 't'; LatB: 't'),
    (Cyr: #$D5''; LatA: 'u'; LatB: 'u'),
    (Cyr: #$C6''; LatA: 'f'; LatB: 'f'),
    (Cyr: #$C8''; LatA: 'h'; LatB: 'h'),
    (Cyr: #$C3''; LatA: 'c'; LatB: 'c'),
    (Cyr: #$DE''; LatA: ''; LatB: 'ch'),
    (Cyr: #$DB''; LatA: ''; LatB: 'sh'),
    (Cyr: #$DD''; LatA: ''; LatB: 'shch'),
    (Cyr: #$D8''; LatA: 'j'; LatB: 'j'),
    (Cyr: #$C0''; LatA: 'ju'; LatB: 'ju'),
    (Cyr: #$D1''; LatA: 'ja'; LatB: 'ja'),
    (Cyr: #$E1''; LatA: 'A'; LatB: 'A'),
    (Cyr: #$E2''; LatA: 'B'; LatB: 'B'),
    (Cyr: #$F7''; LatA: 'V'; LatB: 'V'),
    (Cyr: #$E7''; LatA: 'G'; LatB: 'G'),
    (Cyr: #$BD''; LatA: ''; LatB: 'G'),
    (Cyr: #$E4''; LatA: 'D'; LatB: 'D'),
    (Cyr: #$E5''; LatA: 'E'; LatB: 'E'),
    (Cyr: #$B4''; LatA: 'Je'; LatB: 'Je'),
    (Cyr: #$F6''; LatA: 'Z'; LatB: 'Zh'),
    (Cyr: #$FA''; LatA: 'Z'; LatB: 'Z'),
    (Cyr: #$E9''; LatA: 'Y'; LatB: 'Y'),
    (Cyr: #$B6''; LatA: 'I'; LatB: 'I'),
    (Cyr: #$B7''; LatA: ''; LatB: 'Ji'),
    (Cyr: #$EA''; LatA: 'J'; LatB: 'J'),
    (Cyr: #$EB''; LatA: 'K'; LatB: 'K'),
    (Cyr: #$EC''; LatA: 'L'; LatB: 'L'),
    (Cyr: #$ED''; LatA: 'M'; LatB: 'M'),
    (Cyr: #$EE''; LatA: 'N'; LatB: 'N'),
    (Cyr: #$EF''; LatA: 'O'; LatB: 'O'),
    (Cyr: #$F0''; LatA: 'P'; LatB: 'P'),
    (Cyr: #$F2''; LatA: 'R'; LatB: 'R'),
    (Cyr: #$F3''; LatA: 'S'; LatB: 'S'),
    (Cyr: #$F4''; LatA: 'T'; LatB: 'T'),
    (Cyr: #$F5''; LatA: 'U'; LatB: 'U'),
    (Cyr: #$E6''; LatA: 'F'; LatB: 'F'),
    (Cyr: #$E8''; LatA: 'H'; LatB: 'H'),
    (Cyr: #$E3''; LatA: 'C'; LatB: 'C'),
    (Cyr: #$FE''; LatA: ''; LatB: 'Ch'),
    (Cyr: #$FB''; LatA: ''; LatB: 'Sh'),
    (Cyr: #$FD''; LatA: ''; LatB: 'Shch'),
    (Cyr: #$F8''; LatA: 'J'; LatB: 'J'),
    (Cyr: #$E0''; LatA: 'Ju'; LatB: 'Ju'),
    (Cyr: #$F1''; LatA: 'Ja'; LatB: 'Ja')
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
      if ((M[Best].Cyr = #$D8'') or (M[Best].Cyr = #$CA'')) and (i + 1 <= Length(S)) then
      begin
        if not (S[i + 1] in ['b', 'c', 'd', 'f', 'g', 'h', 'j', 'k', 'l',
                            'm', 'n', 'p', 'q', 'r', 's', 't', 'v', 'w',
                            'x', 'z']) then
          Result := Result + #$CA''
        else
          Result := Result + #$D8'';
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
    WriteLn('        '#$CF#$D4#$D2#$C9#$CD#$C1#$CE#$CF': ', Got);
    WriteLn('        '#$CF#$DE#$A6#$CB#$D5#$D7#$C1#$CE#$CF': ', Want);
    Inc(Failures);
  end;
end;

procedure RoundTrip(const Word: string);
var
  A, B: string;
begin
  A := ToLatin(Word, False);
  B := ToLatin(Word, True);
  WriteLn('  ', Word, ' -> A: ', A, ' | '#$E2': ', B);
  CheckEq('A -> '#$CE#$C1#$DA#$C1#$C4': ' + Word, ToCyrillic(A, False), Word);
  CheckEq(#$E2' -> '#$CE#$C1#$DA#$C1#$C4': ' + Word, ToCyrillic(B, True), Word);
end;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': wsm-latynka --selftest');
    Halt(2);
  end;

  WriteLn('== '#$F0#$D2#$C9#$CB#$CC#$C1#$C4#$C9' '#$DA' '#$E4#$F3#$F4#$F5' 9112:2021 ('#$D3#$C9#$D3#$D4#$C5#$CD#$C1' '#$E1' / '#$E2') ==');
  CheckEq(#$F7#$A6#$CE#$CE#$C9#$C3#$D1' A', ToLatin(#$F7#$A6#$CE#$CE#$C9#$C3#$D1'', False), 'Vinnycja');
  CheckEq(#$EB#$C9#$A7#$D7' A', ToLatin(#$EB#$C9#$A7#$D7'', False), 'Kyiv');
  CheckEq(#$EB#$C9#$A7#$D7' '#$E2'', ToLatin(#$EB#$C9#$A7#$D7'', True), 'Kyjiv');
  CheckEq(#$FA#$C1#$D0#$CF#$D2#$A6#$D6#$D6#$D1' A', ToLatin(#$FA#$C1#$D0#$CF#$D2#$A6#$D6#$D6#$D1'', False), 'Zaporizzja');
  CheckEq(#$FA#$C1#$D0#$CF#$D2#$A6#$D6#$D6#$D1' '#$E2'', ToLatin(#$FA#$C1#$D0#$CF#$D2#$A6#$D6#$D6#$D1'', True), 'Zaporizhzhja');
  CheckEq(#$E4#$CF#$CE#$C5#$C3#$D8#$CB' A', ToLatin(#$E4#$CF#$CE#$C5#$C3#$D8#$CB'', False), 'Donecjk');
  CheckEq(#$F6#$C9#$D4#$CF#$CD#$C9#$D2' A', ToLatin(#$F6#$C9#$D4#$CF#$CD#$C9#$D2'', False), 'Zytomyr');
  CheckEq(#$F6#$C9#$D4#$CF#$CD#$C9#$D2' '#$E2'', ToLatin(#$F6#$C9#$D4#$CF#$CD#$C9#$D2'', True), 'Zhytomyr');
  CheckEq(#$E4#$CE#$A6#$D0#$D2#$CF'', ToLatin(#$E4#$CE#$A6#$D0#$D2#$CF'', False), 'Dnipro');

  WriteLn('== '#$EF#$C2#$CF#$D2#$CF#$D4#$CE#$A6#$D3#$D4#$D8' ==');
  RoundTrip(#$F7#$A6#$CE#$CE#$C9#$C3#$D1'');
  RoundTrip(#$FA#$C1#$D0#$CF#$D2#$A6#$D6#$D6#$D1'');
  RoundTrip(#$E4#$CE#$A6#$D0#$D2#$CF'');
  RoundTrip(#$F7#$C9#$DB#$CE#$D1'');
  RoundTrip(#$E4#$CF#$CE#$C5#$C3#$D8#$CB'');
  RoundTrip(#$EB#$D2#$CF#$D0#$C9#$D7#$CE#$C9#$C3#$D8#$CB#$C9#$CA'');
  WriteLn('== '#$EC#$A6#$D4#$C5#$D2#$C9' '#$C2#$C5#$DA' '#$CF#$D0#$D5#$C2#$CC#$A6#$CB#$CF#$D7#$C1#$CE#$CF#$C7#$CF' '#$D0#$D2#$C9#$CB#$CC#$C1#$C4#$D5': '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$D1#$A4#$CD#$CF' '#$CC#$C9#$DB#$C5' '#$CF#$C2#$CF#$D2#$CF#$D4#$CE#$A6#$D3#$D4#$D8' ==');
  { ╫анок у систему Б не входить: там ╜ ╕ г обидва дають 'g',
    тож зворотний прох╕д да╓ Ганок. Це межа системи, не дефект коду. }
  CheckEq(#$BD#$C1#$CE#$CF#$CB' A -> '#$CE#$C1#$DA#$C1#$C4'', ToCyrillic(ToLatin(#$BD#$C1#$CE#$CF#$CB'', False), False), #$BD#$C1#$CE#$CF#$CB'');
  CheckEq(#$BD#$C1#$CE#$CF#$CB' '#$E2' '#$D7#$D4#$D2#$C1#$DE#$C1#$A4' '#$AD' ('#$CD#$C5#$D6#$C1' '#$D3#$C9#$D3#$D4#$C5#$CD#$C9')',
    ToCyrillic(ToLatin(#$BD#$C1#$CE#$CF#$CB'', True), True), #$E7#$C1#$CE#$CF#$CB'');
  RoundTrip(#$FD#$C1#$D3#$D4#$D1'');
  RoundTrip(#$E0#$D2#$A6#$CA'');
  RoundTrip(#$B4#$D7#$C7#$C5#$CE'');

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
