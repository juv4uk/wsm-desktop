{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Фікстура: нетипізований `File` і блокове введення-виведення.
  Звіряється з FPC кодом виходу: open(2)/read(2)/write(2)/close(2) у
  Кісточці мусять поводитися так само, як RTL FPC. Робочий файл лежить у
  /tmp, щоб прогін не смітив у дереві; Rewrite його щоразу обрізає.
  {$I-} вимикає перевірку введення-виведення у FPC — інакше невдалий
  Reset завершує програму помилкою часу виконання, і IOResult не
  порівняти. }
program KernelFileIo;

{$I-}

var
  F: File;
  Name: PChar;
  Buf: array[0..7] of Byte;
  Got, Made, Size, I, Sum: LongInt;
begin
  { Розмір запису мусить збігатися з FPC: інакше змінні File у структурі
    програми займають інше місце. }
  if SizeOf(File) <> 624 then
    Halt(11);

  for I := 0 to 7 do
    Buf[I] := I * 3 + 1;

  Assign(F, '/tmp/kistochka-file-io-fixture.dat');
  Rewrite(F, 1);
  if IOResult <> 0 then
    Halt(12);
  BlockWrite(F, Buf[0], 8, Made);
  if IOResult <> 0 then
    Halt(13);
  Close(F);
  if IOResult <> 0 then
    Halt(14);
  if Made <> 8 then
    Halt(15);

  { Читання назад: ім'я — змінна PChar, розмір запису — 2. }
  Name := '/tmp/kistochka-file-io-fixture.dat';
  Assign(F, Name);
  Reset(F, 2);
  if IOResult <> 0 then
    Halt(16);
  Size := FileSize(F);
  if Size <> 4 then
    Halt(17);
  BlockRead(F, Buf[0], 4, Got);
  if IOResult <> 0 then
    Halt(18);
  Close(F);
  if Got <> 4 then
    Halt(19);

  { 1+4+7+10+13+16+19+22 = 92: байти дійшли без перестановок. }
  Sum := 0;
  for I := 0 to 7 do
    Sum := Sum + Buf[I];
  if Sum <> 92 then
    Halt(20);

  { Неповний останній запис: 3 байти по 2 — це один запис і половина. }
  Assign(F, '/tmp/kistochka-file-io-fixture.dat');
  Rewrite(F, 1);
  BlockWrite(F, Buf[0], 3, Made);
  Close(F);
  Assign(F, '/tmp/kistochka-file-io-fixture.dat');
  Reset(F, 2);
  BlockRead(F, Buf[0], 4, Got);
  Close(F);
  if Got <> 1 then
    Halt(21);

  { Файла немає — IOResult 2, як у FPC. }
  Assign(F, '/tmp/kistochka-file-io-absent.dat');
  Reset(F, 1);
  if IOResult <> 2 then
    Halt(22);

  { Закриття й читання невідкритого файла — 103, а не помилка read(2). }
  Assign(F, '/tmp/kistochka-file-io-fixture.dat');
  Close(F);
  if IOResult <> 103 then
    Halt(23);
  Got := 9;
  Assign(F, '/tmp/kistochka-file-io-fixture.dat');
  BlockRead(F, Buf[0], 1, Got);
  if Got <> 0 then
    Halt(24);
  if IOResult <> 103 then
    Halt(25);

  Halt(0);
end.
