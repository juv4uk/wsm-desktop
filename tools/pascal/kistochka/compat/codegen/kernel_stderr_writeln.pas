{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$codepage UTF8}
{ Write і WriteLn у StdErr: перший аргумент - файл виводу, а не значення.

  `StdErr` і `StdOut` у FPC - це Text-змінні RTL. Text у підмножині немає,
  тож як звичайний вираз ім'я доходило до `Designator` і давало
  `ceUnknownName` (рядок 56 у пробнику з одного `WriteLn(StdErr, 'x')`).
  Саме цю форму вживає `kistochka_kernel_report.pas`, коли друкує підсумок
  межі в stderr.

  Тепер ім'я файлу розпізнається в місці виклику, до розбору аргументів:
  `WriteLn(StdErr, X)` пише в дескриптор 2, `WriteLn(StdOut, X)` - у 1,
  решта аргументів - як звичайно. Усі шість місць, що емітують `write`
  (ціле, символ, ShortString, AnsiString, PChar, новий рядок), беруть
  дескриптор із однієї змінної, тож stderr не обходиться ніде.

  Фікстура друкує в обидва дескриптори всіма формами - літерал, ціле зі
  знаком, символ, змінна ShortString, кілька аргументів в одному виклику,
  Write без нового рядка й порожній WriteLn(StdErr) - і завершується кодом
  7. Harness звіряє і stdout, і stderr, і код виходу з FPC. }
{$mode fpc}{$H+}
program kernel_stderr_writeln;

var
  S: ShortString;
  N: LongInt;

begin
  S := 'err-var';
  N := -42;

  { Літерал і ціле зі знаком - у stderr. }
  WriteLn(StdErr, 'to-stderr');
  WriteLn(StdErr, N);

  { Змінна ShortString. }
  WriteLn(StdErr, S);

  { Кілька аргументів в одному виклику: файл знімається лише з першого. }
  WriteLn(StdErr, 'n=', N, ' s=', S);

  { Символ і Write без нового рядка, потім порожній WriteLn(StdErr). }
  Write(StdErr, 'c');
  Write(StdErr, '!');
  WriteLn(StdErr);

  { Той самий виклик, але в stdout: явний StdOut. Усталений варіант
    (`WriteLn(X)`) тут не змішуємо: FPC тримає для `StdOut` і для `Output`
    окремі буфери й скидає їх на виході в іншому порядку, тож змішування
    зробило б різницю в порядку рядків, а не в дескрипторі. }
  WriteLn(StdOut, 'explicit-stdout');
  WriteLn(StdOut, N);

  Halt(7);
end.
