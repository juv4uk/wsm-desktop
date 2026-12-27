{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест розпізнавання Кісточки як компілятора Bazar і відмов збірки. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program bazar_kistochka_build_selftest;

uses
  SysUtils, bazar_kistochka_build;

var
  Checks, Failures: LongInt;
  Log, ErrorText: string;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if Condition then
    WriteLn('PASS: ', Name)
  else
  begin
    Inc(Failures);
    WriteLn(StdErr, 'FAIL: ', Name);
  end;
end;

begin
  Checks := 0;
  Failures := 0;

  Check('kistochka у шляху - Кісточка',
    IsKistochkaCompiler('/usr/bin/kistochka'));
  Check('голе ім''я kistochka - Кісточка', IsKistochkaCompiler('kistochka'));
  Check('kistochka-dbg - Кісточка',
    IsKistochkaCompiler('/tmp/kistochka-dbg'));
  Check('fpc - не Кісточка', not IsKistochkaCompiler('/usr/bin/fpc'));
  Check('порожній шлях - не Кісточка', not IsKistochkaCompiler(''));

  Check('немає теки джерел - відмова',
    not CompileKistochkaProject('/usr/bin/kistochka', '/nonexistent-bazar-src',
      'hello.pas', GetTempDir, 'hello', Log, ErrorText));
  Check('шлях у імені проєкту - відмова',
    not CompileKistochkaProject('/usr/bin/kistochka', GetTempDir,
      '../hello.pas', GetTempDir, 'hello', Log, ErrorText));
  Check('не .pas проєкт - відмова',
    not CompileKistochkaProject('/usr/bin/kistochka', GetTempDir,
      'hello.txt', GetTempDir, 'hello', Log, ErrorText));

  if Failures > 0 then
  begin
    WriteLn(StdErr, 'bazar-kistochka-build-selftest: FAIL, ', Failures,
      ' of ', Checks);
    Halt(1);
  end;
  WriteLn('bazar-kistochka-build-selftest: PASS, ', Checks, ' checks');
end.
