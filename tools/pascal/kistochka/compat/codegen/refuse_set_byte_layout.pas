{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
program refuse_set_byte_layout;

type
  TByteSet = set of Byte;
  TCharSet = set of Char;

var
  Bytes: TByteSet;
  Chars: TCharSet;

begin
  if SizeOf(TByteSet) <> 32 then Halt(1);
  if SizeOf(TCharSet) <> 32 then Halt(2);

  Bytes := [0, 31, 32, 255];
  if not (0 in Bytes) then Halt(3);
  if not (31 in Bytes) then Halt(4);
  if not (32 in Bytes) then Halt(5);
  if not (255 in Bytes) then Halt(6);

  Chars := [#0, #31, #32, #255];
  if not (#0 in Chars) then Halt(7);
  if not (#31 in Chars) then Halt(8);
  if not (#32 in Chars) then Halt(9);
  if not (#255 in Chars) then Halt(10);

  Halt(37);
end.
