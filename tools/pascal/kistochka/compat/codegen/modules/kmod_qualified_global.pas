{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{$mode objfpc}{$H-}
{ `unit.Var` у власному модулі: кваліфіковане посилання на глобальну змінну
  того самого модуля. Саме так Кісточка пише `kistochka_codegen.Target :=
  Target;` у SetCodeTarget, і без цього самозбір упирався в ceUnknownName. }
unit kmod_qualified_global;

interface

var
  Total: LongInt;

procedure Bump(Delta: LongInt);

implementation

procedure Bump(Delta: LongInt);
begin
  { Ціль — кваліфікована, джерело — звичайне ім'я: саме така форма потрібна
    самозбору (`kistochka_codegen.Target := Target;`). Читання через
    `unit.Var` у виразі — окрема стіна, тут її свідомо не торкаємось. }
  kmod_qualified_global.Total := Total + Delta;
end;

end.
