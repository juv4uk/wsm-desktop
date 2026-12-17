{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ K6: реєстр дисків для вікна «Диски»: межі, помилки, нулі замість чужих байтів. }
program wsm_disk_list_selftest;

{$mode objfpc}{$J-}

uses
  wsm_block, wsm_disk_list;

var
  Checks, Fails: LongInt;
  Calls: LongInt;
  Reply: Boolean = True;

procedure Check(const Name: string; Cond: Boolean);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Fails);
    WriteLn('FAIL ', Name);
  end;
end;

function Reader(Context: PtrUInt; Lba: QWord; var Buffer: TBlockBuffer): Boolean;
begin
  Inc(Calls);
  Buffer[0] := Byte(Context);
  Buffer[1] := Byte(Lba);
  Buffer[511] := $EE;
  Result := Reply;
end;

var
  B: TBlockBuffer;
  Name: TWsmDiskName;
  MaxName, TooLongName: ShortString;
  N: QWord;
  I: LongInt;
begin
  Check('порожній реєстр', (WsmDiskCount = 0) and (not WsmDiskInfo(0, Name, N)));
  FillChar(B, SizeOf(B), $77);
  Check('читання з порожнього: нема диска, нулі', (WsmDiskRead(0, 0, B) = wdrNone) and (B[0] = 0));

  Check('порожня назва відхиляється', not WsmDiskAdd('', 5, @Reader, 0));
  Check('нуль секторів відхиляється', not WsmDiskAdd('A', 0, @Reader, 0));
  Check('без процедури читання відхиляється', not WsmDiskAdd('A', 5, nil, 0));
  Check('нічого з відхиленого не додалось', WsmDiskCount = 0);

  MaxName := '';
  for I := 1 to WSM_DISK_NAME_MAX do
    MaxName := MaxName + 'N';
  Check('назва на межі 63 байти зберігається без обрізання',
    WsmDiskAdd(MaxName, 5, @Reader, 0) and
    WsmDiskInfo(0, Name, N) and
    (Length(Name) = WSM_DISK_NAME_MAX) and (Name = MaxName));
  WsmDiskClear;
  TooLongName := MaxName + 'N';
  Check('назва понад 63 байти відхиляється',
    not WsmDiskAdd(TooLongName, 5, @Reader, 0));
  Check('відхилена назва не потрапляє до реєстру', WsmDiskCount = 0);

  Check('додано диск', WsmDiskAdd('SATA 00:1f.2 порт 2', 5, @Reader, 42));
  Check('інформація', WsmDiskInfo(0, Name, N) and (Name = 'SATA 00:1f.2 порт 2') and (N = 5));
  Check('поза індексами інформації нема', (not WsmDiskInfo(1, Name, N)) and (N = 0) and (Name = '') and
    (not WsmDiskInfo(-1, Name, N)));

  Calls := 0;
  Check('читання проходить із контекстом і LBA',
    (WsmDiskRead(0, 3, B) = wdrOk) and (Calls = 1) and (B[0] = 42) and (B[1] = 3) and (B[511] = $EE));
  Check('сектор за межами не доходить до драйвера',
    (WsmDiskRead(0, 5, B) = wdrRange) and (Calls = 1) and (B[0] = 0) and (B[511] = 0));
  Check('найбільший LBA теж за межами', (WsmDiskRead(0, QWord(-1), B) = wdrRange) and (Calls = 1));
  Check('невірні індекси', (WsmDiskRead(1, 0, B) = wdrNone) and (WsmDiskRead(-1, 0, B) = wdrNone) and
    (Calls = 1));
  Reply := False;
  Check('збій драйвера: код і нулі замість часткових байтів',
    (WsmDiskRead(0, 1, B) = wdrFail) and (B[0] = 0) and (B[511] = 0) and (Calls = 2));
  Reply := True;

  for I := 2 to WSM_DISK_MAX do
    Check('додано диск ' + Chr(Ord('0') + I), WsmDiskAdd('D', 1, @Reader, I));
  Check('реєстр повний', (WsmDiskCount = WSM_DISK_MAX) and (not WsmDiskAdd('X', 1, @Reader, 0)));
  Check('останній диск читається', WsmDiskRead(WSM_DISK_MAX - 1, 0, B) = wdrOk);

  WsmDiskClear;
  Check('очищення', (WsmDiskCount = 0) and (WsmDiskRead(0, 0, B) = wdrNone));

  if Fails = 0 then
  begin
    WriteLn('checks=', Checks, ' failures=0');
    WriteLn('WSM_DISK_LIST_SELFTEST_OK');
  end
  else
  begin
    WriteLn('checks=', Checks, ' failures=', Fails);
    Halt(1);
  end;
end.
