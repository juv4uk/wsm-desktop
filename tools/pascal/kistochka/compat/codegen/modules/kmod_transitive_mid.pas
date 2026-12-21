{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
{ Середня ланка: програма вживає цей модуль, а він - kmod_transitive_leaf.
  Два рівні uses поспіль - саме та форма, на якій звіт самозбірки показував
  ceUnknownName замість згенерованого образу. }
unit kmod_transitive_mid;

interface

uses
  kmod_transitive_leaf;

function MidValue: LongInt;

implementation

function MidValue: LongInt;
begin
  MidValue := LeafValue + 1;
end;

end.
