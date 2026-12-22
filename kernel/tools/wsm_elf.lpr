{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Те, що збірці ядра потрібно від od, nm та objcopy, своїми засобами (ELF64 LE):

    wsm_elf inc ФАЙЛ ВИХІД          байти файла як '$aa, $bb, ...' для {$I}
    wsm_elf section ELF НАЗВА ВИХІД вміст секції
    wsm_elf defines ELF СИМВОЛ      чи є глобальний символ коду (як nm ' T ')
    wsm_elf undefined ELF           перелік невизначених символів; код 1, якщо є
}
program wsm_elf;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes;

const
  ShtSymtab = 2;
  ShfExec = 4;

type
  TSection = record
    Name, Kind: LongWord;
    Flags, Offset, Size: QWord;
    Link: LongWord;
    EntSize: QWord;
  end;

var
  Data: TBytes;
  Sections: array of TSection;
  NamesAt: QWord;

procedure Fail(const What: string);
begin
  WriteLn(StdErr, 'wsm_elf: ', What);
  Halt(2);
end;

procedure Need(At, Count: QWord);
begin
  if (At > QWord(Length(Data))) or (Count > QWord(Length(Data)) - At) then
    Fail('файл обірваний або пошкоджений');
end;

function U(At: QWord; Bytes: Integer): QWord;
var
  I: Integer;
begin
  Need(At, Bytes);
  Result := 0;
  for I := Bytes - 1 downto 0 do
    Result := (Result shl 8) or Data[At + I];
end;

function Text(At: QWord): string;
var
  S: AnsiString;
begin
  S := '';
  Need(At, 1);
  while Data[At] <> 0 do
  begin
    S := S + AnsiChar(Data[At]);
    Inc(At);
    Need(At, 1);
  end;
  Result := string(S);
end;

procedure Load(const Path: string);
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Data, F.Size);
    if Length(Data) > 0 then
      F.ReadBuffer(Data[0], Length(Data));
  finally
    F.Free;
  end;
end;

procedure LoadElf(const Path: string);
var
  Table, Entry, Count, I, At: QWord;
begin
  Load(Path);
  if (U(0, 4) <> $464C457F) or (U(4, 1) <> 2) or (U(5, 1) <> 1) then
    Fail('не ELF64 little-endian: ' + Path);
  Table := U($28, 8);
  Entry := U($3A, 2);
  Count := U($3C, 2);
  if (Entry < 64) or (Count = 0) then
    Fail('немає таблиці секцій');
  SetLength(Sections, Count);
  for I := 0 to Count - 1 do
  begin
    At := Table + I * Entry;
    Sections[I].Name := U(At, 4);
    Sections[I].Kind := U(At + 4, 4);
    Sections[I].Flags := U(At + 8, 8);
    Sections[I].Offset := U(At + 24, 8);
    Sections[I].Size := U(At + 32, 8);
    Sections[I].Link := U(At + 40, 4);
    Sections[I].EntSize := U(At + 56, 8);
  end;
  I := U($3E, 2);
  if I >= Count then
    Fail('немає назв секцій');
  NamesAt := Sections[I].Offset;
end;

procedure WriteBytes(const Path: string; At, Count: QWord);
var
  F: TFileStream;
begin
  Need(At, Count);
  F := TFileStream.Create(Path, fmCreate);
  try
    if Count > 0 then
      F.WriteBuffer(Data[At], Count);
  finally
    F.Free;
  end;
end;

procedure CmdInc(const Path, Target: string);
var
  I: Integer;
  S: AnsiString;
  F: TFileStream;
begin
  Load(Path);
  S := '';
  for I := 0 to High(Data) do
  begin
    if I > 0 then
      S := S + ', ';
    S := S + '$' + AnsiString(LowerCase(IntToHex(Data[I], 2)));
  end;
  F := TFileStream.Create(Target, fmCreate);
  try
    if S <> '' then
      F.WriteBuffer(S[1], Length(S));
  finally
    F.Free;
  end;
end;

procedure CmdSection(const Name, Target: string);
var
  I: Integer;
begin
  for I := 0 to High(Sections) do
    if Text(NamesAt + Sections[I].Name) = Name then
    begin
      WriteBytes(Target, Sections[I].Offset, Sections[I].Size);
      Exit;
    end;
  Fail('немає секції ' + Name);
end;

{ Defines <> '': чи визначає глобальний символ коду. Інакше друкує невизначені.
  Повертає True, якщо знайдено. }
function Scan(const Defines: string): Boolean;
var
  I: Integer;
  N, At, Strings, Count: QWord;
  Bind, Index: LongWord;
  Name: string;
  Tables: Integer;
begin
  Result := False;
  Tables := 0;
  for I := 0 to High(Sections) do
  begin
    if Sections[I].Kind <> ShtSymtab then
      Continue;
    Inc(Tables);
    if (Sections[I].EntSize < 24) or (Sections[I].Link > LongWord(High(Sections))) then
      Fail('пошкоджена таблиця символів');
    Strings := Sections[Sections[I].Link].Offset;
    Count := Sections[I].Size div Sections[I].EntSize;
    N := 1;
    while N < Count do
    begin
      At := Sections[I].Offset + N * Sections[I].EntSize;
      Name := Text(Strings + U(At, 4));
      Bind := U(At + 4, 1) shr 4;
      Index := U(At + 6, 2);
      if Defines = '' then
      begin
        if (Index = 0) and (Name <> '') then
        begin
          WriteLn(Name);
          Result := True;
        end;
      end
      else if (Name = Defines) and (Bind = 1) and (Index > 0) and
        (Index <= LongWord(High(Sections))) and
        ((Sections[Index].Flags and ShfExec) <> 0) then
        Result := True;
      Inc(N);
    end;
  end;
  if Tables = 0 then
    Fail('немає таблиці символів');
end;

begin
  if (ParamStr(1) = 'inc') and (ParamCount = 3) then
    CmdInc(ParamStr(2), ParamStr(3))
  else if (ParamStr(1) = 'section') and (ParamCount = 4) then
  begin
    LoadElf(ParamStr(2));
    CmdSection(ParamStr(3), ParamStr(4));
  end
  else if (ParamStr(1) = 'defines') and (ParamCount = 3) then
  begin
    LoadElf(ParamStr(2));
    if not Scan(ParamStr(3)) then
      Halt(1);
  end
  else if (ParamStr(1) = 'undefined') and (ParamCount = 2) then
  begin
    LoadElf(ParamStr(2));
    if Scan('') then
      Halt(1);
  end
  else
    Fail('використання: wsm_elf inc|section|defines|undefined ...');
end.
