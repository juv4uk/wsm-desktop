{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program wsm_wasi_sandbox_selftest;
{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}
uses SysUtils, BaseUnix, wsm_wasi_sandbox, cwstring;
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
  WriteLn('== Пісочниця шляхів ==');

  Check('звичайний файл', ResolveInRoot(Root, 'a.txt', R, W) and
    (R = Root + '/a.txt'));
  Check('вкладений', ResolveInRoot(Root, 'sub/b.txt', R, W) and
    (R = Root + '/sub/b.txt'));
  Check('крапка ігнорується', ResolveInRoot(Root, './a.txt', R, W) and
    (R = Root + '/a.txt'));

  Check('абсолютний - відмова', not ResolveInRoot(Root, '/etc/passwd', R, W)
    and (W = sbAbsolute));
  Check('.. - відмова', not ResolveInRoot(Root, '../x', R, W) and
    (W = sbDotDot));
  Check('.. всередині - теж відмова',
    not ResolveInRoot(Root, 'sub/../../x', R, W) and (W = sbDotDot));
  Check('порожній - відмова', not ResolveInRoot(Root, '', R, W) and
    (W = sbEmptyPath));
  Check('корінь не тека', not ResolveInRoot('/tmp/nonexistent-xyz', 'a', R, W)
    and (W = sbRootMissing));

  { Літера диска. На Linux такого шляху не існує, але пісочниця мусить
    відмовити ще до будь-якої роботи з диском: інакше на іншій системі
    той самий запит став би абсолютним. Реалізація це вже робить -
    тесту не було. }
  Check('літера диска - відмова',
    not ResolveInRoot(Root, 'C:\Windows\system32', R, W) and
    (W = sbAbsolute));

  { посилання назовні - відмова }
  fpSymlink('/etc/passwd', PChar(Root + '/link'));
  Check('символьне посилання - відмова',
    not ResolveInRoot(Root, 'link', R, W) and (W = sbSymlink));

  { Посилання ВСЕРЕДИНІ шляху. Перевірка кінцевого компонента його не
    ловить: "sub/link/x" не закінчується на посилання. Реалізація
    перевіряє кожен накопичений префікс - цього теж не було. }
  fpSymlink('/etc', PChar(Root + '/sub/link'));
  Check('посилання всередині шляху - відмова',
    not ResolveInRoot(Root, 'sub/link/passwd', R, W) and
    (W = sbSymlink));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
