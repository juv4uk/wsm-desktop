{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
{ Замикання uses глибше за один рівень: програма -> kmod_transitive_mid ->
  kmod_transitive_leaf. Образ збирається лише тоді, коли Кісточка довантажує
  залежності рекурсивно, як драйвер у LoadModule. Код виходу - те саме число,
  що дає FPC: 41 - 30 = 11. }
program kernel_uses_transitive;

uses
  kmod_transitive_mid;

begin
  Halt(MidValue - 30);
end.
