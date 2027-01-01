{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
{ Найглибша ланка ланцюжка uses: її не вживає ні програма, ні жоден модуль,
  крім kmod_transitive_mid. Якщо Кісточка читає лише перший рівень uses,
  цей файл не потрапляє в образ, і MidValue не знаходить LeafValue. }
unit kmod_transitive_leaf;

interface

function LeafValue: LongInt;

implementation

function LeafValue: LongInt;
begin
  LeafValue := 40;
end;

end.
