{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Конфіг завантажувача без мінімуму GOP: лишається поточний режим прошивки,
  тож стартують і малий екран QEMU 480x270, і монітор Full HD. }
program wsm_boot_config;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

const
  ConfigBytes = 133;
  HeightFlagOffset = 115;
  WidthFlagOffset = 124;

type
  TBootConfig = array[0..ConfigBytes - 1] of Byte;

procedure Fail(const MessageText: ShortString);
begin
  WriteLn(ErrOutput, 'K0_BOOT_CONFIG=FAIL ', MessageText);
  Halt(1);
end;

{ Обидві опції мінімуму мусять бути порожні: зміна ABI шаблону зупиняє збірку. }
function CheckNoMinimum(const Data: TBootConfig): Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := HeightFlagOffset to High(Data) do
    if Data[I] <> 0 then
      Exit;
  Result := True;
end;

procedure SelfTest;
var
  Data: TBootConfig;
begin
  FillChar(Data, SizeOf(Data), 0);
  Data[0] := $A5;
  Data[HeightFlagOffset - 1] := $5A;
  if not CheckNoMinimum(Data) then
    Fail('selftest rejected a valid empty GOP option area');
  if (Data[0] <> $A5) or (Data[HeightFlagOffset - 1] <> $5A) then
    Fail('selftest found bytes outside GOP options were changed');

  FillChar(Data, SizeOf(Data), 0);
  Data[WidthFlagOffset] := 1;
  if CheckNoMinimum(Data) then
    Fail('selftest accepted an already populated GOP option');

  WriteLn('K0_BOOT_CONFIG_SELFTEST=PASS');
end;

var
  TemplateFile, OutputFile: File;
  Data: TBootConfig;
  ReadCount, WriteCount, IoCode: LongInt;

begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
  begin
    SelfTest;
    Halt(0);
  end;

  if ParamCount <> 2 then
    Fail('usage: wsm_boot_config <pinned-template.bin> <generated-config.bin>');

  Assign(TemplateFile, ParamStr(1));
  {$I-}
  Reset(TemplateFile, 1);
  IoCode := IOResult;
  {$I+}
  if IoCode <> 0 then
    Fail('cannot open pinned bootloader config template');

  if FileSize(TemplateFile) <> ConfigBytes then
  begin
    Close(TemplateFile);
    Fail('pinned bootloader config must be exactly 133 bytes');
  end;

  {$I-}
  BlockRead(TemplateFile, Data, SizeOf(Data), ReadCount);
  IoCode := IOResult;
  Close(TemplateFile);
  IoCode := IoCode or IOResult;
  {$I+}
  if (IoCode <> 0) or (ReadCount <> ConfigBytes) then
    Fail('cannot read complete bootloader config template');

  if not CheckNoMinimum(Data) then
    Fail('pinned GOP minimum fields are not empty or failed round-trip validation');

  Assign(OutputFile, ParamStr(2));
  {$I-}
  Rewrite(OutputFile, 1);
  IoCode := IOResult;
  {$I+}
  if IoCode <> 0 then
    Fail('cannot create generated bootloader config');

  {$I-}
  BlockWrite(OutputFile, Data, SizeOf(Data), WriteCount);
  IoCode := IOResult;
  Close(OutputFile);
  IoCode := IoCode or IOResult;
  {$I+}
  if (IoCode <> 0) or (WriteCount <> ConfigBytes) then
    Fail('cannot write complete bootloader config');

  WriteLn('K0_BOOT_CONFIG=PASS bytes=133 minimum=none');
end.
