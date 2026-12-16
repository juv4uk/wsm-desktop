{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K5 read-only record-image adapter.

  Contract source:
    juv4uk/wsm-os-lisp @ f5b78005d448d91bb3f1e3688e49cd47bc49ea88
    docs/FS-READONLY-ADAPTER.md and docs/BLOCK-MECHANISM.md.

  This unit consumes WSMB block framing and hands complete, validated payload
  records to a caller-supplied validator. It does not parse or evaluate WSM
  values, define a directory tree, or perform file writes. No record is exposed
  as valid unless every scanned block has passed.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
unit wsm_fs_readonly;

interface

uses wsm_block;

const
  WSM_FS_READONLY_MAX_SCAN_BLOCKS = 256;
  WSM_FS_READONLY_MAX_RECORDS = 64;

type
  TFSReadOnlyRecord = record
    BlockIndex: QWord;
    PayloadLength: LongWord;
    Payload: TBlockPayload;
  end;

  TFSReadOnlyImage = record
    Valid: Boolean;
    FirstBlock: QWord;
    ScannedBlocks: LongWord;
    RecordCount: LongWord;
    Records: array[0..WSM_FS_READONLY_MAX_RECORDS - 1]
      of TFSReadOnlyRecord;
  end;

  { Must be a bounded, read-only validator. It must not evaluate payloads. }
  TFSReadOnlyValidate = function(Context: Pointer; BlockIndex: QWord;
    const Payload: TBlockPayload; PayloadLength: LongWord): Boolean; cdecl;

  TFSReadOnlyError = (
    freNone,
    freBadGeometry,
    freBadRange,
    freTooManyBlocks,
    freMissingValidator,
    freBlockReadFailed,
    freValidationFailed,
    freTooManyRecords,
    freNoRecords
  );

function WsmFsReadOnlyLoad(const Device: TBlockDevice;
  FirstBlock, BlockCount: QWord; Context: Pointer;
  Validate: TFSReadOnlyValidate; out Image: TFSReadOnlyImage;
  out Error: TFSReadOnlyError; out BlockError: TBlockError): Boolean;

implementation

procedure ClearImage(out Image: TFSReadOnlyImage); inline;
begin
  FillChar(Image, SizeOf(Image), 0);
end;

function WsmFsReadOnlyLoad(const Device: TBlockDevice;
  FirstBlock, BlockCount: QWord; Context: Pointer;
  Validate: TFSReadOnlyValidate; out Image: TFSReadOnlyImage;
  out Error: TFSReadOnlyError; out BlockError: TBlockError): Boolean;
var
  I: LongWord;
  Payload: TBlockPayload;
  PayloadLength: LongWord;
  CurrentBlock: QWord;
begin
  ClearImage(Image);
  Error := freNone;
  BlockError := beNone;
  Result := False;

  if (Device.BlockCount = 0) or
     (Device.BlockSize <> WSM_BLOCK_SIZE) then
  begin
    Error := freBadGeometry;
    Exit;
  end;

  if (BlockCount = 0) or (FirstBlock >= Device.BlockCount) or
     (BlockCount > Device.BlockCount - FirstBlock) then
  begin
    Error := freBadRange;
    Exit;
  end;

  if BlockCount > WSM_FS_READONLY_MAX_SCAN_BLOCKS then
  begin
    Error := freTooManyBlocks;
    Exit;
  end;

  if not Assigned(Validate) then
  begin
    Error := freMissingValidator;
    Exit;
  end;

  Image.FirstBlock := FirstBlock;
  for I := 0 to LongWord(BlockCount) - 1 do
  begin
    CurrentBlock := FirstBlock + QWord(I);
    FillChar(Payload, SizeOf(Payload), 0);
    PayloadLength := 0;
    Image.ScannedBlocks := I + 1;

    if not WsmBlockRead(Device, CurrentBlock, Payload, PayloadLength,
      BlockError) then
    begin
      if BlockError = beUnwritten then
      begin
        BlockError := beNone;
        Continue;
      end;
      ClearImage(Image);
      Error := freBlockReadFailed;
      Exit;
    end;

    if Image.RecordCount >= WSM_FS_READONLY_MAX_RECORDS then
    begin
      ClearImage(Image);
      Error := freTooManyRecords;
      Exit;
    end;

    if not Validate(Context, CurrentBlock, Payload, PayloadLength) then
    begin
      ClearImage(Image);
      Error := freValidationFailed;
      Exit;
    end;

    Image.Records[Image.RecordCount].BlockIndex := CurrentBlock;
    Image.Records[Image.RecordCount].PayloadLength := PayloadLength;
    Move(Payload[0], Image.Records[Image.RecordCount].Payload[0],
      SizeOf(Payload));
    Inc(Image.RecordCount);
  end;

  if Image.RecordCount = 0 then
  begin
    ClearImage(Image);
    Error := freNoRecords;
    Exit;
  end;

  Image.Valid := True;
  BlockError := beNone;
  Error := freNone;
  Result := True;
end;

end.
