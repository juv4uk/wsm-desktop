{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_system_qualified;

{ Вбудовані, записані через `System.`: `System.Copy(...)`,
  `System.Length(...)`. У FPC `System.Copy` і `Copy` - та сама функція.
  Дзеркало ui/src/vy_fm_fs.pas:345
  `System.Copy(Dst, 1, Length(Src) + 1) = Src + '/'`. }

{$mode fpc}{$H+}{$CODEPAGE UTF8}

var
  S: string;
  Dst: ShortString;

begin
  S := 'hello world';
  if System.Copy(S, 1, 5) <> 'hello' then Halt(1);
  if System.Copy(S, 7, 5) <> 'world' then Halt(2);
  if System.Length(S) <> 11 then Halt(3);
  S := '';
  if System.Length(S) <> 0 then Halt(4);
  S := 'hello world';

  { Copy обмеженого ShortString через System. }
  Dst := 'abc';
  if System.Copy(Dst, 2, 2) <> 'bc' then Halt(5);

  { Той самий вираз, що в vy_fm_fs: порівняння з конкатенацією. }
  if System.Copy(S, 1, 5) = 'hello' then
    WriteLn('ok')
  else
    Halt(6);
end.
