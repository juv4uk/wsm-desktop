{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вкладена рутина з тим самим іменем, що й глобальна змінна з іншого
  модуля, затіняє її: CalledRoutine мусить спершу шукати власну рутину
  модуля (FindOwnRoutine), а вже потім дивитися, чи ім'я не глобальне.

  Стіна: ui/src/vy_fat.pas:532 - вкладена `Sector` у FatList, а в
  vy_disk_view.pas глобальна `Sector: TOsSector`; `Sector(B)` у Scan
  відмовляв ceUnknownName, хоч FPC приймає.

  Що перевіряється:

  - вкладена процедура `Sector` у `Outer` кличеться з сусідньої `Caller`;
  - глобальна `Sector` з модуля далі читається й пишеться;
  - усе порівнюється з FPC побайтно (stdout і код виходу). }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_nested_shadows_unit_global;

uses kmod_sector_global;

procedure Outer;
  procedure Sector(N: LongInt);
  begin
    WriteLn(N);
  end;
  procedure Caller;
  begin
    Sector(7);
  end;
begin
  Caller;
end;

begin
  Sector := 42;
  WriteLn(Sector);
  Outer;
end.
