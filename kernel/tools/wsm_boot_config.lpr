program wsm_boot_config;

{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

const
  ConfigBytes = 133;
  MinimumFramebufferHeight = 1080;
  MinimumFramebufferWidth = 1920;
  HeightFlagOffset = 115;
  HeightValueOffset = 116;
  WidthFlagOffset = 124;
  WidthValueOffset = 125;

type
  TBootConfig = array[0..ConfigBytes - 1] of Byte;

procedure Fail(const MessageText: ShortString);
begin
  WriteLn('K0_BOOT_CONFIG=FAIL ', MessageText);
  Halt(1);
end;

function ReadUInt64LE(const Data: TBootConfig; Offset: LongInt): QWord;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to 7 do
    Result := Result or (QWord(Data[Offset + I]) shl (I * 8));
end;

procedure WriteUInt64LE(var Data: TBootConfig; Offset: LongInt; Value: QWord);
var
  I: LongInt;
begin
  for I := 0 to 7 do
    Data[Offset + I] := Byte((Value shr (I * 8)) and $FF);
end;

var
  TemplateFile, OutputFile: File;
  Data: TBootConfig;
  ReadCount, WriteCount, IoCode, I: LongInt;

begin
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

  for I := HeightFlagOffset to ConfigBytes - 1 do
    if Data[I] <> 0 then
      Fail('upstream GOP minimum fields changed; review ABI before updating');

  Data[HeightFlagOffset] := 1;
  WriteUInt64LE(Data, HeightValueOffset, MinimumFramebufferHeight);
  Data[WidthFlagOffset] := 1;
  WriteUInt64LE(Data, WidthValueOffset, MinimumFramebufferWidth);

  if (Data[HeightFlagOffset] <> 1) or (Data[WidthFlagOffset] <> 1) or
     (ReadUInt64LE(Data, HeightValueOffset) <> MinimumFramebufferHeight) or
     (ReadUInt64LE(Data, WidthValueOffset) <> MinimumFramebufferWidth) then
    Fail('generated Full HD GOP options failed round-trip validation');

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

  WriteLn('K0_BOOT_CONFIG=PASS bytes=133 width=1920 height=1080');
end.
