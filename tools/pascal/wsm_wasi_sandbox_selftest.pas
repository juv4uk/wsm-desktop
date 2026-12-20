{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program wsm_wasi_sandbox_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
uses SysUtils, BaseUnix, wsm_wasi_sandbox;
var Fails, Checks: LongInt; R, Why: string; W: TSandboxResult; Root: string;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

begin
  Fails := 0; Checks := 0;
  Root := '/tmp/wsm-sandbox-test';
  ForceDirectories(Root + '/sub');
  WriteLn('== П╕сочниця шлях╕в ==');

  Check('звичайний файл', ResolveInRoot(Root, 'a.txt', R, W) and
    (R = Root + '/a.txt'));
  Check('вкладений', ResolveInRoot(Root, 'sub/b.txt', R, W) and
    (R = Root + '/sub/b.txt'));
  Check('крапка ╕гнору╓ться', ResolveInRoot(Root, './a.txt', R, W) and
    (R = Root + '/a.txt'));

  Check('абсолютний - в╕дмова', not ResolveInRoot(Root, '/etc/passwd', R, W)
    and (W = sbAbsolute));
  Check('.. - в╕дмова', not ResolveInRoot(Root, '../x', R, W) and
    (W = sbDotDot));
  Check('.. всередин╕ - теж в╕дмова',
    not ResolveInRoot(Root, 'sub/../../x', R, W) and (W = sbDotDot));
  Check('порожн╕й - в╕дмова', not ResolveInRoot(Root, '', R, W) and
    (W = sbEmptyPath));
  Check('кор╕нь не тека', not ResolveInRoot('/tmp/nonexistent-xyz', 'a', R, W)
    and (W = sbRootMissing));

  { Л╕тера диска. На Linux такого шляху не ╕сну╓, але п╕сочниця мусить
    в╕дмовити ще до будь-яко╖ роботи з диском: ╕накше на ╕нш╕й систем╕
    той самий запит став би абсолютним. Реал╕зац╕я це вже робить -
    тесту не було. }
  Check('л╕тера диска - в╕дмова',
    not ResolveInRoot(Root, 'C:\Windows\system32', R, W) and
    (W = sbAbsolute));

  { посилання назовн╕ - в╕дмова }
  fpSymlink('/etc/passwd', PChar(Root + '/link'));
  Check('символьне посилання - в╕дмова',
    not ResolveInRoot(Root, 'link', R, W) and (W = sbSymlink));

  { Посилання ВСЕРЕДИН╤ шляху. Перев╕рка к╕нцевого компонента його не
    ловить: "sub/link/x" не зак╕нчу╓ться на посилання. Реал╕зац╕я
    перев╕ря╓ кожен накопичений преф╕кс - цього теж не було. }
  fpSymlink('/etc', PChar(Root + '/sub/link'));
  Check('посилання всередин╕ шляху - в╕дмова',
    not ResolveInRoot(Root, 'sub/link/passwd', R, W) and
    (W = sbSymlink));

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
