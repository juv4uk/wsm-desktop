{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  «Годинник» — мала WASI-програма для картки /bazar.
  Система передає поточний час одним аргументом; програма повертає його
  єдиним рядком stdout. Ніяких власних доступів до файлів чи мережі.
  Той самий файл збирається нативно для самотесту й під wasm32-wasip1.
}
{$mode objfpc}{$H+}
program hodynnyk_clock;

function ValidTime(const S: string): Boolean;
var
  I: LongInt;
begin
  Result := (Length(S) = 8) and (S[3] = ':') and (S[6] = ':');
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not (I in [3, 6]) and not (S[I] in ['0'..'9']) then
      Exit(False);
  Result := (Ord(S[1]) - 48) * 10 + Ord(S[2]) - 48 <= 23;
  Result := Result and ((Ord(S[4]) - 48) * 10 + Ord(S[5]) - 48 <= 59);
  Result := Result and ((Ord(S[7]) - 48) * 10 + Ord(S[8]) - 48 <= 59);
end;

begin
  if ParamCount <> 1 then
    Halt(2);
  if not ValidTime(ParamStr(1)) then
    Halt(3);
  WriteLn(ParamStr(1));
end.
