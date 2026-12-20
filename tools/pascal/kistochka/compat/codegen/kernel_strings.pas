{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Рядкові літерали як PAnsiChar: пул з кінцевим нулем, склеювання, #N, '' всередині. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_strings;
var
  Buf: array[0..63] of Byte;
  N: LongInt;
  Reason: PAnsiChar;

function Len(S: PAnsiChar): LongInt;
begin
  Result := 0;
  while S^ <> #0 do
  begin
    Inc(Result);
    Inc(S);
  end;
end;

procedure Put(S: PAnsiChar);
begin
  while S^ <> #0 do
  begin
    Buf[N] := Ord(S^);
    Inc(N);
    Inc(S);
  end;
end;

function Pick(Flag: Boolean): PAnsiChar;
begin
  if Flag then
    Result := 'yes'
  else
    Result := 'no';
end;

begin
  N := 0;
  Put('ab');
  Put(#10);
  Put('it''s');
  Put('x'#9'y');
  Put(Pick(True));
  Put(Pick(False));
  Put('');
  if N <> 15 then Halt(1);
  if (Buf[0] <> 97) or (Buf[2] <> 10) or (Buf[5] <> 39) then Halt(2);
  if (Buf[8] <> 9) or (Buf[11] <> 101) or (Buf[14] <> 111) then Halt(3);
  if Len('hello') <> 5 then Halt(4);
  if Len('') <> 0 then Halt(5);
  Reason := nil;
  if Reason <> nil then Halt(6);
  Reason := 'boom';
  if (Reason = nil) or (Len(Reason) <> 4) then Halt(7);
  Halt(N + 27);
end.
