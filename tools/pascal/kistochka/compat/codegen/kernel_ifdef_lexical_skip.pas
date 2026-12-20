{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}
program kernel_ifdef_lexical_skip;
{$IFDEF WSM_NO_SUCH_SYMBOL_2393}
const
  HiddenSingle: PChar = '{$ENDIF}';
  HiddenEscaped: PChar = 'it''s {$ELSE} and {$IFDEF HIDDEN}';
// {$ENDIF}
{ outer { nested {$ELSE} } still hidden }
(* outer (* nested {$ENDIF} *) still hidden *)
  {$IFDEF WSM_NESTED_MISSING_2393}
  const HiddenNested: LongInt = 1;
  {$ELSE}
  const HiddenNested: LongInt = 2;
  {$ENDIF}
{$ELSE}
const Visible: LongInt = 42;
{$ENDIF}
begin
  if Visible <> 42 then Halt(1);
end.
