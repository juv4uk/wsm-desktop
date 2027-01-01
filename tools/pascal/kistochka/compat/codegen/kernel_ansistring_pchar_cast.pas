{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Приведення PChar/PAnsiChar до AnsiString: AnsiString(P).
  Стіна: kernel/src/wsm.vmx.pas:1295 - `Step := AnsiString(FailStep)`, де
  FailStep: PAnsiChar. Кісточка відмовляла ceUnknownName на імені типу в
  дужках (ім'я типу парсер кладе вузлом akNamedType, а Expression шукав
  лише вбудовані скалярні приведення й виклики підпрограм), хоч FPC
  приймає й копіює байти до першого нуля.
  Що перевіряється:
  - AnsiString(PChar) і AnsiString(PAnsiChar): довжина, байти, порівняння;
  - nil і порожній PChar дають порожній рядок, Length = 0;
  - приведення бере участь у конкатенації й порівнянні як AnsiString;
  - два приведення в одному виразі не затирають одне одного (кожне має
    власний блок тимчасової арени);
  - результат можна зберегти в змінну й перечитати.
  Обидві програми друкують те саме й виходять з тим самим кодом. }
{$mode fpc}{$CODEPAGE UTF8}{$H+}
program kernel_ansistring_pchar_cast;

var
  S, T: AnsiString;
  P: PChar;
  A: PAnsiChar;
  N: Integer;

function NameOf(N: Integer): PChar;
begin
  if N = 0 then
    NameOf := 'zero'
  else if N = 1 then
    NameOf := 'one'
  else
    NameOf := '';
end;

begin
  P := 'hello';
  S := AnsiString(P);
  WriteLn('[', S, '] ', Length(S));
  if S <> 'hello' then Halt(1);

  A := 'pchar';
  S := AnsiString(A);
  WriteLn('[', S, '] ', Length(S));
  if S <> 'pchar' then Halt(2);

  P := nil;
  S := AnsiString(P);
  WriteLn('[', S, '] ', Length(S));
  if Length(S) <> 0 then Halt(3);

  P := '';
  S := AnsiString(P);
  if Length(S) <> 0 then Halt(4);

  P := 'vmx';
  S := AnsiString(P) + '!';
  if S <> 'vmx!' then Halt(5);
  if AnsiString(P) + '?' <> 'vmx?' then Halt(6);
  if not (AnsiString(P) = 'vmx') then Halt(7);

  P := 'left';
  A := 'right';
  T := AnsiString(P) + '|' + AnsiString(A);
  WriteLn(T);
  if T <> 'left|right' then Halt(8);

  for N := 0 to 2 do
  begin
    S := AnsiString(NameOf(N));
    WriteLn(N, ':[', S, '] ', Length(S));
  end;

  WriteLn('ok');
  Halt(0);
end.
