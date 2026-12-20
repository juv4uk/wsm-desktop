{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{
  bazar-cache: один запис кешу bazar.

    bazar-cache NAR ФАЙЛ-ПЕРЕДАЧ╤.xz ╤М'Я-ВЕРС╤Я ТЕКА-КЕШУ

  Пише ТЕКА-КЕШУ/<32 nix32>.narinfo (без п╕дпису) ╕ переносить файл передач╕ в
  ТЕКА-КЕШУ/nar/<╕м'я-верс╕я-7hex>.nar.xz. Друку╓ ╕м'я-верс╕ю-7hex ╕ назву narinfo.
  7hex т╕ сам╕, що ╖х да╓ bazar install: початок SHA-256 нестисненого NAR.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
program bazar_cache;

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, Classes, bazar_sha256, bazar_narinfo, bazar_narinfo_render;

procedure Fail(const Message_: string);
begin
  WriteLn(StdErr, 'bazar-cache: ', Message_);
  Halt(1);
end;

procedure HashFile(const Path: string; out Hex: string; out Size: QWord);
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    Size := F.Size;
    Hex := Sha256Stream(F);
  finally
    F.Free;
  end;
end;

var
  Nar, Transport, Name, Cache, NarHex, FileHex, Id, InfoName, Url, Text: string;
  NarSize, FileSize: QWord;
  Out_: TFileStream;
begin
  if ParamCount <> 4 then
    Fail('потр╕бно: NAR ФАЙЛ.xz ╤М''Я-ВЕРС╤Я ТЕКА-КЕШУ');
  Nar := ParamStr(1);
  Transport := ParamStr(2);
  Name := ParamStr(3);
  Cache := IncludeTrailingPathDelimiter(ParamStr(4));
  HashFile(Nar, NarHex, NarSize);
  HashFile(Transport, FileHex, FileSize);
  Id := Name + '-' + Copy(NarHex, 1, 7);
  Url := 'nar/' + Id + '.nar.xz';
  Text := NarInfoRender('/bazar/' + Id, Url, 'xz', FileHex, NarHex, FileSize, NarSize, []);
  if Text = '' then
    Fail('╕м''я "' + Name + '" не годиться для narinfo');
  InfoName := Copy(NarInfoHashNixBase32(NarHex), 1, 32) + '.narinfo';
  ForceDirectories(Cache + 'nar');
  if not RenameFile(Transport, Cache + Url) then
    Fail('не вдалося перенести ' + Transport);
  Out_ := TFileStream.Create(Cache + InfoName, fmCreate);
  try
    Out_.WriteBuffer(Text[1], Length(Text));
  finally
    Out_.Free;
  end;
  WriteLn(Id, ' ', InfoName);
end.
