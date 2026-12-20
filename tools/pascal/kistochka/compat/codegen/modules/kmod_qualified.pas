{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Модуль ╕з глобальною зм╕нною, яку видно ╕ з нього самого, ╕ ззовн╕. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
unit kmod_qualified;

interface

var
  Base: LongInt;

procedure SetBase(V: LongInt);
function GetBase: LongInt;

implementation

{ Явно названий власний модуль - саме так `kistochka_codegen` присвою╓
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
