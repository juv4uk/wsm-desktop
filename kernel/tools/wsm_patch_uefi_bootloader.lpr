program wsm_patch_uefi_bootloader;

{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  Classes, SysUtils;

procedure Fail(const MessageText: ShortString);
begin
  WriteLn('K0_BOOTLOADER_TRANSFORM=FAIL ', MessageText);
  Halt(1);
end;

procedure BuildBlocks(out OldBlock, NewBlock: RawByteString);
begin
  OldBlock :=
    '            (Some(height), Some(width)) => modes' + #10 +
    '                .filter(|m| {' + #10 +
    '                    let res = m.info().resolution();' + #10 +
    '                    res.1 >= height && res.0 >= width' + #10 +
    '                })' + #10 +
    '                .last(),' + #10 +
    '            (Some(height), None) => modes.filter(|m| m.info().resolution().1 >= height).last(),' + #10 +
    '            (None, Some(width)) => modes.filter(|m| m.info().resolution().0 >= width).last(),' ;

  NewBlock :=
    '            (Some(height), Some(width)) => {' + #10 +
    '                let exact = modes.filter(|m| m.info().resolution() == (width, height)).last();' + #10 +
    '                exact.or_else(|| {' + #10 +
    '                    gop.modes()' + #10 +
    '                        .filter(|m| {' + #10 +
    '                            let res = m.info().resolution();' + #10 +
    '                            res.1 >= height && res.0 >= width' + #10 +
    '                        })' + #10 +
    '                        .min_by_key(|m| {' + #10 +
    '                            let res = m.info().resolution();' + #10 +
    '                            res.0.saturating_mul(res.1)' + #10 +
    '                        })' + #10 +
    '                })' + #10 +
    '            },' + #10 +
    '            (Some(height), None) => modes' + #10 +
    '                .filter(|m| m.info().resolution().1 >= height)' + #10 +
    '                .min_by_key(|m| {' + #10 +
    '                    let res = m.info().resolution();' + #10 +
    '                    res.0.saturating_mul(res.1)' + #10 +
    '                }),' + #10 +
    '            (None, Some(width)) => modes' + #10 +
    '                .filter(|m| m.info().resolution().0 >= width)' + #10 +
    '                .min_by_key(|m| {' + #10 +
    '                    let res = m.info().resolution();' + #10 +
    '                    res.0.saturating_mul(res.1)' + #10 +
    '                }),';
end;

function CountOccurrences(const Haystack, Needle: RawByteString): LongInt;
var
  SearchFrom, FoundAt: SizeInt;
begin
  Result := 0;
  SearchFrom := 1;
  while SearchFrom <= Length(Haystack) do
  begin
    FoundAt := Pos(Needle, Copy(Haystack, SearchFrom, Length(Haystack) - SearchFrom + 1));
    if FoundAt = 0 then
      Break;
    Inc(Result);
    Inc(SearchFrom, FoundAt + Length(Needle) - 1);
  end;
end;

var
  SourcePath, TempPath: string;
  SourceText, OldBlock, NewBlock, PatchedText: RawByteString;
  InputFile, OutputFile: TFileStream;
  MatchAt: SizeInt;
begin
  if ParamCount <> 1 then
    Fail('usage: wsm_patch_uefi_bootloader <pinned-upstream-main.rs>');
  SourcePath := ParamStr(1);
  TempPath := SourcePath + '.wsm-patch.tmp';
  BuildBlocks(OldBlock, NewBlock);

  InputFile := TFileStream.Create(SourcePath, fmOpenRead or fmShareDenyNone);
  try
    SetLength(SourceText, InputFile.Size);
    if Length(SourceText) > 0 then
      InputFile.ReadBuffer(SourceText[1], Length(SourceText));
  finally
    InputFile.Free;
  end;

  if CountOccurrences(SourceText, OldBlock) <> 1 then
    Fail('pinned upstream GOP selection block is absent or ambiguous');
  MatchAt := Pos(OldBlock, SourceText);
  PatchedText := Copy(SourceText, 1, MatchAt - 1) + NewBlock +
    Copy(SourceText, MatchAt + Length(OldBlock), Length(SourceText));

  if (CountOccurrences(PatchedText, 'm.info().resolution() == (width, height)') <> 1) or
     (CountOccurrences(PatchedText, '.min_by_key(|m|') <> 3) or
     (CountOccurrences(PatchedText, OldBlock) <> 0) then
    Fail('Full HD GOP transformation failed its postcondition');

  OutputFile := TFileStream.Create(TempPath, fmCreate);
  try
    if Length(PatchedText) > 0 then
      OutputFile.WriteBuffer(PatchedText[1], Length(PatchedText));
  finally
    OutputFile.Free;
  end;
  if not RenameFile(TempPath, SourcePath) then
  begin
    DeleteFile(TempPath);
    Fail('cannot atomically replace upstream UEFI source');
  end;

  WriteLn('K0_BOOTLOADER_TRANSFORM=PASS exact=1920x1080 fallback=min-area');
end.
