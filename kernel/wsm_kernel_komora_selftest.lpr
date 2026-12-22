{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K5: перевірка мосту з восьми секторів 512 байтів у блок «Комори» 4096 байтів.
  Тільки пам'ять; жодного пристрою чи запису.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
program wsm_kernel_komora_selftest;

uses
  SysUtils,
  wsm_block,
  wsm.kernel_komora;

type
  TSectors = array[0..15] of TBlockBuffer;
  PSectors = ^TSectors;

var
  Sectors: TSectors;
  Source: TKomoraSectorSource;
  Block: array[0..4095] of Byte;
  Checks, Failures: LongInt;
  FailLba: LongInt;
  ReadCalls: LongInt;

procedure Check(const Name: string; Passed: Boolean);
begin
  Inc(Checks);
  if Passed then
    WriteLn('PASS ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

function FakeReadSector(Context: Pointer; Lba: QWord;
  var Buffer: TBlockBuffer): Boolean;
begin
  Inc(ReadCalls);
  Result := False;
  if (Context = nil) or (Lba >= 16) then
    Exit;
  if (FailLba >= 0) and (Lba = QWord(FailLba)) then
    Exit;
  Buffer := PSectors(Context)^[Lba];
  Result := True;
end;

function SectorHasByte(const Data: array of Byte; Start, Count: LongInt;
  Value: Byte): Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := Start to Start + Count - 1 do
    if Data[I] <> Value then
      Exit;
  Result := True;
end;

var
  I: LongInt;

begin
  Checks := 0;
  Failures := 0;
  FailLba := -1;
  ReadCalls := 0;
  FillChar(Sectors, SizeOf(Sectors), 0);
  for I := 0 to High(Sectors) do
    FillChar(Sectors[I], SizeOf(TBlockBuffer), I + 1);

  Source.ReadSector := @FakeReadSector;
  Source.Context := @Sectors;
  Source.SectorCount := 16;

  Check('8 sectors become one 4096-byte block',
    WsmKomoraReadBlockFromSectors(@Source, 0, @Block[0]));
  for I := 0 to 7 do
    Check('sector ' + IntToStr(I) + ' copied intact',
      SectorHasByte(Block, I * WSM_BLOCK_SIZE, WSM_BLOCK_SIZE, Byte(I + 1)));

  Check('second 4096-byte block is readable',
    WsmKomoraReadBlockFromSectors(@Source, 1, @Block[0]));
  for I := 0 to 7 do
    Check('second block sector ' + IntToStr(I) + ' copied intact',
      SectorHasByte(Block, I * WSM_BLOCK_SIZE, WSM_BLOCK_SIZE, Byte(I + 9)));

  { Failure at each LBA must not publish any part of the 4-KiB block. }
  for I := 0 to 7 do
  begin
    FillChar(Block, SizeOf(Block), $AA);
    FailLba := I;
    ReadCalls := 0;
    Check('rejects failed sector ' + IntToStr(I),
      not WsmKomoraReadBlockFromSectors(@Source, 0, @Block[0]));
    Check('failed sector ' + IntToStr(I) + ' leaves caller buffer unchanged',
      SectorHasByte(Block, 0, SizeOf(Block), $AA));
    Check('stops after failed sector ' + IntToStr(I),
      ReadCalls = I + 1);
  end;
  FailLba := -1;

  Check('rejects a block outside device capacity',
    not WsmKomoraReadBlockFromSectors(@Source, 2, @Block[0]));
  Check('rejects overflowing block number',
    not WsmKomoraReadBlockFromSectors(@Source, High(QWord), @Block[0]));
  Check('rejects missing callback',
    not WsmKomoraReadBlockFromSectors(nil, 0, @Block[0]));
  Check('rejects nil output buffer',
    not WsmKomoraReadBlockFromSectors(@Source, 0, nil));

  Source.SectorCount := 15;
  Check('rejects a truncated final block',
    not WsmKomoraReadBlockFromSectors(@Source, 1, @Block[0]));

  WriteLn('WSM_KERNEL_KOMORA_SELFTEST checks=', Checks,
    ' failures=', Failures);
  if Failures <> 0 then
    Halt(1);
end.
