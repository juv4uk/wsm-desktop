{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program wsm_wasi_files_selftest;
{$mode objfpc}{$H+}
uses SysUtils, Classes, vy_wasi, wsm_wasi_files;
const
  Koi8UPrivit: array[0..5] of Byte =
    ($F0, $D2, $C9, $D7, $A6, $D4);
var
  F: TWasiFiles;
  H: TWasiHost;
  Fails, Checks: LongInt;
  Fd, N: LongInt;
  D: RawByteString;
  Root: string;
  T: TStringList;
  RawFile: TFileStream;
  AllBytes: array[0..255] of Byte;
  I: LongInt;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

function SameBytes(const Value: AnsiString;
  const Expected: array of Byte): Boolean;
var
  J: LongInt;
begin
  Result := Length(Value) = Length(Expected);
  if not Result then Exit;
  for J := 0 to High(Expected) do
    if Ord(Value[J + 1]) <> Expected[J] then
      Exit(False);
  Result := True;
end;

begin
  Fails := 0;
  Checks := 0;
  Root := '/tmp/wsm-files-test';
  ForceDirectories(Root);
  T := TStringList.Create;
  T.Text := 'привіт' + #10;
  T.SaveToFile(Root + '/a.txt');
  T.Free;

  { Пишемо сирі байти через потік, не через текстовий writer. }
  for I := 0 to High(AllBytes) do
    AllBytes[I] := I;
  RawFile := TFileStream.Create(Root + '/all-bytes.bin', fmCreate);
  try
    RawFile.WriteBuffer(AllBytes[0], SizeOf(AllBytes));
  finally
    RawFile.Free;
  end;

  RawFile := TFileStream.Create(Root + '/koi8u-privit.bin', fmCreate);
  try
    RawFile.WriteBuffer(Koi8UPrivit[0], SizeOf(Koi8UPrivit));
  finally
    RawFile.Free;
  end;

  WasiFilesInit(F, Root);
  WriteLn('== Таблиця файлів WASI ==');

  { Файловий API має повертати байти як є, включно з NUL та $FF. }
  Fd := WasiFileOpen(F, 'all-bytes.bin');
  Check('KOI8-U byte stream відкривається', Fd >= 3);
  N := WasiFileRead(F, Fd, SizeOf(AllBytes), D);
  Check('зчитано всі 256 значень байта', N = SizeOf(AllBytes));
  Check('усі 256 байтів збережені без змін', SameBytes(D, AllBytes));
  Check('байтовий файл закривається', WasiFileClose(F, Fd) = 0);

  { Контрольний вектор KOI8-U для слова «Привіт»: F0 D2 C9 D7 A6 D4. }
  Fd := WasiFileOpen(F, 'koi8u-privit.bin');
  Check('контрольний KOI8-U файл відкривається', Fd >= 3);
  N := WasiFileRead(F, Fd, SizeOf(Koi8UPrivit), D);
  Check('контрольний KOI8-U вектор прочитано повністю',
    N = SizeOf(Koi8UPrivit));
  Check('KOI8-U байти «Привіт» не перекодовано',
    SameBytes(D, Koi8UPrivit));
  Check('контрольний файл закривається', WasiFileClose(F, Fd) = 0);

  Fd := WasiFileOpen(F, 'a.txt');
  Check('відкритий дескриптор має відкритий запис', WasiFileIsOpen(F, Fd));
  Check('відкриття дає дескриптор >= 3', Fd >= 3);
  N := WasiFileRead(F, Fd, 100, D);
  Check('прочитано 13 байт', N = 13);
  Check('вміст правильний', D = 'привіт' + #10);
  Check('повторне читання — 0', WasiFileRead(F, Fd, 100, D) = 0);
  Check('seek на 0', WasiFileSeek(F, Fd, 0, 0) = 0);
  Check('після seek читається знову', WasiFileRead(F, Fd, 100, D) = 13);
  Check('закриття', WasiFileClose(F, Fd) = 0);
  Check('після закриття — помилка', WasiFileRead(F, Fd, 10, D) < 0);
  Check('закритий дескриптор не є відкритим', not WasiFileIsOpen(F, Fd));

  Check('вихід за корінь — відмова',
    WasiFileOpen(F, '../etc/passwd') < 0);
  Check('абсолютний — відмова', WasiFileOpen(F, '/etc/passwd') < 0);
  Check('немає файлу — відмова', WasiFileOpen(F, 'nope.txt') < 0);

  WasiFilesCloseAll(F);

  { неініціалізована таблиця не має нічого відкривати }
  { Default() обнуляє коректно, зокрема керовані поля. FillChar тут
    не годиться: він псує посилання на рядок, і падіння сталось би
    при завершенні програми, а не в перевірці. }
  F := Default(TWasiFiles);
  Check('сміття в таблиці — відмова, не падіння',
    WasiFileOpen(F, 'a.txt') < 0);
  Check('читання зі сміття — відмова',
    WasiFileRead(F, 3, 10, D) < 0);

  { видача теки через хост }
  H := Default(TWasiHost);
  Check('видача наявної теки', WasiHostGrantDir(H, Root));
  Check('корінь встановлено', H.Files.Root = Root);
  Check('видача не-теки — відмова', not WasiHostGrantDir(H, Root + '/nope'));

  { Запис шляху сам по собі не видає файлову capability. }
  H := Default(TWasiHost);
  H.Files.Root := '/tmp/нема-такої-теки-xyz';
  Check('неіснуючий корінь не відкриває path_open',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'path_open') < 0);
  Check('неіснуючий корінь не відкриває fd_tell',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_tell') < 0);
  H.Files.Root := Root;
  Check('запис наявного кореня без ініціалізації не видає path_open',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'path_open') < 0);
  Check('запис наявного кореня без ініціалізації не видає fd_tell',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_tell') < 0);
  Check('явна видача кореня ініціалізує capability', WasiHostGrantDir(H, Root));
  Check('ініціалізований корінь визнається capability', WasiFilesHasRoot(H.Files));
  Check('виданий корінь відкриває path_open',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'path_open') >= 0);
  Check('виданий корінь відкриває fd_tell',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_tell') >= 0);
  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
