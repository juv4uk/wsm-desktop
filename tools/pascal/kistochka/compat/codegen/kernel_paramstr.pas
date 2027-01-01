{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ParamStr(Index) у режимі H+: N-й аргумент командного рядка як AnsiString
  (0 - шлях програми), як у FPC.

  Стіна самозбірки: єдине власне джерело, яке Кісточка ще не збирає,
  kistochka_kernel_report.pas, читає каталоги з командного рядка через
  ParamStr (рядки 537 і 542). ParamCount Кісточка вже вміла (#2821), а
  ParamStr відмовляла `ceUnknownName`.

  Харнес (tests/codegen.sh) запускає обидва бінарники з однаковими
  аргументами: alpha beta gamma, далі 231-байтовий аргумент і порожній
  аргумент. ParamStr(0) - шлях програми, він у двох бінарників різний, тому
  друкуємо лише "непорожній", а не сам шлях.

  Межа: дані результату вкладаються у 231 байт (блок 256 мінус 24-байтовий
  заголовок і термінатор) - та сама межа, що в Copy і конкатенації. Довший
  аргумент обрізається. У режимі H- (ShortString) ParamStr лишається
  відмовою: refuse_paramstr_shortstring.pas.txt.

  Від'ємний Index тут не звіряємо: FPC 3.2.2 на ParamStr(-1) падає з
  runtime error 216, тобто поведінки, з якою можна порівнювати, немає.
  Кісточка для такого Index віддає порожній рядок. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_paramstr;

var
  I: LongInt;
  S: string;

begin
  WriteLn('[', ParamStr(1), ']');
  WriteLn('[', ParamStr(2), ']');
  WriteLn('[', ParamStr(3), ']');
  WriteLn('[', ParamStr(4), ']');
  WriteLn('[', ParamStr(5), ']');
  WriteLn('[', ParamStr(6), ']');
  if Length(ParamStr(0)) > 0 then
    WriteLn('argv0 nonempty');

  S := ParamStr(2);
  WriteLn('s=', S, ' len=', Length(S));

  I := 3;
  WriteLn('by index=', ParamStr(I), ' len=', Length(ParamStr(I)));

  if S = 'beta' then
    WriteLn('second=beta');
  S := ParamStr(6);
  if Length(S) = 0 then
    WriteLn('out of range is empty');

  WriteLn('again=[', ParamStr(1), '][', ParamStr(1), ']');
end.
