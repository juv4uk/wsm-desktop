{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ GetMem першим аргументом вимага╓ зм╕нну-вказ╕вник. Ц╕ле тут - помилка
  тип╕в, а не мовчазний запис адреси в LongInt: К╕сточка в╕дмовля╓, ELF не
  створю╓ться. }
{$mode objfpc}{$H-}
program refuse_getmem_not_pointer;

var
  Count: LongInt;

begin
  GetMem(Count, 8);
  Halt(0);
end.
