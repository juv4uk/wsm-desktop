{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ FPC treats string[N] as a ShortString with N bytes of payload and one
  length byte, even with {$H+}. Assignment truncates to the declared bound. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_bounded_shortstring;

type
  TBounded4 = string[4];
  TBounded8 = string[8];
  TBounded1 = string[1];

var
  S: TBounded4;
  Source: TBounded8;
  T: TBounded1;

procedure CheckOne(const Value: TBounded1);
begin
  if Length(Value) <> 3 then Halt(6);
end;

begin
  if SizeOf(TBounded4) <> 5 then Halt(1);
  if SizeOf(S) <> 5 then Halt(2);
  S := 'abcdef';
  if Length(S) <> 4 then Halt(3);
  if (S[1] <> 'a') or (S[4] <> 'd') then Halt(4);
  WriteLn(S, '|', Length(S), '|', SizeOf(S));

  T := 'xy';
  if Length(T) <> 1 then Halt(5);
  WriteLn(T);

  Source := 'abcdef';
  S := Copy(Source, 2, 6);
  if (Length(S) <> 4) or (S[1] <> 'b') or (S[4] <> 'e') then Halt(7);
  CheckOne('qrs');
end.