{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест розбору SMBIOS на підставних таблицях, зокрема зіпсованих.

  З аргументом-файлом додатково розбирає зняту таблицю (байти без заголовка) і друкує,
  що в ній знайдено: так розбір звіряють зі справжньою машиною. }
program wsm_smbios_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}
{$R+}{$Q+}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, wsm_smbios;

var
  Checks, Failures: LongInt;
  Table: array of Byte;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

procedure Eq(const Name, Got, Want: string);
begin
  Check(Name + ': [' + Got + '] <> [' + Want + ']', Got = Want);
end;

procedure Append(B: Byte);
begin
  SetLength(Table, Length(Table) + 1);
  Table[High(Table)] := B;
end;

{ Структура: тип, форматована частина з зсуву 4 (байти), рядки. }
procedure Add(Kind: Byte; const Body: array of Byte; const Strings: array of string);
var
  I, K: LongInt;
begin
  Append(Kind);
  Append(4 + Length(Body));
  Append(0);
  Append(0);
  for I := 0 to High(Body) do
    Append(Body[I]);
  for I := 0 to High(Strings) do
  begin
    for K := 1 to Length(Strings[I]) do
      Append(Ord(Strings[I][K]));
    Append(0);
  end;
  if Length(Strings) = 0 then
    Append(0);
  Append(0);
end;

