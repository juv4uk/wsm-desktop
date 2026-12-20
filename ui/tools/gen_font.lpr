{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Перетворю╓ ui/fonts/vyshneva.txt на ui/src/vy_fontdata.pas (чистий FPC, без Python).

    gen_font <кор╕нь репозитор╕ю>           записати vy_fontdata.pas
    gen_font <кор╕нь репозитор╕ю> --check   лише перев╕рити, що файл актуальний
}
program gen_font;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, Classes, vy_fontgen;

function ReadAll(const Path: string): string;
var
  F: TFileStream;
begin
  Result := '';
  if not FileExists(Path) then
    Exit;
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Result[1], F.Size);
  finally
    F.Free;
  end;
end;

var
  Root, Src, Dst, Text, Old, ParseErr: string;
  G: TGlyphs;
  F: TFileStream;
begin
  if ParamCount < 1 then
  begin
    WriteLn(StdErr, 'використання: gen_font <кор╕нь репозитор╕ю> [--check]');
    Halt(2);
  end;
  Root := IncludeTrailingPathDelimiter(ExpandFileName(ParamStr(1)));
  Src := Root + 'ui' + PathDelim + 'fonts' + PathDelim + 'vyshneva.txt';
  Dst := Root + 'ui' + PathDelim + 'src' + PathDelim + 'vy_fontdata.pas';
  try
    G := FontParse(ReadAll(Src), ParseErr);
    if ParseErr <> '' then
    begin
      WriteLn(StdErr, 'ПОМИЛКА ШРИФТА: ', ParseErr);
      Halt(1);
    end;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'ПОМИЛКА ШРИФТА: ', E.Message);
      Halt(1);
    end;
  end;
  Text := FontRender(G);
  if (ParamCount >= 2) and (ParamStr(2) = '--check') then
  begin
    Old := ReadAll(Dst);
    if Old <> Text then
    begin
      WriteLn(StdErr, 'vy_fontdata.pas застар╕в: запуст╕ть gen_font <кор╕нь>');
      Halt(1);
    end;
    WriteLn('vy_fontdata.pas актуальний');
    Halt(0);
  end;
  F := TFileStream.Create(Dst, fmCreate);
  try
    F.WriteBuffer(Text[1], Length(Text));
  finally
    F.Free;
  end;
  WriteLn('записано ui/src/vy_fontdata.pas: ', Length(G), ' л╕тер');
end.
