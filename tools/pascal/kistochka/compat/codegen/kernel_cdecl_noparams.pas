{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ cdecl без параметрів: у System V ABI результат повертається в rax,
  і власна конвенція Кісточки робить те саме. Перевіряємо, що виклик
  такої підпрограми дає той самий код виходу, що FPC. }
program kernel_cdecl_noparams;

{$mode objfpc}{$H-}

var
  Calls: LongInt;

procedure Bump; cdecl;
begin
  Inc(Calls);
end;

begin
  Calls := 0;
  Bump;
  Bump;
  Bump;
  if Calls <> 3 then
    Halt(1);
  Halt(37);
end.