{ Модуль пам'яті (тип 17) довжиною $22: поля за зсувами специфікації. }
procedure AddModule(Size, ExtendedSize, Speed, Configured: LongWord; Kind: Byte;
  const Strings: array of string);
var
  B: array[0..$22 - 5] of Byte;

  procedure Put(Offset, Count: LongInt; Value: LongWord);
  var
    I: LongInt;
  begin
    for I := 0 to Count - 1 do
      B[Offset - 4 + I] := Byte(Value shr (8 * I));
  end;

begin
  FillChar(B, SizeOf(B), 0);
  Put($0C, 2, Size);
  Put($10, 1, 1);                 { гніздо }
  Put($12, 1, Kind);
  Put($15, 2, Speed);
  Put($17, 1, 2);                 { виробник }
  Put($18, 1, 3);                 { серійний номер: не читається }
  Put($1A, 1, 4);                 { модель }
  Put($1C, 4, ExtendedSize);
  Put($20, 2, Configured);
  Add(17, B, Strings);
end;

procedure Parse(var Info: TWsmSmbios);
begin
  WsmSmbiosParse(@Table[0], Length(Table), Info);
end;

procedure Sum(var E: array of Byte; Size, At: LongInt);
var
  I: LongInt;
  S: Byte;
begin
  E[At] := 0;
  S := 0;
  for I := 0 to Size - 1 do
    S := Byte(S + E[I]);
  E[At] := Byte(256 - S);
end;

procedure EntryTests;
var
  E: array[0..31] of Byte;
  Addr: QWord;
  Len: LongWord;

  procedure Text(At: LongInt; const S: string);
  var
    I: LongInt;
  begin
    for I := 1 to Length(S) do
      E[At + I - 1] := Ord(S[I]);
  end;

begin
  FillChar(E, SizeOf(E), 0);
  Text(0, '_SM3_');
  E[$06] := $18;
  E[$0D] := $10;                  { довжина $1000 }
  E[$10] := $00;
  E[$11] := $50;
  E[$13] := $7F;                  { адреса $7F005000 }
  Sum(E, $18, $05);
  Check('sm3 accepted', WsmSmbiosEntry(@E[0], 32, Addr, Len));
  Check('sm3 address', Addr = $7F005000);
  Check('sm3 length', Len = $1000);
  E[$0D] := $20;
  Check('sm3 bad checksum', not WsmSmbiosEntry(@E[0], 32, Addr, Len));
  Check('short buffer', not WsmSmbiosEntry(@E[0], 16, Addr, Len));

  FillChar(E, SizeOf(E), 0);
  Text(0, '_SM_');
  E[$05] := $1F;
  Text($10, '_DMI_');
  E[$16] := $34;
  E[$17] := $02;                  { довжина $234 }
  E[$19] := $90;
  E[$1A] := $EF;                  { адреса $00EF9000 }
  Sum(E, $1F, $04);
  Check('sm2 accepted', WsmSmbiosEntry(@E[0], 32, Addr, Len));
  Check('sm2 address', Addr = $00EF9000);
  Check('sm2 length', Len = $234);
  E[0] := Ord('X');
  Check('foreign anchor', not WsmSmbiosEntry(@E[0], 32, Addr, Len));
end;

procedure Dump(const Path: string);
var
  F: File;
  Data: array of Byte;
  Info: TWsmSmbios;
  I: LongInt;
begin
  Assign(F, Path);
  Reset(F, 1);
  SetLength(Data, FileSize(F));
  BlockRead(F, Data[0], Length(Data));
  Close(F);
  WsmSmbiosParse(@Data[0], Length(Data), Info);
  WriteLn('bios=', Info.BiosVendor, ' | ', Info.BiosVersion, ' | ', Info.BiosDate);
  WriteLn('system=', Info.SystemMaker, ' | ', Info.SystemProduct);
  WriteLn('board=', Info.BoardMaker, ' | ', Info.BoardProduct);
  WriteLn('slots=', Info.Slots, ' modules=', Info.ModuleCount);
  for I := 0 to Info.ModuleCount - 1 do
    WriteLn('module=', Info.Modules[I].Slot, ' | ', Info.Modules[I].SizeMiB, ' MiB | ',
      WsmSmbiosMemoryKind(Info.Modules[I].Kind), ' | ',
      Info.Modules[I].SpeedMT, ' MT/s | ', Info.Modules[I].Maker, ' | ', Info.Modules[I].Part);
end;

var
  Info: TWsmSmbios;
  Full: LongInt;
  I, Cut: LongInt;
begin
  Table := nil;
  { BIOS: виробник 1, версія 2, дата 3 }
  Add(0, [1, 2, 0, 0, 3], ['American Megatrends Inc.', 'F21', '03/09/2018']);
  Add(1, [1, 2, 0, 3], ['Gigabyte Technology Co., Ltd.', 'To be filled by O.E.M.', 'SERIAL-SYS']);
  Add(2, [1, 2, 0, 3], ['Gigabyte Technology Co., Ltd.', '  H170-Gaming   3 ', 'SERIAL-BOARD']);
  Add(2, [1, 2], ['Riser', 'Second board']);
  AddModule(8192, 0, 2133, 2400, $1A, ['DIMM_A1', 'Kingston', 'SERIAL-DIMM', 'KHX2400C15/8G']);
  AddModule(0, 0, 0, 0, 2, ['DIMM_A2']);
  AddModule($7FFF, 65536, 4800, 0, $22, ['DIMM_B1', 'Samsung', 'S', 'M321']);
  AddModule($8000 or 4096, 0, $FFFF, 0, $99, ['DIMM_B2']);
  Add(127, [], []);
  { Після кінця таблиці прошивка може лишити сміття. }
  Add(0, [1, 1, 0, 0, 1], ['garbage']);
  Parse(Info);
  Eq('bios vendor', Info.BiosVendor, 'American Megatrends Inc.');
  Eq('bios version', Info.BiosVersion, 'F21');
  Eq('bios date', Info.BiosDate, '03/09/2018');
  Eq('system maker', Info.SystemMaker, 'Gigabyte Technology Co., Ltd.');
  Eq('placeholder dropped', Info.SystemProduct, '');
  Eq('board', Info.BoardProduct, 'H170-Gaming 3');
  Check('slots', Info.Slots = 4);
  Check('modules', Info.ModuleCount = 3);
  Eq('slot name', Info.Modules[0].Slot, 'DIMM_A1');
  Eq('module maker', Info.Modules[0].Maker, 'Kingston');
  Eq('module part', Info.Modules[0].Part, 'KHX2400C15/8G');
  Check('size', Info.Modules[0].SizeMiB = 8192);
  Check('configured speed wins', Info.Modules[0].SpeedMT = 2400);
  Eq('ddr4', WsmSmbiosMemoryKind(Info.Modules[0].Kind), 'DDR4');
  Check('extended size', Info.Modules[1].SizeMiB = 65536);
  Check('rated speed when not configured', Info.Modules[1].SpeedMT = 4800);
  Check('size in KiB', Info.Modules[2].SizeMiB = 4);
  Check('unknown speed', Info.Modules[2].SpeedMT = 0);
  Eq('unknown kind', WsmSmbiosMemoryKind(Info.Modules[2].Kind), '');
  Eq('missing strings are empty', Info.Modules[2].Maker + Info.Modules[2].Part, '');

  { Обрізана на будь-якому байті таблиця не читає за межу (перевірки діапазону ввімкнено,
    а буфер рівно такої довжини). }
  Full := Length(Table);
  for Cut := 1 to Full do
  begin
    SetLength(Table, Cut);
    Parse(Info);
  end;
  Check('truncated tables survive', True);

  { Довжина структури менша за заголовок: розбір зупиняється, а не крутиться на місці. }
  Table := nil;
  Add(2, [1, 2], ['Maker', 'Good']);
  I := Length(Table);
  Add(2, [], []);
  Table[I + 1] := 0;
  Parse(Info);
  Eq('broken length keeps earlier data', Info.BoardProduct, 'Good');

  { Номер рядка поза набором і рядок без кінця. }
  Table := nil;
  Add(2, [7, 1], ['Only']);
  Parse(Info);
  Eq('index past the set', Info.BoardMaker, '');
  Eq('index inside the set', Info.BoardProduct, 'Only');

  Table := nil;
  Append(2);
  Append(6);
  Append(0);
  Append(0);
  Append(1);
  Append(1);
  Append(Ord('A'));
  Parse(Info);
  Eq('unterminated set is ignored', Info.BoardMaker, '');

  WsmSmbiosParse(nil, 100, Info);
  Check('no table', (Info.Slots = 0) and (Info.BoardMaker = ''));

  EntryTests;

  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures > 0 then
    Halt(1);
  WriteLn('WSM_SMBIOS_SELFTEST=PASS');
  if ParamCount > 0 then
    Dump(ParamStr(1));
end.
