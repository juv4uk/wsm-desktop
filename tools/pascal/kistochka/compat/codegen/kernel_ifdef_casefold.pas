{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$MoDe ObJfPc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$h-}
program kernel_ifdef_casefold;
{$ifdef unix}
const UnixValue: LongInt = 1;
{$ELSE}
const UnixValue: LongInt = 2;
{$endif}
{$IfDeF cPuX86_64}
const CpuValue: LongInt = 3;
{$ENDIF}
{$IFDEF uNiX   }
const SpaceValue: LongInt = 4;
{$ENDIF}
{$IFNDEF cPu64}
const NegatedValue: LongInt = 5;
{$ELSE}
const NegatedValue: LongInt = 6;
{$ENDIF}
begin
  if UnixValue <> 1 then Halt(1);
  if CpuValue <> 3 then Halt(2);
  if SpaceValue <> 4 then Halt(3);
  if NegatedValue <> 6 then Halt(4);
end.
