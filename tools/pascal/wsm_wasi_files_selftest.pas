{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program wsm_wasi_files_selftest;
{$mode objfpc}{$H+}
uses SysUtils, Classes, vy_wasi, wsm_wasi_files;
var F: TWasiFiles; H: TWasiHost; Fails, Checks: LongInt; Fd, N: LongInt;
    D: AnsiString; Root: string; T: TStringList;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

begin
  Fails := 0; Checks := 0;
  Root := '/tmp/wsm-files-test';
  ForceDirectories(Root);
  T := TStringList.Create;
  T.Text := 'привіт' + #10;
  T.SaveToFile(Root + '/a.txt');
  T.Free;

  WasiFilesInit(F, Root);
  WriteLn('== Таблиця файлів WASI ==');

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
