{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Перетворює ui/fonts/vyshneva.txt на ui/src/vy_fontdata.pas (чистий FPC, без Python).

    gen_font <корінь репозиторію>           записати vy_fontdata.pas
    gen_font <корінь репозиторію> --check   лише перевірити, що файл актуальний
}
program gen_font;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, vy_fontgen, cwstring;

function ReadAll(const Path: string): string;
var
  F: TFileStream;
begin
  ReadAll := '';
  if not FileExists(Path) then
    Exit;
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  SetLength(ReadAll, F.Size);
  if F.Size > 0 then
    F.ReadBuffer(ReadAll[1], F.Size);
  F.Free;
end;

var
  Root, Src, Dst, Text, Old, ParseErr: string;
  G: TGlyphs;
  F: TFileStream;
begin
  if ParamCount < 1 then
  begin
    WriteLn(StdErr, 'використання: gen_font <корінь репозиторію> [--check]');
    Halt(2);
  end;
  Root := IncludeTrailingPathDelimiter(ExpandFileName(ParamStr(1)));
  Src := Root + 'ui' + PathDelim + 'fonts' + PathDelim + 'vyshneva.txt';
  Dst := Root + 'ui' + PathDelim + 'src' + PathDelim + 'vy_fontdata.pas';
  G := FontParse(ReadAll(Src), ParseErr);
  if ParseErr <> '' then
  begin
    WriteLn(StdErr, 'ПОМИЛКА ШРИФТА: ', ParseErr);
    Halt(1);
  end;
  Text := FontRender(G);
  if (ParamCount >= 2) and (ParamStr(2) = '--check') then
  begin
    Old := ReadAll(Dst);
    if Old <> Text then
    begin
      WriteLn(StdErr, 'vy_fontdata.pas застарів: запустіть gen_font <корінь>');
      Halt(1);
    end;
    WriteLn('vy_fontdata.pas актуальний');
    Halt(0);
  end;
  F := TFileStream.Create(Dst, fmCreate);
  F.WriteBuffer(Text[1], Length(Text));
  F.Free;
  WriteLn('записано ui/src/vy_fontdata.pas: ', Length(G), ' літер');
end.
