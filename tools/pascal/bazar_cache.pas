{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  bazar-cache: один запис кешу bazar.

    bazar-cache NAR ФАЙЛ-ПЕРЕДАЧІ.xz ІМ'Я-ВЕРСІЯ ТЕКА-КЕШУ

  Пише ТЕКА-КЕШУ/<32 nix32>.narinfo (без підпису) і переносить файл передачі в
  ТЕКА-КЕШУ/nar/<ім'я-версія-7hex>.nar.xz. Друкує ім'я-версію-7hex і назву narinfo.
  7hex ті самі, що їх дає bazar install: початок SHA-256 нестисненого NAR.
}
{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}
program bazar_cache;

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, Classes, bazar_sha256, bazar_narinfo, bazar_narinfo_render, wsm_utf8_locale;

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
  { У FPC mode немає try..finally (#3417): потік звільняється явно. }
  Size := F.Size;
  Hex := Sha256Stream(F);
  F.Free;
end;

var
  Nar, Transport, Name, Cache, NarHex, FileHex, Id, InfoName, Url, Text: string;
  NarSize, FileSize: QWord;
  Out_: TFileStream;
begin
  if ParamCount <> 4 then
    Fail('потрібно: NAR ФАЙЛ.xz ІМ''Я-ВЕРСІЯ ТЕКА-КЕШУ');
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
    Fail('ім''я "' + Name + '" не годиться для narinfo');
  InfoName := Copy(NarInfoHashNixBase32(NarHex), 1, 32) + '.narinfo';
  ForceDirectories(Cache + 'nar');
  if not RenameFile(Transport, Cache + Url) then
    Fail('не вдалося перенести ' + Transport);
  Out_ := TFileStream.Create(Cache + InfoName, fmCreate);
  Out_.WriteBuffer(Text[1], Length(Text));
  Out_.Free;
  WriteLn(Id, ' ', InfoName);
end.
