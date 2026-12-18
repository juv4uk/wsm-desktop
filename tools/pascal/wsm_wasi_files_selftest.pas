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
  T.Text := 'прив╕т' + #10;
  T.SaveToFile(Root + '/a.txt');
  T.Free;

  WasiFilesInit(F, Root);
  WriteLn('== Таблиця файл╕в WASI ==');

  Fd := WasiFileOpen(F, 'a.txt');
  Check('в╕дкритий дескриптор ма╓ в╕дкритий запис', WasiFileIsOpen(F, Fd));
  Check('в╕дкриття да╓ дескриптор >= 3', Fd >= 3);
  N := WasiFileRead(F, Fd, 100, D);
  Check('прочитано 13 байт', N = 13);
  Check('вм╕ст правильний', D = 'прив╕т' + #10);
  Check('повторне читання - 0', WasiFileRead(F, Fd, 100, D) = 0);
  Check('seek на 0', WasiFileSeek(F, Fd, 0, 0) = 0);
  Check('п╕сля seek чита╓ться знову', WasiFileRead(F, Fd, 100, D) = 13);
  Check('закриття', WasiFileClose(F, Fd) = 0);
  Check('п╕сля закриття - помилка', WasiFileRead(F, Fd, 10, D) < 0);
  Check('закритий дескриптор не ╓ в╕дкритим', not WasiFileIsOpen(F, Fd));

  Check('вих╕д за кор╕нь - в╕дмова',
    WasiFileOpen(F, '../etc/passwd') < 0);
  Check('абсолютний - в╕дмова', WasiFileOpen(F, '/etc/passwd') < 0);
  Check('нема╓ файлу - в╕дмова', WasiFileOpen(F, 'nope.txt') < 0);

  WasiFilesCloseAll(F);

  { не╕н╕ц╕ал╕зована таблиця не ма╓ н╕чого в╕дкривати }
  { Default() обнуля╓ коректно, зокрема керован╕ поля. FillChar тут
    не годиться: в╕н псу╓ посилання на рядок, ╕ пад╕ння сталось би
    при завершенн╕ програми, а не в перев╕рц╕. }
  F := Default(TWasiFiles);
  Check('см╕ття в таблиц╕ - в╕дмова, не пад╕ння',
    WasiFileOpen(F, 'a.txt') < 0);
  Check('читання з╕ см╕ття - в╕дмова',
    WasiFileRead(F, 3, 10, D) < 0);

  { видача теки через хост }
  H := Default(TWasiHost);
  Check('видача наявно╖ теки', WasiHostGrantDir(H, Root));
  Check('кор╕нь встановлено', H.Files.Root = Root);
  Check('видача не-теки - в╕дмова', not WasiHostGrantDir(H, Root + '/nope'));

  { Запис шляху сам по соб╕ не вида╓ файлову capability. }
  H := Default(TWasiHost);
  H.Files.Root := '/tmp/нема-тако╖-теки-xyz';
  Check('не╕снуючий кор╕нь не в╕дкрива╓ path_open',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'path_open') < 0);
  Check('не╕снуючий кор╕нь не в╕дкрива╓ fd_tell',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_tell') < 0);
  H.Files.Root := Root;
  Check('запис наявного кореня без ╕н╕ц╕ал╕зац╕╖ не вида╓ path_open',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'path_open') < 0);
  Check('запис наявного кореня без ╕н╕ц╕ал╕зац╕╖ не вида╓ fd_tell',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_tell') < 0);
  Check('явна видача кореня ╕н╕ц╕ал╕зу╓ capability', WasiHostGrantDir(H, Root));
  Check('╕н╕ц╕ал╕зований кор╕нь визна╓ться capability', WasiFilesHasRoot(H.Files));
  Check('виданий кор╕нь в╕дкрива╓ path_open',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'path_open') >= 0);
  Check('виданий кор╕нь в╕дкрива╓ fd_tell',
    WasiResolve(@H, 'wasi_snapshot_preview1', 'fd_tell') >= 0);
  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
