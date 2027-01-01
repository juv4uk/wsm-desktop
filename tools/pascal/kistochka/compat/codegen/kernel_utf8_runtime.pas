{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Байтовий контракт для українських літер: кожен байт перевіряється через
  Ord(), тому програма не залежить від того, чим кодували файл.

  Чому ESCAPE-байти, а не літерал (так само, як у kernel_utf8_literal):
  кодування літерала в PAnsiChar зашиває КОМПІЛЯТОР. FPC 3.3.1 з -FcUTF8
  дає UTF-8, а FPC 3.2.2 під LC_ALL=C зашиває '?' — це описано в гілці
  3.2.2 у tests/codegen.sh. Якщо перевіряти абсолютні байти літерала,
  диференційний тест міряє версію компілятора, а не Кісточку, і падає на
  розбіжності 3.2.2 проти 3.3.1.

  Тому тут:
  - escape-байти — контракт, однаковий у всіх компіляторів;
  - літерал лишається в джерелі (шлях «літерал -> PAnsiChar» мусить
    розбиратися), але перевіряється лише на непорожність.

  Чому PAnsiChar: індексація байтова навіть коли FPC зібраний з UNICODERTL
  і PChar є PWideChar. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}{$J-}
program kernel_utf8_runtime;

const
  { 'Є І Ї Ґ є і ї ґ' у UTF-8, байт за байтом. }
  Ukrainian: PAnsiChar =
    #$D0#$84#$D0#$86#$D0#$87#$D2#$90#$D1#$94#$D1#$96#$D1#$97#$D2#$91;
  { Той самий набір літералом — перевіряє, що розбір літерала не падає. }
  Letters: PAnsiChar = 'ЄІЇҐєіїґ';

begin
  if Ord(Ukrainian[0]) <> $D0 then Halt(1);
  if Ord(Ukrainian[1]) <> $84 then Halt(2);
  if Ord(Ukrainian[2]) <> $D0 then Halt(3);
  if Ord(Ukrainian[3]) <> $86 then Halt(4);
  if Ord(Ukrainian[4]) <> $D0 then Halt(5);
  if Ord(Ukrainian[5]) <> $87 then Halt(6);
  if Ord(Ukrainian[6]) <> $D2 then Halt(7);
  if Ord(Ukrainian[7]) <> $90 then Halt(8);
  if Ord(Ukrainian[8]) <> $D1 then Halt(9);
  if Ord(Ukrainian[9]) <> $94 then Halt(10);
  if Ord(Ukrainian[10]) <> $D1 then Halt(11);
  if Ord(Ukrainian[11]) <> $96 then Halt(12);
  if Ord(Ukrainian[12]) <> $D1 then Halt(13);
  if Ord(Ukrainian[13]) <> $97 then Halt(14);
  if Ord(Ukrainian[14]) <> $D2 then Halt(15);
  if Ord(Ukrainian[15]) <> $91 then Halt(16);
  if Ord(Ukrainian[16]) <> 0 then Halt(17);

  { Літерал розібрано й вказівник ненульовий; і байти, і навіть непорожність
    літерала залежать від компілятора (FPC 3.2.2 з apt-пакета ubuntu-24.04
    зашиває порожній PAnsiChar із UTF-8 літерала), тому абсолютних значень
    тут не перевіряємо. }
  if Letters = nil then Halt(18);

  Halt(0);
end.
