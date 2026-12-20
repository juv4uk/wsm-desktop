{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Модуль із глобальною змінною, яку видно і з нього самого, і ззовні. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
unit kmod_qualified;

interface

var
  Base: LongInt;

procedure SetBase(V: LongInt);
function GetBase: LongInt;

implementation

{ Явно названий власний модуль - саме так `kistochka_codegen` присвоює
  свою `Target`: `kistochka_codegen.Target := Target`. }
procedure SetBase(V: LongInt);
begin
  kmod_qualified.Base := V;
end;

function GetBase: LongInt;
begin
  GetBase := kmod_qualified.Base + 1;
end;

end.
